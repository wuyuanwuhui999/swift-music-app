//
//  MusicUserVipInfo.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation

/// 用户会员情况（`GET /service/music/getUserVipInfo`）
///
/// 后端返回的是「最近一次」会员记录：没有记录时 `data` 为 null，或 `expireTime` 为 null。
/// 是否有效会员：`isVip=true`（`isForever=1` 或 `expireTime > 当前时间`）。
struct MusicUserVipInfo: Codable {
    var isVip: Bool?          // 是否有效会员
    var isExpired: Bool?      // 是否已过期
    var isForever: Int?       // 是否永久会员：1=是
    var vipLevel: Int?        // 会员等级
    var startTime: String?    // 本段会员起始时间
    var expireTime: String?   // 会员到期时间（永久会员为 9999-12-31 23:59:59）
    var packageId: Int?       // 最近一次购买的套餐 id
    var packageName: String?  // 最近一次购买的套餐名称
    var lastOrderNo: String?  // 最近一次订单号

    /// 到期时间（后端格式 `yyyy-MM-dd HH:mm:ss`，也兼容 `yyyy-MM-dd`）
    var expireDate: Date? {
        guard let text = expireTime, !text.isEmpty else { return nil }
        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    /// 是否永久会员
    var isForeverVip: Bool { (isForever ?? 0) == 1 }

    /// 是否已过期（有到期时间且早于当前时间）
    var isExpiredNow: Bool {
        guard let expire = expireDate else { return false }
        return expire < Date()
    }

    /// 剩余天数（向上取整，至少 1 天）
    var remainingDays: Int {
        guard let expire = expireDate else { return 0 }
        let seconds = expire.timeIntervalSince(Date())
        guard seconds > 0 else { return 0 }
        return max(1, Int(ceil(seconds / 86400)))
    }

    /// 已过期天数（向上取整，至少 1 天）
    var expiredDays: Int {
        guard let expire = expireDate else { return 0 }
        let seconds = Date().timeIntervalSince(expire)
        guard seconds > 0 else { return 0 }
        return max(1, Int(ceil(seconds / 86400)))
    }
}
