//
//  VipPackage.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation

/// 会员套餐（`GET /service/pay/getVipPackageList`）
struct VipPackage: Codable, Identifiable, Hashable {
    var id: Int                 // 套餐 id
    var name: String            // 套餐名称（月度套餐 / 季度套餐 / 年度套餐…）
    var packageType: String?    // duration=时长套餐，forever=永久
    var price: Double?          // 现价（元）
    var originalPrice: Double?  // 原价（划线价）
    var durationDays: Int?      // 有效天数（永久套餐为 0）
    var description: String?    // 套餐说明（一句话卖点）
    var benefit: [String]?      // 权益说明
    var isRecommend: Int?       // 是否推荐：1=推荐
    var sort: Int?              // 排序，越小越靠前
    var status: Int?            // 1=上架

    private enum CodingKeys: String, CodingKey {
        case id, name, packageType, price, originalPrice, durationDays
        case description, benefit, isRecommend, sort, status
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flexibleInt(.id) ?? 0
        name = c.flexibleString(.name) ?? ""
        packageType = c.flexibleString(.packageType)
        price = c.flexibleDouble(.price)
        originalPrice = c.flexibleDouble(.originalPrice)
        durationDays = c.flexibleInt(.durationDays)
        description = c.flexibleString(.description)
        benefit = try? c.decodeIfPresent([String].self, forKey: .benefit)
        isRecommend = c.flexibleInt(.isRecommend)
        sort = c.flexibleInt(.sort)
        status = c.flexibleInt(.status)
    }

    /// 价格展示文案：整数不带小数（15 元），有小数保留两位（15.50 元）
    var priceText: String {
        guard let price = price else { return "--" }
        if price == Double(Int(price)) {
            return "\(Int(price))元"
        }
        return String(format: "%.2f元", price)
    }

    /// 是否推荐套餐（高亮）
    var isRecommended: Bool { (isRecommend ?? 0) == 1 }
}

/// 会员订单（`POST /service/pay/createVipOrder` / `payVipOrder` 返回）
struct VipOrder: Codable {
    var orderNo: String?        // 订单号
    var payStatus: Int?         // 0=待支付 1=已支付
    var payType: String?        // mock
    var payTime: String?        // 支付时间
    var price: Double?          // 订单价格
    var packageId: Int?         // 套餐 id
    var packageName: String?    // 套餐名称
    var durationDays: Int?      // 天数
    var vipStartTime: String?   // 本单生效起点
    var vipExpireTime: String?  // 本单生效后的到期时间
    var isVip: Bool?
    var isExpired: Bool?
    var isForever: Int?
    var vipLevel: Int?
    var startTime: String?
    var expireTime: String?
    var lastOrderNo: String?

    private enum CodingKeys: String, CodingKey {
        case orderNo, payStatus, payType, payTime, price, packageId, packageName
        case durationDays, vipStartTime, vipExpireTime, isVip, isExpired, isForever
        case vipLevel, startTime, expireTime, lastOrderNo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        orderNo = c.flexibleString(.orderNo)
        payStatus = c.flexibleInt(.payStatus)
        payType = c.flexibleString(.payType)
        payTime = c.flexibleString(.payTime)
        price = c.flexibleDouble(.price)
        packageId = c.flexibleInt(.packageId)
        packageName = c.flexibleString(.packageName)
        durationDays = c.flexibleInt(.durationDays)
        vipStartTime = c.flexibleString(.vipStartTime)
        vipExpireTime = c.flexibleString(.vipExpireTime)
        isVip = try? c.decodeIfPresent(Bool.self, forKey: .isVip)
        isExpired = try? c.decodeIfPresent(Bool.self, forKey: .isExpired)
        isForever = c.flexibleInt(.isForever)
        vipLevel = c.flexibleInt(.vipLevel)
        startTime = c.flexibleString(.startTime)
        expireTime = c.flexibleString(.expireTime)
        lastOrderNo = c.flexibleString(.lastOrderNo)
    }

    /// 价格展示文案
    var priceText: String {
        guard let price = price else { return "--" }
        if price == Double(Int(price)) {
            return "\(Int(price))元"
        }
        return String(format: "%.2f元", price)
    }
}


/// 待支付的会员订单（`GET /service/pay/getPendingVipOrder` 返回）
struct PendingVipOrder: Codable, Identifiable {
    /// 是否有待支付的会员订单
    var hasPendingOrder: Bool?
    var orderNo: String?
    var payStatus: Int?
    var payType: String?
    var payTime: String?
    var price: Double?
    var packageId: Int?
    var packageName: String?
    var durationDays: Int?
    var vipStartTime: String?
    var vipExpireTime: String?
    var createTime: String?

    /// Identifiable（sheet(item:) 用），订单号为空时兜底成一个随机 id
    var id: String { orderNo ?? "pending-vip-order" }

    init() {}

    private enum CodingKeys: String, CodingKey {
        case hasPendingOrder, orderNo, payStatus, payType, payTime, price, packageId
        case packageName, durationDays, vipStartTime, vipExpireTime, createTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let flag = try? c.decodeIfPresent(Bool.self, forKey: .hasPendingOrder) {
            hasPendingOrder = flag
        } else {
            hasPendingOrder = c.flexibleInt(.hasPendingOrder).map { $0 == 1 }
        }
        orderNo = c.flexibleString(.orderNo)
        payStatus = c.flexibleInt(.payStatus)
        payType = c.flexibleString(.payType)
        payTime = c.flexibleString(.payTime)
        price = c.flexibleDouble(.price)
        packageId = c.flexibleInt(.packageId)
        packageName = c.flexibleString(.packageName)
        durationDays = c.flexibleInt(.durationDays)
        vipStartTime = c.flexibleString(.vipStartTime)
        vipExpireTime = c.flexibleString(.vipExpireTime)
        createTime = c.flexibleString(.createTime)
    }

    /// 是否真的有待支付订单（hasPendingOrder=true 且订单号非空）
    var isValidPending: Bool {
        (hasPendingOrder ?? false) && !(orderNo ?? "").isEmpty
    }

    /// 价格展示文案
    var priceText: String {
        guard let price = price else { return "--" }
        if price == Double(Int(price)) {
            return "\(Int(price))元"
        }
        return String(format: "%.2f元", price)
    }
}
