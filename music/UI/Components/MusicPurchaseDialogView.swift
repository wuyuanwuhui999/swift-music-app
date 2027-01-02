//
//  MusicPurchaseDialogView.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import SwiftUI

/// 单曲购买弹窗（播放页点 icon_vip 打开）
///
/// 流程（文档 docs/api/pay.md）：
/// - 打开先调 `getPendingMusicOrder`：有待支付订单 → 展示订单信息 + 「支付」按钮
/// - 没有待支付订单 → 展示「购买该歌曲 + 价格 + 歌曲名」+ 「确定」按钮
/// - 点「确定」调 `createMusicOrder` 下单，成功后按钮变成「立即付款」
/// - 点「立即付款」/「支付」调 `payMusicOrder`（mock 支付），成功后回调外层刷新并重播完整歌曲
struct MusicPurchaseDialogView: View {
    /// 要购买的歌曲（用它的 id / 歌曲名 / 价格）
    let music: Music
    /// 支付成功回调（外层刷新 getMusicDetail 并播放完整版）
    var onPurchased: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    /// 待支付订单（查到时展示订单信息 + 支付按钮）
    @State private var pendingOrder: PendingMusicOrder?
    /// 本次下单成功的订单（按钮变「立即付款」）
    @State private var createdOrder: MusicOrder?
    /// 正在查询待支付订单
    @State private var isLoading = true
    /// 正在下单 / 支付
    @State private var isWorking = false
    /// 轻提示
    @State private var alertMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            bottomBar
        }
        .background(Colors.pageBackgroundColor)
        .onAppear(perform: loadPending)
        .alert("提示", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
    }

    // MARK: - 子视图

    /// 标题栏：有待支付订单显示「您有待支付的订单」，否则「单曲购买」+ 关闭
    private var header: some View {
        ZStack {
            Text(headerTitle)
                .font(.system(size: Dimens.middleFont))
                .foregroundColor(Colors.blackColor)

            HStack {
                Spacer()
                Button(action: { dismiss() }) {
                    Image("icon_close")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: Dimens.smallIcon, height: Dimens.smallIcon)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Dimens.middleMargin)
        .frame(maxWidth: .infinity)
        .background(Colors.whiteColor)
    }

    @ViewBuilder
    private var content: some View {
        if isLoading {
            Text("查询中...")
                .font(.system(size: Dimens.normalFont))
                .foregroundColor(Colors.subColor)
        } else if let pending = pendingOrder, pending.isValidPending {
            // 有待支付订单：展示订单信息（标题已在标题栏）
            VStack(spacing: Dimens.middleMargin) {
                orderInfo(
                    songName: pending.songName ?? music.songName,
                    authorName: pending.authorName ?? music.authorName,
                    price: pending.priceText,
                    orderNo: pending.orderNo ?? "",
                    createTime: pending.createTime ?? ""
                )
            }
            .padding(Dimens.middleMargin)
        } else if let created = createdOrder {
            // 已下单：展示订单信息，按钮变「立即付款」
            VStack(spacing: Dimens.middleMargin) {
                Text("订单已创建，请尽快完成支付")
                    .font(.system(size: Dimens.middleFont))
                    .foregroundColor(Colors.blackColor)

                orderInfo(
                    songName: created.songName ?? music.songName,
                    authorName: created.authorName ?? music.authorName,
                    price: created.priceText,
                    orderNo: created.orderNo ?? "",
                    createTime: ""
                )
            }
            .padding(Dimens.middleMargin)
        } else {
            // 没有订单：购买该歌曲 + 价格 + 歌曲名
            VStack(spacing: Dimens.middleMargin) {
                Text("购买该歌曲")
                    .font(.system(size: Dimens.middleFont))
                    .foregroundColor(Colors.blackColor)

                Text(music.priceText)
                    .font(.system(size: Dimens.bigFont, weight: .bold))
                    .foregroundColor(Colors.primaryColor)

                Text(music.songName)
                    .font(.system(size: Dimens.middleFont))
                    .foregroundColor(Colors.subColor)
                    .multilineTextAlignment(.center)

                Text(music.displayAuthorName)
                    .font(.system(size: Dimens.middleFont))
                    .foregroundColor(Colors.subColor)
                    .multilineTextAlignment(.center)
            }
            .padding(Dimens.middleMargin)
        }
    }

    /// 订单信息（歌曲名 / 歌手 / 价格 / 订单号 / 下单时间）
    private func orderInfo(songName: String, authorName: String, price: String, orderNo: String, createTime: String) -> some View {
        VStack(spacing: Dimens.smallMargin) {
            Text(songName)
                .font(.system(size: Dimens.middleFont))
                .foregroundColor(Colors.blackColor)
                .lineLimit(2)
                .multilineTextAlignment(.center)

            Text(authorName)
                .font(.system(size: Dimens.middleFont))
                .foregroundColor(Colors.subColor)
                .lineLimit(1)

            Text(price)
                .font(.system(size: Dimens.bigFont, weight: .bold))
                .foregroundColor(Colors.primaryColor)

            if !orderNo.isEmpty {
                Text("订单号：\(orderNo)")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.subColor)
            }

            if !createTime.isEmpty {
                // 后端返回 2027-01-01T22:17:52，展示时把 T 换成空格
                Text("下单时间：\(createTime.replacingOccurrences(of: "T", with: " "))")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.subColor)
            }
        }
        .padding(Dimens.middleMargin)
        .frame(maxWidth: .infinity)
    }

    /// 底部按钮：确定 / 立即付款 / 支付
    private var bottomBar: some View {
        Button(action: primaryAction) {
            Text(buttonTitle)
                .font(.system(size: Dimens.normalFont))
                .foregroundColor(canTap ? Colors.whiteColor : Colors.subColor)
                .frame(maxWidth: .infinity)
                .frame(height: Dimens.smallBtnHeight)
                .background(canTap ? Colors.primaryColor : Colors.grayColor)
                .cornerRadius(Dimens.smallBtnHeight / 2)
        }
        .buttonStyle(.plain)
        .disabled(!canTap)
        .padding(Dimens.middleMargin)
        .background(Colors.whiteColor)
    }

    // MARK: - 状态

    /// 标题：有待支付订单 / 已下单时提示有待支付订单
    private var headerTitle: String {
        if pendingOrder?.isValidPending == true || createdOrder != nil {
            return "您有待支付的订单"
        }
        return "单曲购买"
    }

    private var buttonTitle: String {
        if createdOrder != nil { return "立即付款" }
        if pendingOrder?.isValidPending == true { return "支付" }
        return "确定"
    }

    private var canTap: Bool {
        !isLoading && !isWorking
    }

    // MARK: - 交互

    /// 点底部按钮：按下单 → 付款顺序走
    private func primaryAction() {
        if let created = createdOrder {
            pay(orderNo: created.orderNo)
        } else if let pending = pendingOrder, pending.isValidPending {
            pay(orderNo: pending.orderNo)
        } else {
            createOrder()
        }
    }

    /// 查询待支付订单
    private func loadPending() {
        isLoading = true
        HTTPClient.shared.getPendingMusicOrder(musicId: music.id) { result in
            DispatchQueue.main.async {
                isLoading = false
                switch result {
                case .success(let order):
                    pendingOrder = order.isValidPending ? order : nil
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    /// 下单（创建待支付订单）
    private func createOrder() {
        isWorking = true
        HTTPClient.shared.createMusicOrder(musicId: music.id) { result in
            DispatchQueue.main.async {
                isWorking = false
                switch result {
                case .success(let order):
                    createdOrder = order
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    /// 支付（mock），成功后刷新会员/已购状态并播放完整歌曲
    private func pay(orderNo: String?) {
        guard let orderNo = orderNo, !orderNo.isEmpty else { return }
        isWorking = true
        HTTPClient.shared.payMusicOrder(orderNo: orderNo) { result in
            DispatchQueue.main.async {
                isWorking = false
                switch result {
                case .success:
                    onPurchased?()
                    dismiss()
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }
}
