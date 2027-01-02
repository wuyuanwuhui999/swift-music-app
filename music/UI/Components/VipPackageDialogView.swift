//
//  VipPackageDialogView.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import SwiftUI

/// 会员套餐选择弹窗（「我的」页购物车图标打开）
///
/// 结构对齐 `CommentDialogView`：顶部标题栏（标题 + 关闭）+ 内容区 + 底部按钮，
/// 由外层用 `.sheet` + `.presentationDetents` 弹出。
///
/// 交互：
/// 1. 进弹窗调 `getVipPackageList` 取套餐，三列网格展示（后续套餐变多会自动换行）
/// 2. 选中套餐 → 点底部「购买」→ 调 `createVipOrder?packageId=` 创建订单
/// 3. 弹出确认支付浮层（显示套餐名 + 价格），点「确认支付」→ 调 `payVipOrder?orderNo=`（mock 支付）
/// 4. 支付成功 → 回调 `onPurchased`（外层刷新会员信息）+ 关闭弹窗
struct VipPackageDialogView: View {
    /// 支付成功回调（外层刷新 getUserVipInfo）
    var onPurchased: (() -> Void)?

    @Environment(\.dismiss) private var dismiss

    /// 套餐列表
    @State private var packages: [VipPackage] = []
    /// 选中的套餐 id
    @State private var selectedId: Int?
    /// 是否正在加载套餐
    @State private var isLoading = false
    /// 是否正在下单
    @State private var isCreating = false
    /// 是否正在支付
    @State private var isPaying = false
    /// 待支付的订单（非 nil 时弹确认支付浮层）
    @State private var pendingOrder: VipOrder?
    /// 轻提示
    @State private var alertMessage: String?

    /// 网格列数（后续套餐变多自动换行）
    private let columnCount = 3

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                header
                Divider()

                content

