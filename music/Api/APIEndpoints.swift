// chat/chat/Api/APIEndpoints.swift

import Foundation

enum APIEndpoint {
    // 定义所有接口路径
    case login
    case register
    case logout
    case getUserData
    case sendEmailVertifyCode
    case loginByEmail
    case getTenantList
    case getModelList(String)  // 改为必传参数，companyId 不能为 nil
    case addModel
    case deleteModel(String)
    case updateModel
    case getDirectoryList
    case getDocListByDirId
    case getPublicDocList
    case createDir
    case getChatSessionList
    case getChatHistoryDetail
    case uploadDoc
    case deleteDoc(String)
    case updateDocPermission
    case updateUser
    case updateAvater
    case vertifyUser
    case resetPassword
    case updatePassword
    case getPrompt
    case updatePrompt
    case getCompanyList

    case getTenantUserList
    case getCompanyUsers
    case addTenantUser(String, String)

    case addAdmin(String, String)
    case cancelAdmin(String, String)
    case searchCompanyUsers

    case addCompanyUser
    case searchTenantUsers    
    case getDepartments
    case getPositions

    case getPromptList
    case deletePrompt(String)
    case insertPrompt
    
    // MARK: - 音乐模块
    case getKeywordMusic
    case getMusicDetail
    case getRecommendMusic
    case getMusicCategory
    case getMusicListByCategoryId
    case getMusicAuthorListByCategoryId
    case searchMusic
    case getMusicListByAuthorId
    case insertMusicLike(Int)
    case deleteMusicLike(Int)

    // MARK: - 音乐圈 / 社交模块
    case getCircleListByType
    case saveLike
    case deleteLike
    case insertComment
    case getCommentCount
    case getTopCommentList
    case insertCircle

    // MARK: - 我的页面
    case getMusicLike
    case getMusicRecord
    case insertMusicRecord
    case updateMusicRecordPlayDuration
    case getUserVipInfo
    case getVipPackageList
    case createVipOrder
    case payVipOrder
    case getPendingVipOrder
    case cancelVipOrder
    case getPendingMusicOrder
    case createMusicOrder
    case payMusicOrder
    case getFavoriteAuthor
    case getMusicAuthorCategory
    case insertFavoriteAuthor(Int)
    case deleteFavoriteAuthor(Int)
    case getFavoriteDirectory
    case insertFavoriteDirectory
    case getMusicListByFavoriteId
    case isMusicFavorite(Int)
    case insertMusicFavorite(Int)
    case deleteFavoriteDirectory(Int)
    
