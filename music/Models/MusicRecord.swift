//
//  MusicRecord.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation

/// 播放记录（`POST /service/music/insertMusicRecord` 返回的 data）
///
/// 其中 `id` 是 `music_record` 表的主键，上报播放时长（`updateMusicRecordPlayDuration`）时作为 `recordId` 传回去。
struct MusicRecord: Codable {
    var id: Int?                 // 播放记录 id（recordId）
    var musicId: Int?            // 歌曲 id
    var categoryId: Int?         // 播放时所在分类 id（分类列表来的歌曲才有）
    var playDuration: Int?       // 本次播放时长（秒）
    var userId: String?          // 用户 id
    var platform: String?        // 平台
    var version: String?         // 版本
    var device: String?          // 设备
    var createTime: String?
    var updateTime: String?

    /// 默认构造（接口有时不返回 data，兜底用）
    init() {}

    private enum CodingKeys: String, CodingKey {
        case id, musicId, categoryId, playDuration, userId
        case platform, version, device, createTime, updateTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flexibleInt(.id)
        musicId = c.flexibleInt(.musicId)
        categoryId = c.flexibleInt(.categoryId)
        playDuration = c.flexibleInt(.playDuration)
        userId = c.flexibleString(.userId)
        platform = c.flexibleString(.platform)
        version = c.flexibleString(.version)
        device = c.flexibleString(.device)
        createTime = c.flexibleString(.createTime)
        updateTime = c.flexibleString(.updateTime)
    }
}

/// 播放时长上报返回（`POST /service/music/updateMusicRecordPlayDuration` 的 data）
struct MusicRecordDurationResult: Codable {
    var recordId: Int?
    var playDuration: Int?
    var addedDuration: Int?

    /// 默认构造（兜底用）
    init() {}

    private enum CodingKeys: String, CodingKey {
        case recordId, playDuration, addedDuration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        recordId = c.flexibleInt(.recordId)
        playDuration = c.flexibleInt(.playDuration)
        addedDuration = c.flexibleInt(.addedDuration)
    }
}