                Divider()
                bottomBar
            }
            .background(Colors.pageBackgroundColor)

            // 确认支付浮层
            if let order = pendingOrder {
                ConfirmPayView(
                    order: order,
                    isPaying: isPaying,
                    onCancel: { if !isPaying { pendingOrder = nil } },
                    onConfirm: { pay(order) }
                )
            }
        }
        .onAppear(perform: loadPackages)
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

    /// 标题栏：开通会员 + 关闭
    private var header: some View {
        ZStack {
            Text("购买会员")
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

    /// 套餐网格（页面灰色背景）
    @ViewBuilder
    private var content: some View {
        Group {
            if isLoading && packages.isEmpty {
            VStack {
                Spacer()
                Text("加载中...")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.subColor)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if packages.isEmpty {
            VStack {
                Spacer()
                Text("暂无可购买的套餐")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.subColor)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView(.vertical, showsIndicators: false) {
                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: Dimens.smallMargin), count: columnCount),
                    spacing: Dimens.smallMargin
                ) {
                    ForEach(packages) { item in
                        packageCard(item)
                    }
                }
                .padding(Dimens.middleMargin)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Colors.pageBackgroundColor)
    }

    /// 单个套餐卡片：圆角描边（primary）+ 名称 / 价格 / 描述
    private func packageCard(_ item: VipPackage) -> some View {
        let isSelected = item.id == selectedId
        return Button(action: { selectedId = item.id }) {
            VStack(spacing: Dimens.smallMargin) {
                Text(item.name)
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.blackColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Text(item.priceText)
                    .font(.system(size: Dimens.middleFont, weight: .bold))
                    .foregroundColor(Colors.primaryColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(item.description ?? "")
                    .font(.system(size: Dimens.tagFont))
                    .foregroundColor(Colors.subColor)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: Dimens.vipPackageCardHeight)
            .padding(Dimens.smallMargin)
            .background(
                RoundedRectangle(cornerRadius: Dimens.borderRadius)
                    .fill(isSelected ? Colors.primaryColor.opacity(0.08) : Colors.whiteColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Dimens.borderRadius)
                    .stroke(Colors.primaryColor, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    /// 底部购买按钮
    private var bottomBar: some View {
        Button(action: createOrder) {
            Text(isCreating ? "下单中..." : "购买")
                .font(.system(size: Dimens.normalFont))
                .foregroundColor(Colors.whiteColor)
                .frame(maxWidth: .infinity)
                .frame(height: Dimens.btnHeight)
                .background(canBuy ? Colors.primaryColor : Colors.primaryColor.opacity(0.4))
                .cornerRadius(Dimens.btnHeight / 2)
        }
        .buttonStyle(.plain)
        .disabled(!canBuy)
        .padding(Dimens.middleMargin)
        .background(Colors.whiteColor)
    }

    /// 能否下单
    private var canBuy: Bool {
        selectedId != nil && !isCreating && !isPaying
    }

    // MARK: - 接口

    /// 拉套餐列表（默认选中第一个）
    private func loadPackages() {
        isLoading = true
        HTTPClient.shared.getVipPackageList { result in
            DispatchQueue.main.async {
                isLoading = false
                switch result {
                case .success(let list):
                    packages = list
                    if selectedId == nil {
                        selectedId = list.first(where: { $0.isRecommended })?.id ?? list.first?.id
                    }
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    /// 下单 → 弹出确认支付浮层
    private func createOrder() {
        guard let packageId = selectedId, !isCreating else { return }
        isCreating = true
        HTTPClient.shared.createVipOrder(packageId: packageId) { result in
            DispatchQueue.main.async {
                isCreating = false
                switch result {
                case .success(let order):
                    pendingOrder = order
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    /// 确认支付（mock 支付）
    private func pay(_ order: VipOrder) {
        guard let orderNo = order.orderNo, !orderNo.isEmpty, !isPaying else { return }
        isPaying = true
        HTTPClient.shared.payVipOrder(orderNo: orderNo) { result in
            DispatchQueue.main.async {
                isPaying = false
                switch result {
                case .success:
                    pendingOrder = nil
                    // 通知外层重新拉 getUserVipInfo，刷新 VIP 标签与剩余天数
                    onPurchased?()
                    dismiss()
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }
}

/// 确认支付浮层（盖在套餐弹窗之上）
private struct ConfirmPayView: View {
    /// 待支付订单
    let order: VipOrder
    /// 是否正在支付
    let isPaying: Bool
    /// 取消
    let onCancel: () -> Void
    /// 确认支付
    let onConfirm: () -> Void

    var body: some View {
        ZStack {
            Colors.blackColor.opacity(0.4)
                .ignoresSafeArea()
                .onTapGesture(perform: onCancel)

            VStack(spacing: Dimens.middleMargin) {
                Text("确认支付")
                    .font(.system(size: Dimens.middleFont))
                    .foregroundColor(Colors.blackColor)

                VStack(spacing: Dimens.smallMargin) {
                    Text(order.packageName ?? "")
                        .font(.system(size: Dimens.normalFont))
                        .foregroundColor(Colors.blackColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)

                    Text(order.priceText)
                        .font(.system(size: Dimens.bigFont, weight: .bold))
                        .foregroundColor(Colors.primaryColor)
                }

                Button(action: onConfirm) {
                    Text(isPaying ? "支付中..." : "确认支付")
                        .font(.system(size: Dimens.normalFont))
                        .foregroundColor(Colors.whiteColor)
                        .frame(maxWidth: .infinity)
                        .frame(height: Dimens.btnHeight)
                        .background(Colors.primaryColor)
                        .cornerRadius(Dimens.btnHeight / 2)
                }
                .buttonStyle(.plain)
                .disabled(isPaying)

                Button("取消", action: onCancel)
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.subColor)
                    .disabled(isPaying)
            }
            .padding(Dimens.largeMargin)
            .background(Colors.whiteColor)
            .cornerRadius(Dimens.borderRadius)
            .padding(.horizontal, Dimens.largeMargin * 2)
        }
    }
}

#Preview {
    VipPackageDialogView()
}