    var path: String {
        switch self {
        case .login:
            return Constants.API.login
        case .register:
            return Constants.API.register
        case .logout:
            return Constants.API.logout
        case .getUserData:
            return Constants.API.getUserData
        case .sendEmailVertifyCode:
            return Constants.API.sendEmailVertifyCode
        case .loginByEmail:
            return Constants.API.loginByEmail
        case .getTenantList:
            return Constants.API.getTenantList
        case .getModelList:
            return Constants.API.getModelList
        case .addModel:
            return Constants.API.addModel
        case .deleteModel(let modelId):
            return Constants.API.deleteModel.replacingOccurrences(of: "{modelId}", with: modelId)
        case .updateModel:
            return Constants.API.updateModel
        case .getDirectoryList:
            return Constants.API.getDirectoryList
        case .getDocListByDirId:
            return Constants.API.getDocListByDirId
        case .getPublicDocList:
            return Constants.API.getPublicDocList
        case .createDir:
            return Constants.API.createDir
        case .getChatSessionList:
            return Constants.API.getChatSessionList
        case .getChatHistoryDetail:
            return Constants.API.getChatHistoryDetail
        case .uploadDoc:
            return Constants.API.uploadDoc
        case .deleteDoc(let docId):
            return Constants.API.deleteDoc.replacingOccurrences(of: "{docId}", with: docId)
        case .updateDocPermission:
            return Constants.API.updateDocPermission
        case .updateUser:
            return Constants.API.updateUser
        case .updateAvater:
            return Constants.API.updateAvater
        case .vertifyUser:
            return Constants.API.vertifyUser
        case .resetPassword:
            return Constants.API.resetPassword
        case .updatePassword:
            return Constants.API.updatePassword
        case .getPrompt:
            return Constants.API.getPrompt
        case .updatePrompt:
            return Constants.API.updatePrompt
        case .getCompanyList:
            return Constants.API.getCompanyList
        case .getTenantUserList:
            return Constants.API.getTenantUserList
        case .getCompanyUsers:
            return Constants.API.getCompanyUsers
        case .addCompanyUser:
            return Constants.API.addCompanyUser
        case .addTenantUser(let tenantId, let userId):
            return Constants.API.addTenantUser
                .replacingOccurrences(of: "{tenantId}", with: tenantId)
                .replacingOccurrences(of: "{userId}", with: userId)
        case .addAdmin(let tenantId, let userId):
            return Constants.API.addAdmin
                .replacingOccurrences(of: "{tenantId}", with: tenantId)
                .replacingOccurrences(of: "{userId}", with: userId)
        case .cancelAdmin(let tenantId, let userId):
            return Constants.API.cancelAdmin
                .replacingOccurrences(of: "{tenantId}", with: tenantId)
                .replacingOccurrences(of: "{userId}", with: userId)
        case .searchCompanyUsers:
            return Constants.API.searchCompanyUsers
        case .searchTenantUsers:
            return Constants.API.searchTenantUsers
        case .getDepartments:
            return Constants.API.getDepartments
        case .getPositions:
            return Constants.API.getPositions
        case .getPromptList:
            return Constants.API.getPromptList
        case .deletePrompt(let promptId):
            return Constants.API.deletePrompt
                .replacingOccurrences(of: "{tenantId}", with: promptId)
        case .insertPrompt:
            return Constants.API.insertPrompt
        case .getKeywordMusic:
            return Constants.API.getKeywordMusic
        case .getMusicDetail:
            return Constants.API.getMusicDetail
        case .getRecommendMusic:
            return Constants.API.getRecommendMusic
        case .getMusicCategory:
            return Constants.API.getMusicCategory
        case .getMusicListByCategoryId:
            return Constants.API.getMusicListByCategoryId
        case .getMusicAuthorListByCategoryId:
            return Constants.API.getMusicAuthorListByCategoryId
        case .searchMusic:
            return Constants.API.searchMusic
        case .getMusicListByAuthorId:
            return Constants.API.getMusicListByAuthorId
        case .insertMusicLike(let musicId):
            return Constants.API.insertMusicLike.replacingOccurrences(of: "{musicId}", with: String(musicId))
        case .deleteMusicLike(let musicId):
            return Constants.API.deleteMusicLike.replacingOccurrences(of: "{musicId}", with: String(musicId))
        case .getCircleListByType:
            return Constants.API.getCircleListByType
        case .saveLike:
            return Constants.API.saveLike
        case .deleteLike:
            return Constants.API.deleteLike
        case .insertComment:
            return Constants.API.insertComment
        case .getCommentCount:
            return Constants.API.getCommentCount
        case .getTopCommentList:
            return Constants.API.getTopCommentList
        case .insertCircle:
            return Constants.API.insertCircle
        case .getMusicLike:
            return Constants.API.getMusicLike
        case .getMusicRecord:
            return Constants.API.getMusicRecord
        case .insertMusicRecord:
            return Constants.API.insertMusicRecord
        case .updateMusicRecordPlayDuration:
            return Constants.API.updateMusicRecordPlayDuration
        case .getUserVipInfo:
            return Constants.API.getUserVipInfo
        case .getVipPackageList:
            return Constants.API.getVipPackageList
        case .createVipOrder:
            return Constants.API.createVipOrder
        case .payVipOrder:
            return Constants.API.payVipOrder
        case .getPendingVipOrder:
            return Constants.API.getPendingVipOrder
        case .cancelVipOrder:
            return Constants.API.cancelVipOrder
        case .getPendingMusicOrder:
            return Constants.API.getPendingMusicOrder
        case .createMusicOrder:
            return Constants.API.createMusicOrder
        case .payMusicOrder:
            return Constants.API.payMusicOrder
        case .getFavoriteAuthor:
            return Constants.API.getFavoriteAuthor
        case .getMusicAuthorCategory:
            return Constants.API.getMusicAuthorCategory
        case .insertFavoriteAuthor(let authorId):
            return Constants.API.insertFavoriteAuthor
                .replacingOccurrences(of: "{authorId}", with: String(authorId))
        case .deleteFavoriteAuthor(let authorId):
            return Constants.API.deleteFavoriteAuthor
                .replacingOccurrences(of: "{authorId}", with: String(authorId))
        case .getFavoriteDirectory:
            return Constants.API.getFavoriteDirectory
        case .insertFavoriteDirectory:
            return Constants.API.insertFavoriteDirectory
        case .getMusicListByFavoriteId:
            return Constants.API.getMusicListByFavoriteId
        case .isMusicFavorite(let musicId):
            return Constants.API.isMusicFavorite
                .replacingOccurrences(of: "{musicId}", with: String(musicId))
        case .insertMusicFavorite(let musicId):
            return Constants.API.insertMusicFavorite
                .replacingOccurrences(of: "{musicId}", with: String(musicId))
        case .deleteFavoriteDirectory(let favoriteId):
            return Constants.API.deleteFavoriteDirectory
                .replacingOccurrences(of: "{favoriteId}", with: String(favoriteId))
        }
    }
    
