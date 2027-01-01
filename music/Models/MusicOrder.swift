//
//  MusicOrder.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation

/// 单曲订单（`POST /service/pay/createMusicOrder` / `payMusicOrder` 返回）
struct MusicOrder: Codable {
    /// 订单号
    var orderNo: String?
    /// 支付状态：0 待支付 / 1 已支付
    var payStatus: Int?
    var payType: String?
    var payTime: String?
    /// 成交价快照（元）
    var price: Double?
    var musicId: Int?
    var songName: String?
    var authorName: String?
    var cover: String?
    var createTime: String?
    /// 是否已拥有该单曲
    var isPurchased: Bool?

    init() {}

    private enum CodingKeys: String, CodingKey {
        case orderNo, payStatus, payType, payTime, price, musicId
        case songName, authorName, cover, createTime, isPurchased
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        orderNo = c.flexibleString(.orderNo)
        payStatus = c.flexibleInt(.payStatus)
        payType = c.flexibleString(.payType)
        payTime = c.flexibleString(.payTime)
        price = c.flexibleDouble(.price)
        musicId = c.flexibleInt(.musicId)
        songName = c.flexibleString(.songName)
        authorName = c.flexibleString(.authorName)
        cover = c.flexibleString(.cover)
        createTime = c.flexibleString(.createTime)
        if let flag = try? c.decodeIfPresent(Bool.self, forKey: .isPurchased) {
            isPurchased = flag
        } else {
            isPurchased = c.flexibleInt(.isPurchased).map { $0 == 1 }
        }
    }

    /// 价格展示（元）
    var priceText: String {
        guard let price = price else { return "0元" }
        return price == price.rounded() ? "\(Int(price))元" : String(format: "%.2f元", price)
    }
}

/// 待支付单曲订单（`GET /service/pay/getPendingMusicOrder` 返回）
struct PendingMusicOrder: Codable {
    /// 是否有待支付订单
    var hasPendingOrder: Bool?
    var orderNo: String?
    var payStatus: Int?
    var payType: String?
    var payTime: String?
    var price: Double?
    var musicId: Int?
    var songName: String?
    var authorName: String?
    var cover: String?
    var createTime: String?
    var isPurchased: Bool?

    init() {}

    private enum CodingKeys: String, CodingKey {
        case hasPendingOrder, orderNo, payStatus, payType, payTime, price, musicId
        case songName, authorName, cover, createTime, isPurchased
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
        musicId = c.flexibleInt(.musicId)
        songName = c.flexibleString(.songName)
        authorName = c.flexibleString(.authorName)
        cover = c.flexibleString(.cover)
        createTime = c.flexibleString(.createTime)
        if let flag = try? c.decodeIfPresent(Bool.self, forKey: .isPurchased) {
            isPurchased = flag
        } else {
            isPurchased = c.flexibleInt(.isPurchased).map { $0 == 1 }
        }
    }

    /// 是否真的有待支付订单（hasPendingOrder=true 且订单号非空）
    var isValidPending: Bool {
        (hasPendingOrder ?? false) && !(orderNo ?? "").isEmpty
    }

    /// 价格展示（元）
    var priceText: String {
        guard let price = price else { return "0元" }
        return price == price.rounded() ? "\(Int(price))元" : String(format: "%.2f元", price)
    }
}
