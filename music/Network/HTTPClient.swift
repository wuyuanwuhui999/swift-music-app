import Foundation
import CommonCrypto

enum NetworkError: Error {
    case invalidURL
    case noData
    case decodingError
    case networkError(Error)
    case serverError(statusCode: Int)
    case unauthorized
    case custom(message: String)
    
    var localizedDescription: String {
        switch self {
        case .invalidURL:
            return "无效的URL"
        case .noData:
            return "无返回数据"
        case .decodingError:
            return "数据解析失败"
        case .networkError(let error):
            return "网络错误: \(error.localizedDescription)"
        case .serverError(let statusCode):
            return "服务器错误: \(statusCode)"
        case .unauthorized:
            return "未授权，请重新登录"
        case .custom(let message):
            return message
        }
    }
}

// network/HTTPClient.swift

class HTTPClient {
    static let shared = HTTPClient()
    private let session: URLSession
    private let baseURL = Constants.baseURL
    
    private init() {
        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = Constants.Timeout.request
        configuration.timeoutIntervalForResource = Constants.Timeout.resource
        self.session = URLSession(configuration: configuration)
    }
    
    // MARK: - 通用请求方法（支持自定义 Body 和 Headers）

    /// 通用请求方法（支持自定义 Body 和 Headers）
    /// - Parameters:
    ///   - endpoint: API 端点
    ///   - method: HTTP 方法（可选，默认使用 endpoint 的 method）
    ///   - parameters: URL 查询参数（可选）
    ///   - customBody: 自定义 HTTP Body 数据（可选）
    ///   - customHeaders: 自定义 HTTP Headers（可选）
    ///   - completion: 完成回调
    func request<T: Codable>(
        endpoint: APIEndpoint,
        method: String? = nil,
        parameters: [String: Any]? = nil,
        query: [String: Any]? = nil,
        customBody: Data? = nil,
        customHeaders: [String: String]? = nil,
        completion: @escaping (Result<BaseResponse<T>, NetworkError>) -> Void
    ) {
        // 获取基础 URL
        guard var urlComponents = URLComponents(string: baseURL + endpoint.path) else {
            print("❌ 无效的URL")
            completion(.failure(.invalidURL))
            return
        }
        
        let httpMethod = method ?? endpoint.method
        
        // 如果是 GET 方法且有参数，将参数拼接到 URL 查询字符串
        if httpMethod == "GET" || httpMethod == "DELETE" {
            if let parameters = parameters, !parameters.isEmpty {
                var queryItems: [URLQueryItem] = []
                for (key, value) in parameters {
                    queryItems.append(URLQueryItem(name: key, value: "\(value)"))
                }
                urlComponents.queryItems = queryItems
            }
        }
        
        // 额外 query 参数（POST / PUT 也能带，例如 createVipOrder?packageId=1）
        if let query = query, !query.isEmpty {
            var items = urlComponents.queryItems ?? []
            for (key, value) in query {
                items.append(URLQueryItem(name: key, value: "\(value)"))
            }
            urlComponents.queryItems = items
        }

        guard let url = urlComponents.url else {
            print("❌ 构建URL失败")
            completion(.failure(.invalidURL))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = httpMethod
        
        // 设置 Content-Type（如果没有自定义 headers 或没有指定 Content-Type）
        if customHeaders == nil || customHeaders?["Content-Type"] == nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        
        // 添加自定义 headers
        if let customHeaders = customHeaders {
            for (key, value) in customHeaders {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }
        
        // 添加 Authorization header
        if let authHeader = TokenManager.shared.getAuthorizationHeader() {
            request.setValue(authHeader, forHTTPHeaderField: "Authorization")
        }
        
        // 设置请求体
        if let customBody = customBody {
            // 使用自定义 Body
            request.httpBody = customBody
            print("📤 使用自定义 Body，长度: \(customBody.count) bytes")
        } else if httpMethod != "GET" && httpMethod != "DELETE" {
            // 非 GET/DELETE 方法，使用参数构建 JSON Body
            if let parameters = parameters, !parameters.isEmpty {
                do {
                    request.httpBody = try JSONSerialization.data(withJSONObject: parameters)
                    print("📤 请求参数: \(parameters)")
                } catch {
                    print("❌ 参数序列化失败: \(error)")
                    completion(.failure(.custom(message: "参数序列化失败")))
                    return
                }
            }
        }
        
        print("🌐 请求URL: \(url)")
        print("📤 请求方法: \(httpMethod)")
        
        let task = session.dataTask(with: request) { data, response, error in
            if let error = error {
                print("❌ 网络错误: \(error.localizedDescription)")
                DispatchQueue.main.async {
                    completion(.failure(.networkError(error)))
                }
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse else {
                print("❌ 无效的响应")
                DispatchQueue.main.async {
                    completion(.failure(.custom(message: "无效的响应")))
                }
                return
            }
            
            print("📊 HTTP状态码: \(httpResponse.statusCode)")
            
            // 处理HTTP状态码
            switch httpResponse.statusCode {
            case 200...299:
                print("✅ 请求成功")
                break
            case 401:
                print("🔒 未授权，需要重新登录")
                DispatchQueue.main.async {
                    completion(.failure(.unauthorized))
                }
                return
            default:
                print("⚠️ 服务器错误: \(httpResponse.statusCode)")
                DispatchQueue.main.async {
                    completion(.failure(.serverError(statusCode: httpResponse.statusCode)))
                }
                return
            }
            
            guard let data = data else {
                print("❌ 无返回数据")
                DispatchQueue.main.async {
                    completion(.failure(.noData))
                }
                return
            }
            
            // 打印响应数据
            if let jsonString = String(data: data, encoding: .utf8) {
                print("📥 响应数据: \(jsonString)")
            }
            
            do {
                let decoder = JSONDecoder()
                let response = try decoder.decode(BaseResponse<T>.self, from: data)
                print("✅ 数据解析成功，status: \(response.status), isSuccess: \(response.isSuccess)")
                if let msg = response.msg {
                    print("💬 服务器消息: \(msg)")
                }
                
                // 如果返回了token，保存它
                if let token = response.token {
                    print("🎫 获取到新token: \(token.prefix(20))...")
                    TokenManager.shared.saveToken(token)
                }
                
                DispatchQueue.main.async {
                    completion(.success(response))
                }
            } catch {
                print("❌ 数据解析失败: \(error)")
                if let jsonString = String(data: data, encoding: .utf8) {
                    print("❌ 原始数据: \(jsonString)")
                }
                DispatchQueue.main.async {
                    completion(.failure(.decodingError))
                }
            }
        }
        
        task.resume()
    }
}

extension String {
    var md5: String {
        let data = Data(self.utf8)
        let hash = data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) -> [UInt8] in
            var hash = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
            CC_MD5(bytes.baseAddress, CC_LONG(data.count), &hash)
            return hash
        }
        return hash.map { String(format: "%02x", $0) }.joined()
    }
}

// 在 HTTPClient 中添加新的请求方法
extension HTTPClient {
    // 登录专用方法
    func login(userAccount: String, password: String, completion: @escaping (Result<LoginResponse, NetworkError>) -> Void) {
        let encryptedPassword = password.md5
        let parameters: [String: Any] = [
            "userAccount": userAccount,
            "password": encryptedPassword
        ]
        
        request(endpoint: .login, parameters: parameters) { (result: Result<BaseResponse<User>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let userData = response.data, let token = response.token {
                    let loginResponse = LoginResponse(userData: userData, token: token)
                    completion(.success(loginResponse))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "登录失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // 获取用户数据
    func getUserData(completion: @escaping (Result<User, NetworkError>) -> Void) {
        request(endpoint: .getUserData) { (result: Result<BaseResponse<User>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let userData = response.data {
                    // 如果有新token，保存它
                    if let token = response.token {
                        TokenManager.shared.saveToken(token)
                        AppState.shared.updateToken(token)
                    }
                    completion(.success(userData))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取用户信息失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    func sendEmailVertifyCode(email: String, completion: @escaping (Result<BaseResponse<EmptyData>, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "email": email
        ]
        
        request(endpoint: .sendEmailVertifyCode, parameters: parameters) { (result: Result<BaseResponse<EmptyData>, NetworkError>) in
            switch result {
            case .success(let response):
                completion(.success(response))
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // 邮箱验证码登录
    func loginByEmail(email: String, code: String, completion: @escaping (Result<LoginResponse, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "email": email,
            "code": code
        ]
        
        request(endpoint: .loginByEmail, parameters: parameters) { (result: Result<BaseResponse<User>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let userData = response.data, let token = response.token {
                    let loginResponse = LoginResponse(userData: userData, token: token)
                    completion(.success(loginResponse))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "登录失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    /// 获取用户租户列表
    func getTenantList(companyId: String? = nil, completion: @escaping (Result<[Tenant], NetworkError>) -> Void) {
        // 构建带参数的URL
        var parameters: [String: Any] = [:]
        if let companyId = companyId, !companyId.isEmpty {
            parameters["companyId"] = companyId
        }
        request(endpoint: .getTenantList, parameters: parameters) { (result: Result<BaseResponse<[Tenant]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let tenants = response.data {
                    completion(.success(tenants))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取租户列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - 模型管理相关方法

    /// 获取模型列表（支持关键词搜索）
    func getModelList(
        companyId: String,
        keyword: String = "",
        completion: @escaping (Result<([ChatModel], Int), NetworkError>) -> Void
    ) {
        var parameters: [String: Any] = ["companyId": companyId]
        if !keyword.isEmpty {
            parameters["keyword"] = keyword
        }
        
        request(endpoint: .getModelList(companyId), parameters: parameters) { (result: Result<BaseResponse<[ChatModel]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let models = response.data {
                    completion(.success((models, response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取模型列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 添加模型
    func addModel(
        modelName: String,
        type: String,
        companyId: String,
        apiKey: String?,
        baseUrl: String,
        disabled: Int = 0,
        completion: @escaping (Result<Int, NetworkError>) -> Void
    ) {
        var parameters: [String: Any] = [
            "modelName": modelName,
            "type": type,
            "companyId": companyId,
            "baseUrl": baseUrl,
            // 启用状态：0 启用 / 1 禁用。显式提交，避免依赖后端/数据库默认值
            "disabled": disabled
        ]
        
        if let apiKey = apiKey, !apiKey.isEmpty {
            parameters["apiKey"] = apiKey
        }
        
        request(endpoint: .addModel, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "添加模型失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 删除模型
    func deleteModel(modelId: String, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        request(endpoint: .deleteModel(modelId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "删除模型失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 更新模型
    func updateModel(
        modelId: String,
        modelName: String,
        type: String,
        companyId: String,
        apiKey: String?,
        baseUrl: String,
        disabled: Int? = nil,
        completion: @escaping (Result<Int, NetworkError>) -> Void
    ) {
        var parameters: [String: Any] = [
            "id": modelId,
            "modelName": modelName,
            "type": type,
            "companyId": companyId,
            "baseUrl": baseUrl
        ]
        
        // 启用状态：原样回传模型当前值，缺失时不提交，避免把禁用的模型改成启用
        if let disabled = disabled {
            parameters["disabled"] = disabled
        }
        
        if let apiKey = apiKey, !apiKey.isEmpty {
            parameters["apiKey"] = apiKey
        }
        
        request(endpoint: .updateModel, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "更新模型失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    /// 获取目录列表
    /// - Parameters:
    ///   - tenantId: 租户ID
    ///   - completion: 完成回调，返回目录列表
    func getDirectoryList(tenantId: String, completion: @escaping (Result<[Directory], NetworkError>) -> Void) {
        let parameters: [String: Any] = ["tenantId": tenantId]
        
        // 使用封装好的 request 方法发起网络请求
        request(endpoint: .getDirectoryList, parameters: parameters) { (result: Result<BaseResponse<[Directory]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let directories = response.data {
                    completion(.success(directories))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取目录列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 获取目录下的文档列表
    /// - Parameters:
    ///   - tenantId: 租户ID
    ///   - directoryId: 目录ID
    ///   - completion: 完成回调，返回文档列表
    func getDocListByDirId(tenantId: String, directoryId: String, completion: @escaping (Result<[Document], NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "tenantId": tenantId,
            "directoryId": directoryId
        ]
        
        // 使用封装好的 request 方法发起网络请求
        request(endpoint: .getDocListByDirId, parameters: parameters) { (result: Result<BaseResponse<[Document]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let documents = response.data {
                    completion(.success(documents))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取文档列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 获取公开文档列表（租户内公开 + 公司内公开，返回全部文档，含 directoryName 用于分组）
    /// - Parameters:
    ///   - tenantId: 租户ID
    ///   - companyId: 公司ID
    ///   - completion: 完成回调，返回公开文档列表
    func getPublicDocList(tenantId: String, companyId: String, completion: @escaping (Result<[Document], NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "tenantId": tenantId,
            "companyId": companyId
        ]
        
        request(endpoint: .getPublicDocList, parameters: parameters) { (result: Result<BaseResponse<[Document]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let documents = response.data {
                    completion(.success(documents))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取公开文档列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 创建目录
    func createDirectory(directory: String, tenantId: String, completion: @escaping (Result<Directory, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "directory": directory,
            "tenantId": tenantId
        ]
        
        request(endpoint: .createDir, parameters: parameters) { (result: Result<BaseResponse<Directory>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let directory = response.data {
                    completion(.success(directory))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "创建目录失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 会话列表（每个 chatId 一条，分页）
    /// 接口：GET /service/agent/getChatSessionList?pageNum=&pageSize=（文档 docs/api/agent.md）
    /// - Note: 只返回当前用户 tenant_id = music 的会话；`total` 是会话数（COUNT(DISTINCT chat_id)）
    func getChatSessionList(
        pageNum: Int = 1,
        pageSize: Int = Constants.ChatConfig.sessionPageSize,
        completion: @escaping (Result<([ChatSession], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getChatSessionList, parameters: parameters) { (result: Result<BaseResponse<[ChatSession]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取会话记录失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 会话详情（某个 chatId 的多轮对话，按时间正序分页）
    /// 接口：GET /service/agent/getChatHistoryDetail?chatId=&pageNum=&pageSize=
    /// - Parameters:
    ///   - chatId: 会话 id（来自会话列表）
    ///   - pageNum: 页码（第 1 页是最早的几轮）
    ///   - pageSize: 每页数量（最大 100）
    func getChatHistoryDetail(
        chatId: String,
        pageNum: Int = 1,
        pageSize: Int = Constants.ChatConfig.detailPageSize,
        completion: @escaping (Result<([ChatSessionDetail], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "chatId": chatId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getChatHistoryDetail, parameters: parameters) { (result: Result<BaseResponse<[ChatSessionDetail]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取会话详情失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 上传文档
    /// - Parameters:
    ///   - fileURL: 文件本地URL
    ///   - tenantId: 租户ID
    ///   - directoryId: 目录ID
    ///   - splitMethod: 分割方式（recursive/paragraph/sentence/fixed）
    ///   - chunkSize: 分割大小（splitMethod=fixed 时生效）
    ///   - permission: 文档权限（private/tenant/company）
    ///   - companyId: 所属公司ID（permission=company 时使用，可空）
    ///   - completion: 完成回调，返回上传成功消息
    /// 上传文档
    func uploadDoc(
        fileURL: URL,
        tenantId: String,
        directoryId: String,
        splitMethod: String,
        chunkSize: String,
        permission: String,
        companyId: String? = nil,
        completion: @escaping (Result<String, NetworkError>) -> Void
    ) {
        // 构建 multipart/form-data 请求体
        let boundary = "Boundary-\(UUID().uuidString)"
        let filename = fileURL.lastPathComponent
        let mimeType = getMimeType(for: filename)
        
        var body = Data()
        
        // 追加文本表单字段（tenantId / directoryId / splitMethod / chunkSize / permission / companyId）
        appendFormField(named: "tenantId", value: tenantId, to: &body, boundary: boundary)
        appendFormField(named: "directoryId", value: directoryId, to: &body, boundary: boundary)
        appendFormField(named: "splitMethod", value: splitMethod, to: &body, boundary: boundary)
        if splitMethod == "fixed" {
            appendFormField(named: "chunkSize", value: chunkSize, to: &body, boundary: boundary)
        }
        appendFormField(named: "permission", value: permission, to: &body, boundary: boundary)
        if let companyId = companyId, !companyId.isEmpty {
            appendFormField(named: "companyId", value: companyId, to: &body, boundary: boundary)
        }
        
        // 追加文件字段
        do {
            let fileData = try Data(contentsOf: fileURL)
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(fileData)
            body.append("\r\n".data(using: .utf8)!)
        } catch {
            print("❌ 读取文件失败: \(error)")
            completion(.failure(.custom(message: "读取文件失败")))
            return
        }
        
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        
        var headers: [String: String] = [:]
        headers["Content-Type"] = "multipart/form-data; boundary=\(boundary)"
        
        print("🌐 上传文档，租户ID: \(tenantId)，目录ID: \(directoryId)")
        print("📁 文件名: \(filename)，分割方式: \(splitMethod)，权限: \(permission)")
        
        // 使用封装好的 request 方法
        request(
            endpoint: .uploadDoc,
            method: "POST",
            parameters: nil,
            customBody: body,
            customHeaders: headers
        ) { (result: Result<BaseResponse<EmptyData>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.msg ?? "上传成功"))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "上传失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 追加 multipart/form-data 文本表单字段
    /// - Parameters:
    ///   - name: 字段名
    ///   - value: 字段值
    ///   - body: 目标请求体
    ///   - boundary: 分隔符
    private func appendFormField(named name: String, value: String, to body: inout Data, boundary: String) {
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
        body.append("\(value)\r\n".data(using: .utf8)!)
    }

    /// 根据文件名获取 MIME 类型
    private func getMimeType(for filename: String) -> String {
        let ext = (filename as NSString).pathExtension.lowercased()
        
        switch ext {
        case "txt":
            return "text/plain"
        case "doc":
            return "application/msword"
        case "docx":
            return "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        case "md":
            return "text/markdown"
        default:
            return "application/octet-stream"
        }
    }

    /// 删除文档
    /// - Parameters:
    ///   - docId: 文档ID
    ///   - completion: 完成回调，返回后端 msg（成功/失败均以 msg 作为提示语）
    func deleteDoc(docId: String, completion: @escaping (Result<String, NetworkError>) -> Void) {
        // 使用 APIEndpoint 枚举，传入 docId
        request(endpoint: .deleteDoc(docId)) { (result: Result<BaseResponse<EmptyData>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.msg ?? "文档删除成功"))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "文档删除失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    /// 修改文档权限
    /// - Parameters:
    ///   - docId: 文档ID
    ///   - permission: 文档权限（private/tenant/company）
    ///   - completion: 完成回调，返回后端 msg（成功/失败均以 msg 作为提示语）
    func updateDocPermission(
        docId: String,
        permission: String,
        completion: @escaping (Result<String, NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "docId": docId,
            "permission": permission
        ]
        
        request(endpoint: .updateDocPermission, method: "PUT", parameters: parameters) { (result: Result<BaseResponse<EmptyData>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.msg ?? "文档权限更新成功"))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "文档权限更新失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - 用户信息相关方法

    /// 更新用户信息
    func updateUser(userData: User, completion: @escaping (Result<User, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "username": userData.username,
            "telephone": userData.telephone,
            "email": userData.email,
            "sex": userData.sex,
            "birthday": userData.birthday,
            "region": userData.region ?? "",
            "sign": userData.sign
        ]
        
        request(endpoint: .updateUser, method: "PUT", parameters: parameters) { (result: Result<BaseResponse<User>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let updatedUser = response.data {
                    completion(.success(updatedUser))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "更新用户信息失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    // MARK: - 用户信息相关方法

    /// 更新用户头像
    /// - Parameters:
    ///   - imageData: 头像图片数据
    ///   - completion: 完成回调，返回头像URL
    func updateAvatar(imageData: Data, completion: @escaping (Result<String, NetworkError>) -> Void) {
        // 构建 multipart/form-data 请求体
        let boundary = "Boundary-\(UUID().uuidString)"
        let filename = "avatar_\(Date().timeIntervalSince1970).jpg"
        
        var body = Data()
        
        // 添加文件数据
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: image/jpeg\r\n\r\n".data(using: .utf8)!)
        body.append(imageData)
        body.append("\r\n".data(using: .utf8)!)
        
        // 添加结束边界
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        
        // 设置请求头
        var headers: [String: String] = [:]
        headers["Content-Type"] = "multipart/form-data; boundary=\(boundary)"
        
        // 使用封装好的 request 方法发起网络请求（使用自定义 body 和 headers）
        request(
            endpoint: .updateAvater,
            method: "POST",
            parameters: nil,
            customBody: body,
            customHeaders: headers
        ) { (result: Result<BaseResponse<StringData>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    // 返回头像URL
                    let avatarUrl = response.data?.value ?? ""
                    completion(.success(avatarUrl))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "上传头像失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - 注册相关方法

    /// 校验账号是否已存在
    func vertifyUser(userAccount: String, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        let parameters: [String: Any] = ["userAccount": userAccount]
        
        request(endpoint: .vertifyUser, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "校验账号失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 注册新用户
    func register(userData: User, completion: @escaping (Result<LoginResponse, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "userAccount": userData.userAccount,
            "password": userData.password?.md5 ?? "",
            "username": userData.username,
            "telephone": userData.telephone,
            "email": userData.email,
            "sex": userData.sex,
            "birthday": userData.birthday ?? "",
            "region": userData.region ?? "",
            "sign": userData.sign
        ]
        
        request(endpoint: .register, parameters: parameters) { (result: Result<BaseResponse<User>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let userData = response.data, let token = response.token {
                    let loginResponse = LoginResponse(userData: userData, token: token)
                    completion(.success(loginResponse))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "注册失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - 重置密码相关方法

    /// 重置密码
    func resetPassword(email: String, password: String, code: String, completion: @escaping (Result<LoginResponse, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "email": email,
            "password": password.md5,
            "code": code
        ]
        
        request(endpoint: .resetPassword, parameters: parameters) { (result: Result<BaseResponse<User>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let userData = response.data, let token = response.token {
                    let loginResponse = LoginResponse(userData: userData, token: token)
                    completion(.success(loginResponse))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "重置密码失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - 修改密码相关方法

    /// 修改密码
    func updatePassword(oldPassword: String, newPassword: String, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "oldPassword": oldPassword.md5,
            "newPassword": newPassword.md5
        ]
        
        request(endpoint: .updatePassword, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "修改密码失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - 提示词相关方法

    /// 获取用户提示词
    /// - Parameters:
    ///   - tenantId: 租户ID
    ///   - promptId: 提示词ID（可选，用于获取特定提示词）
    ///   - completion: 完成回调，返回提示词信息
    func getPrompt(tenantId: String, promptId: String? = nil, completion: @escaping (Result<Prompt, NetworkError>) -> Void) {
        // ✅ 修复：只在 promptId 不为 nil 时才添加到参数中
        var parameters: [String: Any] = ["tenantId": tenantId]
        if let promptId = promptId, !promptId.isEmpty {
            parameters["promptId"] = promptId
        }
        
        // 使用封装好的 request 方法发起网络请求
        request(endpoint: .getPrompt, parameters: parameters) { (result: Result<BaseResponse<Prompt>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let prompt = response.data {
                    completion(.success(prompt))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取提示词失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    // MARK: - 提示词相关方法

    /// 更新提示词
    func updatePrompt(prompt: Prompt, completion: @escaping (Result<Prompt, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "id": prompt.id,
            "tenantId": prompt.tenantId,
            "userId": prompt.userId
        ]
        
        request(endpoint: .updatePrompt, parameters: parameters) { (result: Result<BaseResponse<Prompt>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let updatedPrompt = response.data {
                    completion(.success(updatedPrompt))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "更新提示词失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 获取公司列表
    func getCompanyList(completion: @escaping (Result<[Company], NetworkError>) -> Void) {
        request(endpoint: .getCompanyList) { (result: Result<BaseResponse<[Company]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let companies = response.data {
                    completion(.success(companies))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取公司列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    } 

    /// 获取租户下的用户列表（支持关键词搜索）
    /// - Parameters:
    ///   - tenantId: 租户ID
    ///   - keyword: 搜索关键词（可选）
    ///   - pageNum: 页码
    ///   - pageSize: 每页大小
    ///   - completion: 完成回调
    func getTenantUserList(
        tenantId: String,
        keyword: String? = nil,
        pageNum: Int,
        pageSize: Int,
        completion: @escaping (Result<([TenantUser], Int), NetworkError>) -> Void
    ) {
        var parameters: [String: Any] = [
            "tenantId": tenantId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]
        
        // 如果有搜索关键词，添加到参数中
        if let keyword = keyword, !keyword.isEmpty {
            parameters["keyword"] = keyword
        }
        
        guard var urlComponents = URLComponents(string: baseURL + Constants.API.getTenantUserList) else {
            completion(.failure(.invalidURL))
            return
        }
        urlComponents.queryItems = parameters.map { URLQueryItem(name: $0.key, value: "\($0.value)") }
        
        guard let url = urlComponents.url else {
            completion(.failure(.invalidURL))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        if let authHeader = TokenManager.shared.getAuthorizationHeader() {
            request.setValue(authHeader, forHTTPHeaderField: "Authorization")
        }
        
        print("🌐 获取租户用户列表URL: \(url)")
        
        let task = session.dataTask(with: request) { data, response, error in
            if let error = error {
                DispatchQueue.main.async {
                    completion(.failure(.networkError(error)))
                }
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse else {
                DispatchQueue.main.async {
                    completion(.failure(.custom(message: "无效的响应")))
                }
                return
            }
            
            guard httpResponse.statusCode == 200 else {
                DispatchQueue.main.async {
                    completion(.failure(.serverError(statusCode: httpResponse.statusCode)))
                }
                return
            }
            
            guard let data = data else {
                DispatchQueue.main.async {
                    completion(.failure(.noData))
                }
                return
            }
            
            // 打印原始响应数据以便调试
            if let jsonString = String(data: data, encoding: .utf8) {
                print("📥 租户用户列表原始响应: \(jsonString)")
            }
            
            do {
                let decoder = JSONDecoder()
                let response = try decoder.decode(BaseResponse<[TenantUser]>.self, from: data)
                
                if response.isSuccess, let users = response.data {
                    DispatchQueue.main.async {
                        completion(.success((users, response.total ?? 0)))
                    }
                } else {
                    DispatchQueue.main.async {
                        completion(.failure(.custom(message: response.msg ?? "获取租户用户列表失败")))
                    }
                }
            } catch {
                print("❌ 解析租户用户列表失败: \(error)")
                // 尝试打印更详细的解析错误信息
                if let decodingError = error as? DecodingError {
                    switch decodingError {
                    case .keyNotFound(let key, let context):
                        print("   - 缺少字段: \(key.stringValue), 路径: \(context.codingPath)")
                    case .valueNotFound(let type, let context):
                        print("   - 值为空: \(type), 路径: \(context.codingPath)")
                    case .typeMismatch(let type, let context):
                        print("   - 类型不匹配: \(type), 路径: \(context.codingPath)")
                    default:
                        print("   - 其他错误: \(decodingError)")
                    }
                }
                DispatchQueue.main.async {
                    completion(.failure(.decodingError))
                }
            }
        }
        
        task.resume()
    }

    // MARK: - 搜索公司用户（支持分页）

    /// 搜索公司用户（支持分页）
    /// - Parameters:
    ///   - keyword: 搜索关键词（姓名或工号）
    ///   - companyId: 公司ID
    ///   - pageNum: 页码
    ///   - pageSize: 每页大小
    ///   - completion: 完成回调，返回用户列表和总数
    func searchCompanyUsers(
        keyword: String,
        companyId: String,
        pageNum: Int,
        pageSize: Int,
        completion: @escaping (Result<([SearchUserResult], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "keyword": keyword,
            "companyId": companyId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]
        
        // 使用封装好的 request 方法
        request(endpoint: .searchCompanyUsers, parameters: parameters) { (result: Result<BaseResponse<[SearchUserResult]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let users = response.data {
                    completion(.success((users, response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "搜索失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    /// 添加用户到租户
    /// - Parameters:
    ///   - tenantId: 租户ID
    ///   - userId: 用户ID
    ///   - completion: 完成回调（返回data大于0表示成功）
    func addTenantUser(tenantId: String, userId: String, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        // POST 请求，不需要 body 参数，所有参数都在 URL 路径中
        let parameters: [String: Any] = [:]
        
        request(endpoint: .addTenantUser(tenantId, userId), parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "添加用户到租户失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    // MARK: - 管理员管理相关方法

    /// 设为管理员
    func addAdmin(tenantId: String, userId: String, completion: @escaping (Result<Bool, NetworkError>) -> Void) {
        request(endpoint: .addAdmin(tenantId, userId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data > 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "操作失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 取消管理员
    func cancelAdmin(tenantId: String, userId: String, completion: @escaping (Result<Bool, NetworkError>) -> Void) {
        request(endpoint: .cancelAdmin(tenantId, userId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data > 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "操作失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 添加用户到公司
    /// - Parameters:
    ///   - companyId: 公司ID
    ///   - userId: 用户ID
    ///   - role: 角色 (0: 普通用户, 1: 管理员)
    ///   - positionId: 职位ID（可选）
    ///   - completion: 完成回调，返回 data > 0 表示成功
    func addCompanyUser(
        companyId: String,
        userId: String,
        role: Int,
        positionId: String?,
        completion: @escaping (Result<Int, NetworkError>) -> Void
    ) {
        var parameters: [String: Any] = [
            "userId": userId,
            "companyId": companyId,
            "role": role
        ]
        
        if let positionId = positionId, !positionId.isEmpty {
            parameters["positionId"] = positionId
        }
        
        print("🌐 添加用户请求参数: \(parameters)")
        
        request(endpoint: .addCompanyUser, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    if let data = response.data {
                        print("✅ 添加用户成功，返回数据: \(data)")
                        completion(.success(data))
                    } else {
                        print("⚠️ 添加用户响应中 data 字段为空")
                        completion(.success(0))
                    }
                } else {
                    print("❌ 添加用户失败: \(response.msg ?? "未知错误")")
                    completion(.failure(.custom(message: response.msg ?? "添加用户失败")))
                }
            case .failure(let error):
                print("❌ 添加用户请求失败: \(error.localizedDescription)")
                completion(.failure(error))
            }
        }
    }

    // MARK: - 公司用户管理相关方法

    /// 获取公司用户列表
    /// - Parameters:
    ///   - companyId: 公司ID
    ///   - keyword: 搜索关键词（可选）
    ///   - pageNum: 页码
    ///   - pageSize: 每页大小
    ///   - completion: 完成回调
    func getCompanyUsers(
        companyId: String,
        keyword: String? = nil,
        pageNum: Int,
        pageSize: Int,
        completion: @escaping (Result<([CompanyUser], Int), NetworkError>) -> Void
    ) {
        var parameters: [String: Any] = [
            "companyId": companyId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]
        
        if let keyword = keyword, !keyword.isEmpty {
            parameters["keyword"] = keyword
        }
        
        guard var urlComponents = URLComponents(string: baseURL + Constants.API.getCompanyUsers) else {
            completion(.failure(.invalidURL))
            return
        }
        urlComponents.queryItems = parameters.map { URLQueryItem(name: $0.key, value: "\($0.value)") }
        
        guard let url = urlComponents.url else {
            completion(.failure(.invalidURL))
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        
        if let authHeader = TokenManager.shared.getAuthorizationHeader() {
            request.setValue(authHeader, forHTTPHeaderField: "Authorization")
        }
        
        print("🌐 获取公司用户列表URL: \(url)")
        
        let task = session.dataTask(with: request) { data, response, error in
            if let error = error {
                DispatchQueue.main.async {
                    completion(.failure(.networkError(error)))
                }
                return
            }
            
            guard let httpResponse = response as? HTTPURLResponse else {
                DispatchQueue.main.async {
                    completion(.failure(.custom(message: "无效的响应")))
                }
                return
            }
            
            guard httpResponse.statusCode == 200 else {
                DispatchQueue.main.async {
                    completion(.failure(.serverError(statusCode: httpResponse.statusCode)))
                }
                return
            }
            
            guard let data = data else {
                DispatchQueue.main.async {
                    completion(.failure(.noData))
                }
                return
            }
            
            // 打印原始响应数据
            if let jsonString = String(data: data, encoding: .utf8) {
                print("📥 公司用户列表响应: \(jsonString)")
            }
            
            do {
                let decoder = JSONDecoder()
                let response = try decoder.decode(BaseResponse<[CompanyUser]>.self, from: data)
                
                if response.isSuccess, let users = response.data {
                    DispatchQueue.main.async {
                        completion(.success((users, response.total ?? 0)))
                    }
                } else {
                    DispatchQueue.main.async {
                        completion(.failure(.custom(message: response.msg ?? "获取公司用户列表失败")))
                    }
                }
            } catch {
                print("❌ 解析公司用户列表失败: \(error)")
                DispatchQueue.main.async {
                    completion(.failure(.decodingError))
                }
            }
        }
        
        task.resume()
    }

    // MARK: - 部门/职位相关方法

    /// 获取部门列表
    /// - Parameters:
    ///   - companyId: 公司ID
    ///   - completion: 完成回调，返回部门列表
    func getDepartments(companyId: String, completion: @escaping (Result<[Department], NetworkError>) -> Void) {
        let parameters: [String: Any] = ["companyId": companyId]
        
        // 统一走 request 方法（APIEndpoint 声明 path 与 method）
        request(endpoint: .getDepartments, parameters: parameters) { (result: Result<BaseResponse<[Department]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let departments = response.data {
                    completion(.success(departments))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取部门列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    // MARK: - 部门/职位相关方法

    /// 获取职位列表
    /// - Parameters:
    ///   - departmentId: 部门ID
    ///   - completion: 完成回调，返回职位列表
    func getPositions(departmentId: String, completion: @escaping (Result<[Position], NetworkError>) -> Void) {
        let parameters: [String: Any] = ["departmentId": departmentId]
        
        // 使用封装好的 request 方法发起网络请求
        request(endpoint: .getPositions, parameters: parameters) { (result: Result<BaseResponse<[Position]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let positions = response.data {
                    completion(.success(positions))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取职位列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
    
    /// 搜索租户用户
    /// - Parameters:
    ///   - tenantId: 租户ID
    ///   - companyId: 公司ID
    ///   - keyword: 搜索关键词（姓名或工号）
    ///   - pageNum: 页码
    ///   - pageSize: 每页大小
    ///   - completion: 完成回调
    func searchTenantUsers(
        tenantId: String,
        companyId: String,
        keyword: String,
        pageNum: Int,
        pageSize: Int,
        completion: @escaping (Result<([SearchUserResult], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "tenantId": tenantId,
            "companyId": companyId,
            "keyword": keyword,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]
        
        request(endpoint: .searchTenantUsers, parameters: parameters) { (result: Result<BaseResponse<[SearchUserResult]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let users = response.data {
                    completion(.success((users, response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "搜索租户用户失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    // MARK: - 提示词管理相关方法

    /// 获取提示词列表（支持分页和关键词搜索）
    /// - Parameters:
    ///   - tenantId: 租户ID
    ///   - keyword: 搜索关键词（可选）
    ///   - pageNum: 页码
    ///   - pageSize: 每页大小
    ///   - completion: 完成回调
    func getPromptList(
        tenantId: String,
        keyword: String = "",
        pageNum: Int = 1,
        pageSize: Int = 20,
        completion: @escaping (Result<([Prompt], Int), NetworkError>) -> Void
    ) {
        var parameters: [String: Any] = [
            "tenantId": tenantId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]
        
        if !keyword.isEmpty {
            parameters["keyword"] = keyword
        }
        
        request(endpoint: .getPromptList, parameters: parameters) { (result: Result<BaseResponse<[Prompt]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let prompts = response.data {
                    completion(.success((prompts, response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取提示词列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 删除提示词
    /// - Parameters:
    ///   - promptId: 提示词ID
    ///   - completion: 完成回调，返回删除数量
    func deletePrompt(promptId: String, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        request(endpoint: .deletePrompt(promptId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "删除提示词失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 更新提示词（通过ID）
    /// - Parameters:
    ///   - id: 提示词ID
    ///   - prompt: 提示词内容
    ///   - tenantId: 租户ID
    ///   - completion: 完成回调
    func updatePromptById(id: String, prompt: String, tenantId: String, completion: @escaping (Result<Bool, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "id": id,
            "prompt": prompt,
            "tenantId": tenantId
        ]
        
        request(endpoint: .updatePrompt, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data > 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "更新提示词失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 新增提示词
    /// - Parameters:
    ///   - prompt: 提示词内容
    ///   - tenantId: 租户ID
    ///   - completion: 完成回调
    func insertPrompt(prompt: String, tenantId: String, completion: @escaping (Result<Bool, NetworkError>) -> Void) {
        let parameters: [String: Any] = [
            "prompt": prompt,
            "tenantId": tenantId
        ]
        
        request(endpoint: .insertPrompt, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data > 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "添加提示词失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
}

// 登录响应模型
struct LoginResponse {
    let userData: User
    let token: String
}

// MARK: - 音乐模块接口（music-service）
extension HTTPClient {

    /// 获取搜索框的推荐关键词歌曲
    /// 接口：GET /service/music/getKeywordMusic（data 为单曲对象）
    /// - Parameter completion: 成功返回推荐歌曲，失败返回错误

    /// 会员套餐列表
    /// 接口：GET /service/pay/getVipPackageList（只返回上架套餐，按 sort、id 升序）
    func getVipPackageList(completion: @escaping (Result<[VipPackage], NetworkError>) -> Void) {
        request(endpoint: .getVipPackageList) { (result: Result<BaseResponse<[VipPackage]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? []))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取套餐列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 创建会员订单（只下单不改会员状态）
    /// 接口：POST /service/pay/createVipOrder?packageId=
    func createVipOrder(
        packageId: Int,
        completion: @escaping (Result<VipOrder, NetworkError>) -> Void
    ) {
        request(endpoint: .createVipOrder, query: ["packageId": packageId]) { (result: Result<BaseResponse<VipOrder>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let order = response.data {
                    completion(.success(order))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "创建订单失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 支付会员订单（mock 支付，调用即成功并开通/续费会员）
    /// 接口：POST /service/pay/payVipOrder?orderNo=
    func payVipOrder(
        orderNo: String,
        completion: @escaping (Result<VipOrder, NetworkError>) -> Void
    ) {
        request(endpoint: .payVipOrder, query: ["orderNo": orderNo]) { (result: Result<BaseResponse<VipOrder>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let order = response.data {
                    completion(.success(order))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "支付失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 查询当前用户的会员情况（最近一次）
    /// 查询某首歌的待支付单曲订单
    /// 接口：GET /service/pay/getPendingMusicOrder?musicId=（文档 docs/api/pay.md）
    /// - Note: 有待支付订单时 `createMusicOrder` 会被拦截，点购买先调这个
    func getPendingMusicOrder(
        musicId: Int,
        completion: @escaping (Result<PendingMusicOrder, NetworkError>) -> Void
    ) {
        request(endpoint: .getPendingMusicOrder, parameters: ["musicId": musicId]) { (result: Result<BaseResponse<PendingMusicOrder>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let order = response.data {
                    completion(.success(order))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "查询待支付订单失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 创建单曲订单（待支付）
    /// 接口：POST /service/pay/createMusicOrder?musicId=
    func createMusicOrder(
        musicId: Int,
        completion: @escaping (Result<MusicOrder, NetworkError>) -> Void
    ) {
        request(endpoint: .createMusicOrder, query: ["musicId": musicId]) { (result: Result<BaseResponse<MusicOrder>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let order = response.data {
                    completion(.success(order))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "创建订单失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 支付单曲订单（mock 支付），支付成功后写入已购权益（永久有效）
    /// 接口：POST /service/pay/payMusicOrder?orderNo=
    func payMusicOrder(
        orderNo: String,
        completion: @escaping (Result<MusicOrder, NetworkError>) -> Void
    ) {
        request(endpoint: .payMusicOrder, query: ["orderNo": orderNo]) { (result: Result<BaseResponse<MusicOrder>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let order = response.data {
                    completion(.success(order))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "支付失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 查询当前用户的待支付会员订单
    /// 接口：GET /service/pay/getPendingVipOrder（文档 docs/api/pay.md）
    func getPendingVipOrder(
        completion: @escaping (Result<PendingVipOrder, NetworkError>) -> Void
    ) {
        request(endpoint: .getPendingVipOrder) { (result: Result<BaseResponse<PendingVipOrder>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let order = response.data {
                    completion(.success(order))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "查询待支付订单失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 取消待支付的会员订单（待支付 → 已取消）
    /// 接口：POST /service/pay/cancelVipOrder?orderNo=
    func cancelVipOrder(
        orderNo: String,
        completion: @escaping (Result<VipOrder, NetworkError>) -> Void
    ) {
        request(endpoint: .cancelVipOrder, query: ["orderNo": orderNo]) { (result: Result<BaseResponse<VipOrder>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let order = response.data {
                    completion(.success(order))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "取消订单失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 接口：GET /service/pay/getUserVipInfo
    /// - Note: 没有会员记录时后端 `data` 为 null，这里返回 `.success(nil)`，不当作错误。
    func getUserVipInfo(completion: @escaping (Result<MusicUserVipInfo?, NetworkError>) -> Void) {
        request(endpoint: .getUserVipInfo) { (result: Result<BaseResponse<MusicUserVipInfo>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取会员信息失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 猜你喜欢（播放热度榜，分页）
    /// 接口：GET /service/music/getRecommendMusic?pageNum=&pageSize=
    /// - Note: 按 `music_play_stat.play_count` 降序；列表不返回播放地址（播放要走 `getMusicDetail`）
    func getRecommendMusic(
        pageNum: Int = 1,
        pageSize: Int = Constants.MusicConfig.pageSize,
        completion: @escaping (Result<([Music], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getRecommendMusic, parameters: parameters) { (result: Result<BaseResponse<[Music]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取推荐歌曲失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 歌曲详情（播放页用）
    /// 接口：GET /service/music/getMusicDetail?musicId=
    ///
    /// 所有音乐列表接口都不返回 `localPlayUrl`（试听/完整地址都为空），播放地址只能由本接口下发：
    /// 免费歌曲 / 有效会员返回完整地址；会员歌曲 + 非会员返回试听地址并带 `isPreview=true`。
    /// 同时返回 `duration`（歌曲总时长，秒）。
    func getMusicDetail(
        musicId: Int,
        completion: @escaping (Result<Music, NetworkError>) -> Void
    ) {
        request(endpoint: .getMusicDetail, parameters: ["musicId": musicId]) { (result: Result<BaseResponse<Music>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let music = response.data {
                    completion(.success(music))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取歌曲详情失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    func getKeywordMusic(completion: @escaping (Result<Music, NetworkError>) -> Void) {
        request(endpoint: .getKeywordMusic) { (result: Result<BaseResponse<Music>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let music = response.data {
                    completion(.success(music))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取推荐关键词失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 获取首页所有分类模块
    /// 接口：GET /service/music/getMusicCategory（data 为数组）
    func getMusicCategory(completion: @escaping (Result<[MusicCategory], NetworkError>) -> Void) {
        request(endpoint: .getMusicCategory) { (result: Result<BaseResponse<[MusicCategory]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? []))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取音乐分类失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 根据分类 id 获取音乐列表（分页）
    /// 接口：GET /service/music/getMusicListByCategoryId?categoryId=&pageNum=&pageSize=
    /// - Parameters:
    ///   - categoryId: 分类 id
    ///   - pageNum: 页码，从 1 开始
    ///   - pageSize: 每页数量（首页模块取 3 条）
    ///   - completion: 成功返回（歌曲数组, 总条数）
    func getMusicListByCategoryId(
        categoryId: Int,
        pageNum: Int = 1,
        pageSize: Int = 3,
        completion: @escaping (Result<([Music], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "categoryId": categoryId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getMusicListByCategoryId, parameters: parameters) { (result: Result<BaseResponse<[Music]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取音乐列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 根据分类 id 获取歌手列表（分页）
    /// 接口：GET /service/music/getMusicAuthorListByCategoryId?categoryId=&pageNum=&pageSize=
    /// - Parameter categoryId: 歌手分类 id，0 表示全部（首页「推荐歌手」模块用 0）
    /// - Returns: 成功返回（歌手数组, 总条数）
    func getMusicAuthorListByCategoryId(
        categoryId: Int = 0,
        pageNum: Int = 1,
        pageSize: Int = 4,
        completion: @escaping (Result<([MusicAuthor], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "categoryId": categoryId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getMusicAuthorListByCategoryId, parameters: parameters) { (result: Result<BaseResponse<[MusicAuthor]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取歌手列表失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 点赞（喜欢）音乐
    /// 接口：POST /service/music/insertMusicLike/{musicId}
    /// - Returns: 影响行数，> 0 表示成功
    func insertMusicLike(musicId: Int, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        request(endpoint: .insertMusicLike(musicId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "点赞失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 取消点赞（取消喜欢）音乐
    /// 接口：DELETE /service/music/deleteMusicLike/{musicId}
    /// - Returns: 影响行数，> 0 表示成功
    func deleteMusicLike(musicId: Int, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        request(endpoint: .deleteMusicLike(musicId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "取消点赞失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
}

// MARK: - 我的页面（收藏 / 播放记录 / 关注歌手 / 收藏夹）
extension HTTPClient {

    /// 搜索歌曲
    /// 接口：GET /service/music/searchMusic
    /// - Parameters:
    ///   - keyword: 关键词
    ///   - searchMode: `normal` 普通模糊搜索（默认）/ `smart` 大模型智能搜索
    ///   - modelId: 智能模式必填，chat_model 表里的模型 id
    func searchMusic(
        keyword: String,
        pageNum: Int = 1,
        pageSize: Int = Constants.MusicConfig.pageSize,
        searchMode: String = SearchMode.normal.rawValue,
        modelId: String? = nil,
        completion: @escaping (Result<([Music], Int), NetworkError>) -> Void
    ) {
        var parameters: [String: Any] = [
            "keyword": keyword,
            "pageNum": pageNum,
            "pageSize": pageSize,
            "searchMode": searchMode
        ]
        // 智能搜索才需要模型 id
        if searchMode == SearchMode.smart.rawValue {
            if let modelId = modelId, !modelId.isEmpty {
                parameters["modelId"] = modelId
            }
        }

        request(endpoint: .searchMusic, parameters: parameters) { (result: Result<BaseResponse<[Music]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "搜索失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 获取某个歌手的歌曲列表
    /// 接口：GET /service/music/getMusicListByAuthorId?authorId=&pageNum=&pageSize=
    /// - Parameter authorId: 歌手 id（不是歌手表主键 id）
    func getMusicListByAuthorId(
        authorId: Int,
        pageNum: Int = 1,
        pageSize: Int = Constants.MusicConfig.pageSize,
        completion: @escaping (Result<([Music], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "authorId": authorId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getMusicListByAuthorId, parameters: parameters) { (result: Result<BaseResponse<[Music]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取歌手歌曲失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 我喜欢的歌曲
    /// 接口：GET /service/music/getMusicLike?pageNum=&pageSize=
    func getMusicLike(
        pageNum: Int = 1,
        pageSize: Int = 5,
        completion: @escaping (Result<([Music], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = ["pageNum": pageNum, "pageSize": pageSize]

        request(endpoint: .getMusicLike, parameters: parameters) { (result: Result<BaseResponse<[Music]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取喜欢的歌曲失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 上报播放记录（开始播放某首歌时调用）
    /// 接口：POST /service/music/insertMusicRecord
    /// - Parameters:
    ///   - musicId: 歌曲 id
    ///   - platform: 平台（ios）
    ///   - version: App 版本号
    ///   - device: 设备型号（iPhone / iPad）
    ///   - categoryId: 播放时所在分类的 id（可选：分类列表返回的歌曲带这个字段，搜索 / 歌手列表没有，有就传没有就不传）
    /// - Note: 与 uniapp `useStore.setMusic / setClassifyMusic` 一致，只在真正播放时上报，失败不影响播放。
    func insertMusicRecord(
        musicId: Int,
        platform: String = Constants.ClientInfo.platform,
        version: String = Constants.ClientInfo.version,
        device: String = Constants.ClientInfo.device,
        categoryId: Int? = nil,
        completion: ((Result<MusicRecord, NetworkError>) -> Void)? = nil
    ) {
        var parameters: [String: Any] = [
            "musicId": musicId,
            "platform": platform,
            "version": version,
            "device": device
        ]
        // 分类列表来的歌曲带 categoryId（后端据此写类别播放统计），其它来源不传
        if let categoryId = categoryId {
            parameters["categoryId"] = categoryId
        }

        request(endpoint: .insertMusicRecord, parameters: parameters) { (result: Result<BaseResponse<MusicRecord>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion?(.success(response.data ?? MusicRecord()))
                } else {
                    completion?(.failure(.custom(message: response.msg ?? "上报播放记录失败")))
                }
            case .failure(let error):
                completion?(.failure(error))
            }
        }
    }

    /// 上报本次播放时长（播完 / 切歌 / 退出 App 时调用，播放中不心跳上报）
    /// 接口：POST /service/music/updateMusicRecordPlayDuration
    /// - Parameters:
    ///   - recordId: `insertMusicRecord` 返回的 `data.id`（按记录粒度上报）
    ///   - playDuration: 本次实际播放时长（秒，不含暂停）
    /// - Note: 服务端是「覆盖式 + 只增不减」（取 max(旧值, 新值)），重复上报同值幂等。
    func updateMusicRecordPlayDuration(
        recordId: Int,
        playDuration: Int,
        completion: ((Result<MusicRecordDurationResult, NetworkError>) -> Void)? = nil
    ) {
        let parameters: [String: Any] = [
            "recordId": recordId,
            "playDuration": playDuration
        ]

        request(endpoint: .updateMusicRecordPlayDuration, parameters: parameters) { (result: Result<BaseResponse<MusicRecordDurationResult>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion?(.success(response.data ?? MusicRecordDurationResult()))
                } else {
                    completion?(.failure(.custom(message: response.msg ?? "上报播放时长失败")))
                }
            case .failure(let error):
                completion?(.failure(error))
            }
        }
    }

    /// 我最近播放的歌曲
    /// 接口：GET /service/music/getMusicRecord?pageNum=&pageSize=
    func getMusicRecord(
        pageNum: Int = 1,
        pageSize: Int = 10,
        completion: @escaping (Result<([Music], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = ["pageNum": pageNum, "pageSize": pageSize]

        request(endpoint: .getMusicRecord, parameters: parameters) { (result: Result<BaseResponse<[Music]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取播放记录失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 我关注的歌手
    /// 接口：GET /service/music/getFavoriteAuthor?pageNum=&pageSize=
    func getFavoriteAuthor(
        pageNum: Int = 1,
        pageSize: Int = 5,
        completion: @escaping (Result<([MusicAuthor], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = ["pageNum": pageNum, "pageSize": pageSize]

        request(endpoint: .getFavoriteAuthor, parameters: parameters) { (result: Result<BaseResponse<[MusicAuthor]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取关注的歌手失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 关注歌手
    /// 接口：POST /service/music/insertFavoriteAuthor/{authorId}
    func insertFavoriteAuthor(authorId: Int, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        request(endpoint: .insertFavoriteAuthor(authorId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "关注失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 歌手分类列表（华语 / 华语男歌手 / 欧美组合 …）
    /// 接口：GET /service/music/getMusicAuthorCategory
    func getMusicAuthorCategory(completion: @escaping (Result<[MusicAuthorCategory], NetworkError>) -> Void) {
        request(endpoint: .getMusicAuthorCategory) { (result: Result<BaseResponse<[MusicAuthorCategory]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? []))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取歌手分类失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 取消关注歌手
    /// 接口：DELETE /service/music/deleteFavoriteAuthor/{authorId}
    func deleteFavoriteAuthor(authorId: Int, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        request(endpoint: .deleteFavoriteAuthor(authorId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "取消关注失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 评论总数
    /// 接口：GET /service/social/getCommentCount?relationId=&type=
    func getCommentCount(
        relationId: Int,
        type: String = Constants.CircleConfig.musicType,
        completion: @escaping (Result<Int, NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = ["relationId": relationId, "type": type]

        request(endpoint: .getCommentCount, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取评论数失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 一级评论列表（含二级回复在 `replyList` 里）
    /// 接口：GET /service/social/getTopCommentList?relationId=&type=&pageNum=&pageSize=
    func getTopCommentList(
        relationId: Int,
        type: String = Constants.CircleConfig.musicType,
        pageNum: Int = 1,
        pageSize: Int = Constants.CircleConfig.pageSize,
        completion: @escaping (Result<([CircleComment], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "relationId": relationId,
            "type": type,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getTopCommentList, parameters: parameters) { (result: Result<BaseResponse<[CircleComment]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取评论失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 查询音乐是否已在收藏夹里（1 = 已收藏）
    /// 接口：GET /service/music/isMusicFavorite/{musicId}
    func isMusicFavorite(musicId: Int, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        request(endpoint: .isMusicFavorite(musicId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "查询收藏状态失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 把音乐加入 / 移出收藏夹
    /// 接口：POST /service/music/insertMusicFavorite/{musicId}
    /// - Parameter favoriteIds: 勾选的收藏夹 id；传空数组表示取消收藏
    /// - Returns: 影响行数
    /// - Note: 后端 body 直接是 int 数组（`[21, 22]`），注意不是 `[{favoriteId: 21}]`
    ///   —— uniapp 旧客户端传对象数组，会被后端 422 拒绝，这里按接口文档修正。
    func insertMusicFavorite(
        musicId: Int,
        favoriteIds: [Int],
        completion: @escaping (Result<Int, NetworkError>) -> Void
    ) {
        guard let data = try? JSONSerialization.data(withJSONObject: favoriteIds) else {
            completion(.failure(.custom(message: "参数序列化失败")))
            return
        }

        request(endpoint: .insertMusicFavorite(musicId), customBody: data) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "收藏失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 某个收藏夹里的歌曲
    /// 接口：GET /service/music/getMusicListByFavoriteId?favoriteId=&pageNum=&pageSize=
    func getMusicListByFavoriteId(
        favoriteId: Int,
        pageNum: Int = 1,
        pageSize: Int = Constants.MusicConfig.pageSize,
        completion: @escaping (Result<([Music], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "favoriteId": favoriteId,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getMusicListByFavoriteId, parameters: parameters) { (result: Result<BaseResponse<[Music]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取收藏夹歌曲失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 我的收藏夹列表
    /// 接口：GET /service/music/getFavoriteDirectory?musicId=
    /// - Parameter musicId: 后端必填，用于标记「当前歌曲是否已在该收藏夹」；
    ///   我的页面没有当前歌曲时传当前播放歌曲 id 或第一首喜欢的歌曲 id
    func getFavoriteDirectory(
        musicId: Int,
        completion: @escaping (Result<[FavoriteDirectory], NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = ["musicId": musicId]

        request(endpoint: .getFavoriteDirectory, parameters: parameters) { (result: Result<BaseResponse<[FavoriteDirectory]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? []))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取收藏夹失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 新建收藏夹
    /// 接口：POST /service/music/insertFavoriteDirectory
    func insertFavoriteDirectory(name: String, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        let parameters: [String: Any] = ["name": name]

        request(endpoint: .insertFavoriteDirectory, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "新建收藏夹失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 删除收藏夹
    /// 接口：DELETE /service/music/deleteFavoriteDirectory/{favoriteId}
    func deleteFavoriteDirectory(favoriteId: Int, completion: @escaping (Result<Int, NetworkError>) -> Void) {
        request(endpoint: .deleteFavoriteDirectory(favoriteId)) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "删除收藏夹失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
}

// MARK: - 音乐圈 / 社交模块接口
extension HTTPClient {

    /// 发布音乐圈动态
    /// 接口：POST /service/circle/insertCircle（body：content、imgs、relationId、type、permission）
    /// - Parameters:
    ///   - content: 文字内容
    ///   - relationId: 关联歌曲 id（分享音乐时为 musicId）
    ///   - permission: 1 = 公开，0 = 私密
    /// - Returns: 新动态 id
    func insertCircle(
        content: String,
        relationId: Int,
        type: String = Constants.CircleConfig.musicType,
        permission: Int = Constants.CircleConfig.permissionPublic,
        completion: @escaping (Result<Int, NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "content": content,
            "imgs": "",
            "relationId": relationId,
            "type": type,
            "permission": permission
        ]

        request(endpoint: .insertCircle, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data ?? 0))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "发布失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 获取音乐圈动态列表
    /// 接口：GET /service/circle/getCircleListByType?type=MUSIC&pageNum=&pageSize=
    /// - Parameters:
    ///   - type: 动态类型，音乐圈为 `MUSIC`
    ///   - pageNum: 页码，从 1 开始
    ///   - pageSize: 每页数量
    ///   - completion: 成功返回（动态数组, 总条数）
    func getCircleListByType(
        type: String = Constants.CircleConfig.musicType,
        pageNum: Int = 1,
        pageSize: Int = Constants.CircleConfig.pageSize,
        completion: @escaping (Result<([MusicCircle], Int), NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "type": type,
            "pageNum": pageNum,
            "pageSize": pageSize
        ]

        request(endpoint: .getCircleListByType, parameters: parameters) { (result: Result<BaseResponse<[MusicCircle]>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success((response.data ?? [], response.total ?? 0)))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "获取音乐圈失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 点赞
    /// 接口：POST /service/social/saveLike（body：type、relationId）
    /// - Note: 后端目前会返回 FAIL（`LikeSchema` 未定义），但数据其实已经写库，
    ///   调用方需要按「乐观更新」处理，见 `MusicCirclePage.toggleLike`。
    func saveLike(
        type: String = Constants.CircleConfig.musicCircleRelation,
        relationId: Int,
        completion: @escaping (Result<CircleLike?, NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "type": type,
            "relationId": relationId
        ]

        request(endpoint: .saveLike, parameters: parameters) { (result: Result<BaseResponse<CircleLike>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(response.data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "点赞失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 取消点赞
    /// 接口：DELETE /service/social/deleteLike?relationId=&type=
    /// - Returns: 影响行数，> 0 表示成功
    func deleteLike(
        relationId: Int,
        type: String = Constants.CircleConfig.musicCircleRelation,
        completion: @escaping (Result<Int, NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "relationId": relationId,
            "type": type
        ]

        request(endpoint: .deleteLike, parameters: parameters) { (result: Result<BaseResponse<Int>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess, let data = response.data {
                    completion(.success(data))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "取消点赞失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }

    /// 新增评论
    /// 接口：POST /service/social/insertComment（body：content、parentId、topId、relationId、type）
    /// - Parameters:
    ///   - topId: 一级评论 id（回复一级评论时传它的 id，否则传 nil）
    ///   - parentId: 被回复的评论 id（回复二级评论时传它，否则传 nil）
    /// - Note: 后端的 data 返回 null，调用方需要本地构造一条评论对象用于展示。
    func insertComment(
        type: String = Constants.CircleConfig.musicCircleRelation,
        relationId: Int,
        content: String,
        topId: Int? = nil,
        parentId: Int? = nil,
        completion: @escaping (Result<Void, NetworkError>) -> Void
    ) {
        let parameters: [String: Any] = [
            "type": type,
            "relationId": relationId,
            "content": content,
            "topId": topId ?? 0,
            "parentId": parentId ?? 0
        ]

        request(endpoint: .insertComment, parameters: parameters) { (result: Result<BaseResponse<EmptyData>, NetworkError>) in
            switch result {
            case .success(let response):
                if response.isSuccess {
                    completion(.success(()))
                } else {
                    completion(.failure(.custom(message: response.msg ?? "评论失败")))
                }
            case .failure(let error):
                completion(.failure(error))
            }
        }
    }
}
