//
//  AgentChatService.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation

/// 智能体对话（HTTP 流式）
///
/// 接口：`POST /service/agent/chat`（文档 `docs/api/agent.md`）
/// - 入参：Body（`prompt`、`chatId`、`modelId`、`showThink`、`tenant_id`），身份靠 `Authorization` 头
/// - 出参：`text/plain` 流式文本（**不是 ResultEntity**），结尾带 `[completed]` 结束标记
/// - 原来用的 `WS /service/chat/ws/chat` 已废弃，改用这个接口
///
/// 用 `URLSession.bytes(for:)` 逐块读流；UTF-8 多字节字符可能跨块，所以按字节攒到能解码为止再吐出去。
final class AgentChatService {
    static let shared = AgentChatService()

    /// 当前正在跑的流（发新消息 / 离开页面时取消）
    private var task: Task<Void, Never>?

    private init() {}

    /// 开始一次流式对话
    /// - Parameters:
    ///   - onChunk: 增量文本（已去掉 `[completed]` 结束标记）
    ///   - onComplete: 结束回调（`error` 为空表示正常结束）
    func chat(
        prompt: String,
        chatId: String,
        modelId: String,
        showThink: Bool = Constants.ChatConfig.showThink,
        tenantId: String = "",
        onChunk: @escaping (String) -> Void,
        onComplete: @escaping (String?) -> Void
    ) {
        cancel()

        guard let url = URL(string: Constants.baseURL + Constants.API.agentChat) else {
            onComplete("无效的接口地址")
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let authHeader = TokenManager.shared.getAuthorizationHeader() {
            request.setValue(authHeader, forHTTPHeaderField: "Authorization")
        }
        request.timeoutInterval = 120

        let body: [String: Any] = [
            "prompt": prompt,
            "chatId": chatId,
            "modelId": modelId,
            "showThink": showThink,
            "tenant_id": tenantId
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        task = Task { [weak self] in
            var buffer = Data()
            // 已解码但还没吐出去的尾巴：留 11 个字符，防止 [completed] / [done] 被拆成多块漏检
            var pending = ""
            var isEnded = false
            func emit(_ text: String) {
                guard !text.isEmpty else { return }
                DispatchQueue.main.async { onChunk(text) }
            }
            do {
                let (bytes, _) = try await URLSession.shared.bytes(for: request)
                for try await byte in bytes {
                    if Task.isCancelled { break }
                    buffer.append(byte)
                    // 汉字是多字节，攒到能解码时再处理
                    guard let text = String(data: buffer, encoding: .utf8) else { continue }
                    buffer.removeAll(keepingCapacity: true)
                    pending += text

                    // 遇到结束标记：把标记前面剩下的文字吐出去，然后收工
                    if let range = pending.range(of: "[completed]") ?? pending.range(of: "[done]") {
                        emit(String(pending[..<range.lowerBound]))
                        pending = ""
                        isEnded = true
                        break
                    }

                    // 还没到结束标记：吐掉除尾部 11 个字符以外的内容
                    if pending.count > 11 {
                        let cut = pending.index(pending.endIndex, offsetBy: -11)
                        emit(String(pending[..<cut]))
                        pending = String(pending[cut...])
                    }
                }
                // 流结束却没收到结束标记：把残留内容也吐出去
                if !isEnded, !buffer.isEmpty, let rest = String(data: buffer, encoding: .utf8) {
                    pending += rest
                }
                if !isEnded && !pending.isEmpty { emit(pending) }

                self?.task = nil
                DispatchQueue.main.async { onComplete(nil) }
            } catch {
                if Task.isCancelled { return }
                self?.task = nil
                DispatchQueue.main.async { onComplete(error.localizedDescription) }
            }
        }
    }

    /// 取消当前流式回复（切换/离开页面时调用）
    func cancel() {
        task?.cancel()
        task = nil
    }
}
