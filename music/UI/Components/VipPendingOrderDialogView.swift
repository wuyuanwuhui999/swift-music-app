//
//  VipPendingOrderDialogView.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import SwiftUI

/// 待支付会员订单弹窗（「我的」页点购物车图标时，若查到待支付订单就弹这个）
///
/// 流程（docs/api/pay.md）：
/// - 展示待支付订单信息（套餐名 / 价格 / 订单号 / 下单时间）
/// - 底部两个按钮上下排列：「支付」「取消支付」，点哪个都先弹确认提示，确认后再调接口
///   - 支付 → `payVipOrder?orderNo=`，成功后回调 `onPaid`（外层刷新会员信息）
///   - 取消支付 → `cancelVipOrder?orderNo=`，成功后回调 `onCancelled`（外层打开套餐列表）
struct VipPendingOrderDialogView: View {
    /// 待支付订单
    let pending: PendingVipOrder
    /// 支付成功回调
    var onPaid: (() -> Void)?
    /// 取消支付成功回调（外层去打开套餐列表）
    var onCancelled: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    /// 正在请求（支付 / 取消）
    @State private var isWorking = false
    /// 待确认的操作
    @State private var confirmAction: ConfirmAction?
    /// 轻提示
    @State private var alertMessage: String?

    /// 需要二次确认的操作
    private enum ConfirmAction: Identifiable {
        case pay
        case cancel

        var id: Int { self == .pay ? 0 : 1 }

        var title: String {
            self == .pay ? "确定支付该订单？" : "确定取消该订单？"
        }
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                header
                Divider()

                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider()
                bottomBar
            }
            .background(Colors.pageBackgroundColor)

            // 确认提示框
            if let action = confirmAction {
                confirmOverlay(action)
            }
        }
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

    /// 标题栏：您有待支付的订单 + 关闭
    private var header: some View {
        ZStack {
            Text("您有待支付的订单")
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

    /// 订单信息
    private var content: some View {
        VStack(spacing: Dimens.smallMargin) {
            Text(pending.packageName ?? "会员套餐")
                .font(.system(size: Dimens.middleFont))
                .foregroundColor(Colors.blackColor)
                .lineLimit(2)
                .multilineTextAlignment(.center)

            Text(pending.priceText)
                .font(.system(size: Dimens.bigFont, weight: .bold))
                .foregroundColor(Colors.primaryColor)

            if let orderNo = pending.orderNo, !orderNo.isEmpty {
                Text("订单号：\(orderNo)")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.subColor)
            }

            if let createTime = pending.createTime, !createTime.isEmpty {
                // 后端返回 2027-01-01T22:17:52，展示时把 T 换成空格
                Text("下单时间：\(createTime.replacingOccurrences(of: "T", with: " "))")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.subColor)
            }
        }
        .padding(Dimens.middleMargin)
    }

    /// 底部：支付 / 取消支付 两个按钮上下排列
    private var bottomBar: some View {
        VStack(spacing: Dimens.smallMargin) {
            Button(action: { confirmAction = .pay }) {
                Text(isWorking ? "处理中..." : "支付")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.whiteColor)
                    .frame(maxWidth: .infinity)
                    .frame(height: Dimens.smallBtnHeight)
                    .background(Colors.primaryColor)
                    .cornerRadius(Dimens.smallBtnHeight / 2)
            }
            .buttonStyle(.plain)
            .disabled(isWorking)

            Button(action: { confirmAction = .cancel }) {
                Text("取消支付")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.subColor)
                    .frame(maxWidth: .infinity)
                    .frame(height: Dimens.smallBtnHeight)
                    .background(Colors.pageBackgroundColor)
                    .cornerRadius(Dimens.smallBtnHeight / 2)
                    .overlay(
                        RoundedRectangle(cornerRadius: Dimens.smallBtnHeight / 2)
                            .stroke(Colors.grayColor, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(isWorking)
        }
        .padding(Dimens.middleMargin)
        .background(Colors.pageBackgroundColor)
    }

    /// 二次确认浮层
    private func confirmOverlay(_ action: ConfirmAction) -> some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture { confirmAction = nil }

            VStack(spacing: Dimens.middleMargin) {
                Text(action.title)
                    .font(.system(size: Dimens.middleFont))
                    .foregroundColor(Colors.blackColor)

                if action == .pay {
                    Text("\(pending.packageName ?? "会员套餐") \(pending.priceText)")
                        .font(.system(size: Dimens.normalFont))
                        .foregroundColor(Colors.subColor)
                }

                HStack(spacing: Dimens.middleMargin) {
                    Button(action: { confirmAction = nil }) {
                        Text("取消")
                            .font(.system(size: Dimens.normalFont))
                            .foregroundColor(Colors.subColor)
                            .frame(maxWidth: .infinity)
                            .frame(height: Dimens.smallBtnHeight)
                            .background(Colors.pageBackgroundColor)
                            .cornerRadius(Dimens.smallBtnHeight / 2)
                    }
                    .buttonStyle(.plain)

                    Button(action: {
                        confirmAction = nil
                        if action == .pay { pay() } else { cancelOrder() }
                    }) {
                        Text("确定")
                            .font(.system(size: Dimens.normalFont))
                            .foregroundColor(Colors.whiteColor)
                            .frame(maxWidth: .infinity)
                            .frame(height: Dimens.smallBtnHeight)
                            .background(Colors.primaryColor)
                            .cornerRadius(Dimens.smallBtnHeight / 2)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(Dimens.middleMargin)
            .background(Colors.whiteColor)
            .cornerRadius(Dimens.borderRadius)
            .padding(Dimens.bigIcon)
        }
    }

    // MARK: - 交互

    /// 支付待支付订单（mock 支付）
    private func pay() {
        guard let orderNo = pending.orderNo, !orderNo.isEmpty else { return }
        isWorking = true
        HTTPClient.shared.payVipOrder(orderNo: orderNo) { result in
            DispatchQueue.main.async {
                isWorking = false
                switch result {
                case .success:
                    onPaid?()
                    dismiss()
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    /// 取消待支付订单，成功后回调外层去打开套餐列表
    private func cancelOrder() {
        guard let orderNo = pending.orderNo, !orderNo.isEmpty else { return }
        isWorking = true
        HTTPClient.shared.cancelVipOrder(orderNo: orderNo) { result in
            DispatchQueue.main.async {
                isWorking = false
                switch result {
                case .success:
                    onCancelled?()
                    dismiss()
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }
}
