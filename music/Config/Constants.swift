import Foundation
#if canImport(UIKit)
import UIKit
#endif
// 在 Constants 结构体中添加新的 API 路径
struct Constants {
    // API基础域名
    static let baseURL = "http://127.0.0.1:4000"
    
    // WebSocket 地址
        
    // 其他常量配置
    struct Timeout {
        static let request: TimeInterval = 30
        static let resource: TimeInterval = 60
    }
    
    struct Cache {
        static let maxAge: TimeInterval = 3600 * 24 * 30 // 1个月
    }
    
    /// 本地缓存 key（与 uniapp 版本的 uni.setStorage key 保持一致，方便两端对齐）
    struct StorageKey {
        static let music = "MUSIC_STORAGE_KEY"            // 当前播放的音乐
        static let musicList = "MUSIC_LIST_STORAGE_KEY"   // 播放列表
        static let loopMode = "LOOP_STORAGE_KEY"          // 循环播放模式
        static let circleUpdateTime = "CIRCLE_UPDATE_TIME" // 音乐圈上次查看时间
        static let musicSearchHistory = "MUSIC_SEARCH_HISTORY_KEY" // 搜索历史（逗号分隔）
    }

    /// 音乐模块通用配置（对齐 uniapp `common/constant.ts`）
    struct MusicConfig {
        /// 通用分页数量（uniapp PAGE_SIZE）
        static let pageSize = 20
        /// 播放列表一次拉取的最大条数（uniapp MAX_FAVORITE_NUMBER）
        static let maxPlaylistCount = 500
        /// 首页每个模块展示的歌曲数
        static let homeModuleSongCount = 3
        /// 首页初始加载的模块数（滚动到底再加 1）
        static let homeModuleInitialCount = 3
        /// 「推荐歌手」模块展示的歌手数
        static let homeSingerCount = 4
        /// 推荐页播放列表所属模块名（对齐 uniapp 推荐页的 "推荐歌曲"）
        /// AI 对话返回的歌曲列表，进入播放器时的播放分类名称（对齐 uniapp CHAT_MUSIC_CLASSIFY_NAME）
        static let chatClassifyName = "智能推荐"
        static let recommendClassifyName = "推荐歌曲"
        /// 「我的」页：我喜欢的歌曲展示条数（对齐 flutter 5 条）
        static let userLikedCount = 5
        /// 「我的」页：我关注的歌手展示条数
        static let userAuthorCount = 5
        /// 「我的」页：播放记录展示条数（对齐 flutter 10 条）
        static let userRecordCount = 10
        /// 搜索结果的播放列表名（对齐 uniapp 搜索页的 "搜索"）
        static let searchClassifyName = "搜索"
        /// 搜索历史最多保留条数（对齐 flutter 20 条）
        static let searchHistoryMax = 20
    }

    /// 音乐圈 / 社交模块通用配置（对齐 uniapp `common/enum.ts` 的 CircleEnum / CommentEnum）
    struct ChatConfig {
        /// AI 助手使用的公司 id（与 uniapp 音乐 App 的 COMPANY_ID 保持一致，用于拉模型列表）
        static let companyId = "99e1428abccb11f1a63efea5404fce1b"
        /// 对话语言
        static let language = "中文"
        /// 是否展示思考过程
        static let showThink = true
        /// 会话记录每页数量（会话列表）
        static let sessionPageSize = 10
        /// 会话详情每页数量（点会话时一次拉 100 条，覆盖整段会话）
        static let detailPageSize = 100
        /// 语音 / 文字输入框高度
        static let inputHeight = Dimens.inputHeight
    }

    /// 播放记录上报用的客户端信息（对齐 uniapp 的 platform / version / device）
    struct ClientInfo {
        /// 平台
        static let platform = "ios"
        /// 版本号（取 App 的 CFBundleShortVersionString）
        static var version: String {
            Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        }
        /// 设备型号（iPhone / iPad）
        static var device: String {
            #if canImport(UIKit)
            return UIDevice.current.model
            #else
            return "iPhone"
            #endif
        }
    }

    struct CircleConfig {
        /// 音乐圈动态类型（查询动态列表用）
        static let musicType = "MUSIC"
        /// 音乐圈动态的点赞 / 评论关联类型
        static let musicCircleRelation = "MUSIC_CIRCLE"
        /// 每页条数（对齐 uniapp 音乐圈 pageSize）
        static let pageSize = 10
        /// 动态可见范围：公开
        static let permissionPublic = 1
        /// 动态可见范围：私密
        static let permissionPrivate = 0

        /// 可见范围文案（对齐 uniapp `PermissionMap`）
        static func permissionName(_ permission: Int) -> String {
            permission == permissionPrivate ? "私密" : "公开"
        }
    }
    