    var method: String {
        switch self {
        case .login, .register, .sendEmailVertifyCode, .loginByEmail, .logout, .createDir, .uploadDoc, .updateAvater, .vertifyUser, .resetPassword, .addTenantUser,.addCompanyUser,.insertPrompt,.addModel,.insertMusicLike,.saveLike,.insertComment,.insertCircle,.insertFavoriteDirectory,.insertFavoriteAuthor,.insertMusicFavorite,.insertMusicRecord,.createVipOrder,.payVipOrder,.cancelVipOrder,.createMusicOrder,.payMusicOrder,.updateMusicRecordPlayDuration:
            return "POST"
        case .getUserData, .getCompanyList, .getTenantList, .getModelList, .getDirectoryList, .getDocListByDirId, .getPublicDocList, .getChatSessionList, .getChatHistoryDetail, .getPrompt, .getTenantUserList, .getCompanyUsers, .searchCompanyUsers,.searchTenantUsers,.getDepartments,.getPositions,.getPromptList,.getKeywordMusic,.getMusicDetail,.getRecommendMusic,.getUserVipInfo,.getVipPackageList,.getPendingVipOrder,.getPendingMusicOrder,.getMusicCategory,.getMusicListByCategoryId,.getMusicAuthorListByCategoryId,.searchMusic,.getMusicListByAuthorId,.getCircleListByType,.getMusicLike,.getMusicRecord,.getFavoriteAuthor,.getMusicAuthorCategory,.getFavoriteDirectory,.getCommentCount,.getTopCommentList,.getMusicListByFavoriteId,.isMusicFavorite:
            return "GET"
        case .deleteDoc,.deletePrompt,.deleteModel,.deleteMusicLike,.deleteLike,.deleteFavoriteAuthor,.deleteFavoriteDirectory:
            return "DELETE"
        case .updateUser, .updatePassword, .updatePrompt, .addAdmin, .cancelAdmin,.updateModel,.updateDocPermission:
            return "PUT"
        }
    }
    
    /// 构建带参数的 URL
    func url(baseURL: String) -> URL? {
        var components = URLComponents(string: baseURL + path)
        
        // 为 getModelList 添加 query 参数（companyId 是必传参数）
        if case .getModelList(let companyId) = self {
            components?.queryItems = [URLQueryItem(name: "companyId", value: companyId)]
        }
        
        return components?.url
    }
}
