//
//  Music.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation

/// 歌曲模型
/// 字段与 uniapp 版本的 `MusicType`、flutter 版本的 `MusicModel` 一一对应；
/// 后端返回的 snake_case 字段已由 `ResultUtil` 自动转成驼峰，这里直接用驼峰即可。
struct Music: Codable, Identifiable, Equatable {
    var id: Int                    // 主键
    var albumId: Int?              // 专辑 id
    var songName: String           // 歌曲名称
    var authorName: String         // 歌手名称
    var authorId: Int?             // 歌手 id
    var albumName: String?         // 专辑名称
    var version: String?           // 版本
    var language: String?          // 语言
    var publishDate: String?       // 发布时间
    var audioId: Int?              // 音频 id
    var albumAudioId: Int?         // 音频专辑 id
    var audioGroupId: Int?         // 歌曲组 id
    var isHot: Int?                // 是否热门
    var cover: String              // 歌曲图片
    var playUrl: String?           // 网络播放地址
    var localPlayUrl: String?      // 本地播放地址
    var sourceName: String?        // 歌曲来源
    var sourceUrl: String?         // 来源地址
    var createTime: String?        // 创建时间
    var updateTime: String?        // 更新时间
    var label: String?             // 标签
    var lyrics: String?            // 歌词
    var isLike: Int?               // 是否喜欢
    var isFavorite: Int?           // 是否收藏
    var times: Int?                // 听过的次数（播放记录接口才返回）
    var localPreviewUrl: String?   // 试听地址（getMusicDetail 返回，会员歌曲非会员时用）
    var needVip: Int?              // 是否需要 VIP：1=需要
    var duration: Int?             // 歌曲总时长（秒，getMusicDetail 返回）
    var isPreview: Bool?           // 是否试听（true=当前用户听到的是试听片段）
    var price: Double?             // 单曲价格（元，0 = 不单卖；getMusicDetail 返回）
    var isVip: Bool?               // 当前用户是否有效会员（getMusicDetail 返回）
    var isPurchased: Bool?         // 是否已购买该单曲（getMusicDetail 返回，永久有效）
    var categoryId: Int?           // 分类 id（只有「按分类取音乐列表」接口会返回，搜索/歌手列表没有）

    /// 歌手展示名（为空时兜底为「未知歌手」）
    var displayAuthorName: String {
        authorName.isEmpty ? "未知歌手" : authorName
    }

    /// 单曲价格展示（元，接口返回 price 才有值）
    var priceText: String {
        guard let price = price else { return "" }
        return price == price.rounded() ? "\(Int(price))元" : String(format: "%.2f元", price)
    }

    /// 是否能播完整版：有效会员 或 已购买该单曲
    var canPlayFull: Bool {
        (isVip ?? false) || (isPurchased ?? false)
    }

    /// 专辑展示名（为空时兜底为「未知专辑」）
    var displayAlbumName: String {
        guard let albumName = albumName, !albumName.isEmpty else { return "未知专辑" }
        return albumName
    }

    // MARK: - 解码

    private enum CodingKeys: String, CodingKey {
        case id, albumId, songName, authorName, authorId, albumName, version, language
        case publishDate, audioId, albumAudioId, audioGroupId, isHot, cover, playUrl
        case localPlayUrl, sourceName, sourceUrl, createTime, updateTime, label, lyrics
        case isLike, isFavorite, times
        case localPreviewUrl, needVip, duration, isPreview, categoryId
        case price, isVip, isPurchased
    }

    /// 自定义解码：后端部分数值字段（bigint 主键等）可能返回字符串，这里统一做兼容处理
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flexibleInt(.id) ?? 0
        albumId = c.flexibleInt(.albumId)
        authorId = c.flexibleInt(.authorId)
        audioId = c.flexibleInt(.audioId)
        albumAudioId = c.flexibleInt(.albumAudioId)
        audioGroupId = c.flexibleInt(.audioGroupId)
        isHot = c.flexibleInt(.isHot)
        isLike = c.flexibleInt(.isLike)
        isFavorite = c.flexibleInt(.isFavorite)
        times = c.flexibleInt(.times)
        needVip = c.flexibleInt(.needVip)
        categoryId = c.flexibleInt(.categoryId)
        price = c.flexibleDouble(.price)
        // isVip / isPurchased 后端可能返回 bool 或 1/0
        if let flag = try? c.decodeIfPresent(Bool.self, forKey: .isVip) {
            isVip = flag
        } else {
            isVip = c.flexibleInt(.isVip).map { $0 == 1 }
        }
        if let flag = try? c.decodeIfPresent(Bool.self, forKey: .isPurchased) {
            isPurchased = flag
        } else {
            isPurchased = c.flexibleInt(.isPurchased).map { $0 == 1 }
        }
        duration = c.flexibleInt(.duration)
        localPreviewUrl = c.flexibleString(.localPreviewUrl)
        // isPreview 后端可能返回 true/false/null，也可能返回 1/0
        if let flag = try? c.decodeIfPresent(Bool.self, forKey: .isPreview) {
            isPreview = flag
        } else if let flag = c.flexibleInt(.isPreview) {
            isPreview = flag == 1
        } else {
            isPreview = nil
        }
        songName = c.flexibleString(.songName) ?? ""
        authorName = c.flexibleString(.authorName) ?? ""
        cover = c.flexibleString(.cover) ?? ""
        albumName = c.flexibleString(.albumName)
        version = c.flexibleString(.version)
        language = c.flexibleString(.language)
        publishDate = c.flexibleString(.publishDate)
        playUrl = c.flexibleString(.playUrl)
        localPlayUrl = c.flexibleString(.localPlayUrl)
        sourceName = c.flexibleString(.sourceName)
        sourceUrl = c.flexibleString(.sourceUrl)
        createTime = c.flexibleString(.createTime)
        updateTime = c.flexibleString(.updateTime)
        label = c.flexibleString(.label)
        lyrics = c.flexibleString(.lyrics)
    }

    /// 手动构造（预览、本地缓存兜底等场景使用）
    init(id: Int, songName: String, authorName: String, cover: String,
         albumId: Int? = nil, albumName: String? = nil, playUrl: String? = nil,
         lyrics: String? = nil, isLike: Int? = nil) {
        self.id = id
        self.songName = songName
        self.authorName = authorName
        self.cover = cover
        self.albumId = albumId
        self.albumName = albumName
        self.playUrl = playUrl
        self.lyrics = lyrics
        self.isLike = isLike
    }
}