    // API路径
    struct API {
        static let login = "/service/user/login"
        static let register = "/service/user/register"
        static let getUserData = "/service/user/getUserData"
        static let logout = "/service/user/logout"
        static let sendEmailVertifyCode = "/service/user/sendEmailVertifyCode"
        static let loginByEmail = "/service/user/loginByEmail"
        static let getTenantList = "/service/tenant/getTenantList"
        static let getDirectoryList = "/service/chat/getDirectoryList"
        static let getDocListByDirId = "/service/chat/getDocListByDirId"
        static let getPublicDocList = "/service/chat/getPublicDocList"
        static let createDir = "/service/chat/createDir"
        /// 智能体会话列表（每个 chatId 一条，分页）
        static let getChatSessionList = "/service/agent/getChatSessionList"
        /// 某个会话的多轮对话详情（分页）
        static let getChatHistoryDetail = "/service/agent/getChatHistoryDetail"
        static let uploadDoc = "/service/chat/uploadDoc"
        static let deleteDoc = "/service/chat/deleteDoc/{docId}"
        static let updateDocPermission = "/service/chat/updateDocPermission"
        static let updateUser = "/service/user/updateUser"
        static let updateAvater = "/service/user/updateAvater"
        static let vertifyUser = "/service/user/vertifyUser"
        static let resetPassword = "/service/user/resetPassword"
        static let updatePassword = "/service/user/updatePassword"
        static let getPrompt = "/service/prompt/getPrompt"
        static let updatePrompt = "/service/prompt/updatePrompt"
        static let getCompanyList = "/service/company/getCompanyList"
        static let getTenantUserList = "/service/tenant/getTenantUserList"
        static let addTenantUser = "/service/tenant/addTenantUser/{tenantId}/{userId}"

        static let addAdmin = "/service/tenant/addAdmin/{tenantId}/{userId}"
        static let cancelAdmin = "/service/tenant/cancelAdmin/{tenantId}/{userId}"
        static let searchCompanyUsers = "/service/company/searchUsers"

        static let getCompanyUsers = "/service/company/getCompanyUsers"
        static let addCompanyUser = "/service/company/addUser"

        static let getDepartments = "/service/company/getDepartments"
        static let getPositions = "/service/company/getPositions"
        static let searchTenantUsers = "/service/tenant/searchTenantUsers"

        static let getPromptList = "/service/prompt/getPromptList"
        static let deletePrompt = "/service/prompt/deletePrompt/{promptId}"
        static let insertPrompt = "/service/prompt/insertPrompt"
        
        static let getModelList = "/service/chat/getModelList"
        /// 智能体对话（HTTP 流式，替代原来的 WS /service/chat/ws/chat）
        static let agentChat = "/service/agent/chat"
        static let addModel = "/service/chat/addModel"
        static let deleteModel = "/service/chat/deleteModel/{modelId}"
        static let updateModel = "/service/chat/updateModel"

        // MARK: - 音乐模块（music-service）
        static let getMusicDetail = "/service/music/getMusicDetail"
        static let getRecommendMusic = "/service/music/getRecommendMusic"
        static let getKeywordMusic = "/service/music/getKeywordMusic"
        static let getMusicCategory = "/service/music/getMusicCategory"
        static let getMusicListByCategoryId = "/service/music/getMusicListByCategoryId"
        static let getMusicAuthorListByCategoryId = "/service/music/getMusicAuthorListByCategoryId"
        static let getMusicAuthorCategory = "/service/music/getMusicAuthorCategory"
        static let insertFavoriteAuthor = "/service/music/insertFavoriteAuthor/{authorId}"
        static let searchMusic = "/service/music/searchMusic"
        static let getMusicListByAuthorId = "/service/music/getMusicListByAuthorId"
        static let insertMusicLike = "/service/music/insertMusicLike/{musicId}"
        static let deleteMusicLike = "/service/music/deleteMusicLike/{musicId}"

        // MARK: - 我的（MusicUserPage）相关
        static let getMusicLike = "/service/music/getMusicLike"
        static let getMusicRecord = "/service/music/getMusicRecord"
        static let insertMusicRecord = "/service/music/insertMusicRecord"
        static let updateMusicRecordPlayDuration = "/service/music/updateMusicRecordPlayDuration"
        static let getUserVipInfo = "/service/pay/getUserVipInfo"
        static let getVipPackageList = "/service/pay/getVipPackageList"
        static let createVipOrder = "/service/pay/createVipOrder"
        static let payVipOrder = "/service/pay/payVipOrder"
        /// 查询当前用户的待支付会员订单
        static let getPendingVipOrder = "/service/pay/getPendingVipOrder"
        /// 取消待支付的会员订单
        static let cancelVipOrder = "/service/pay/cancelVipOrder"
        /// 查询某首歌的待支付单曲订单
        static let getPendingMusicOrder = "/service/pay/getPendingMusicOrder"
        /// 创建单曲订单（待支付）
        static let createMusicOrder = "/service/pay/createMusicOrder"
        /// 支付单曲订单（mock 支付）
        static let payMusicOrder = "/service/pay/payMusicOrder"
        static let getFavoriteAuthor = "/service/music/getFavoriteAuthor"
        static let deleteFavoriteAuthor = "/service/music/deleteFavoriteAuthor/{authorId}"
        static let getFavoriteDirectory = "/service/music/getFavoriteDirectory"
        static let getMusicListByFavoriteId = "/service/music/getMusicListByFavoriteId"
        static let isMusicFavorite = "/service/music/isMusicFavorite/{musicId}"
        static let insertMusicFavorite = "/service/music/insertMusicFavorite/{musicId}"
        static let insertFavoriteDirectory = "/service/music/insertFavoriteDirectory"
        static let deleteFavoriteDirectory = "/service/music/deleteFavoriteDirectory/{favoriteId}"

        // MARK: - 音乐圈 / 社交模块
        static let getCircleListByType = "/service/circle/getCircleListByType"
        static let saveLike = "/service/social/saveLike"
        static let deleteLike = "/service/social/deleteLike"
        static let insertComment = "/service/social/insertComment"
        static let getCommentCount = "/service/social/getCommentCount"
        static let getTopCommentList = "/service/social/getTopCommentList"
        static let insertCircle = "/service/circle/insertCircle"
    }
}
