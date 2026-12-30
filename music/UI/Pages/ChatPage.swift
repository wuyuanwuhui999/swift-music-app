//
//  ChatPage.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import SwiftUI

/// AI 聊天页
///
/// 入口：首页搜索栏右侧的 AI 图标。
///
/// 对齐 uniapp `ChatPage.vue` / flutter `ChatPage.dart` 的简化版：
/// - 顶部：标题「AI 助手」+ 当前模型（点击可切换）
/// - 消息列表：用户消息靠右（主题色气泡），AI 回复靠左（白色气泡，流式追加）
/// - 底部输入框 + 发送；发送中禁用，收到 [completed] 结束
///
/// 接口：
/// - `GET /service/chat/getModelList?companyId=` 模型列表
/// - `POST /service/agent/chat` 流式对话（`AgentChatService`，文本流，结尾 `[completed]`）
/// - `GET /service/agent/getChatSessionList` 会话列表（分页，每个 chatId 一条）
/// - `GET /service/agent/getChatHistoryDetail` 会话详情（点左侧「会话记录」里的某条后拉取并铺到聊天框）
struct ChatPage: View {
    @Environment(\.dismiss) private var dismiss

    /// 聊天气泡
    struct ChatItem: Identifiable {
        let id = UUID()
        let isUser: Bool
        var text: String
        var isStreaming: Bool = false
    }

    /// 模型列表
    @State private var models: [ChatModel] = []
    /// 当前模型下标
    @State private var activeModelIndex = 0
    /// 是否展示模型选择
    @State private var showModelPicker = false
    /// 消息列表
    @State private var messages: [ChatItem] = []
    /// 输入内容
    @State private var inputText = ""
    /// 本次会话 id
    @State private var chatId = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    /// 是否正在等待 AI 回复
    @State private var isReceiving = false
    /// 会话记录抽屉是否打开
    @State private var showSessions = false
    /// 会话列表
    @State private var sessions: [ChatSession] = []
    /// 会话列表当前页码
    @State private var sessionPageNum = 1
    /// 会话总数（接口 total，是会话数不是消息数）
    @State private var sessionTotal = 0
    /// 会话列表请求中
    @State private var isSessionLoading = false
    /// 会话详情请求中
    @State private var isDetailLoading = false
    /// 顶部更多菜单
    @State private var showMenu = false
    /// 是否展示播放页（点音乐卡片的播放按钮时打开）
    @State private var showPlayerPage = false

    @ObservedObject private var playerState = PlayerState.shared
    /// 轻提示
    @State private var alertMessage: String?

    var body: some View {
        ZStack(alignment: .leading) {
            VStack(spacing: 0) {
                header

                ScrollViewReader { proxy in
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: Dimens.middleMargin) {
                            if messages.isEmpty {
                                welcomeView
                            } else {
                                ForEach(messages) { item in
                                    bubble(for: item)
                                        .id(item.id)
                                }
                            }
                        }
                        .padding(Dimens.middleMargin)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .onChange(of: messages.last?.text) { _, _ in
                        // 流式输出时跟随滚动到底部
                        if let last = messages.last {
                            withAnimation(.easeOut(duration: 0.15)) {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }

                inputBar
            }
            .background(Colors.pageBackgroundColor)

            // 会话记录抽屉（左侧 70% 宽，点遮罩关闭）
            if showSessions {
                sessionDrawer
            }
        }
        .onAppear(perform: loadModels)
        .fullScreenCover(isPresented: $showPlayerPage) {
            MusicPlayerPage()
        }
        .confirmationDialog("选择模型", isPresented: $showModelPicker, titleVisibility: .visible) {
            ForEach(Array(models.enumerated()), id: \.element.id) { index, model in
                Button(model.modelName) { activeModelIndex = index }
            }
            Button("取消", role: .cancel) {}
        }
        .confirmationDialog("更多", isPresented: $showMenu, titleVisibility: .hidden) {
            Button("会话记录") { openSessions() }
            Button("切换模型") { showModelPicker = true }
            Button("取消", role: .cancel) {}
        }
        .alert("提示", isPresented: Binding(
            get: { alertMessage != nil },
            set: { if !$0 { alertMessage = nil } }
        )) {
            Button("确定", role: .cancel) {}
        } message: {
            Text(alertMessage ?? "")
        }
        .onDisappear {
            // 离开页面取消未完成的流式回复
            AgentChatService.shared.cancel()
        }
    }

    // MARK: - 子视图

    /// 顶部标题栏（标题 + 模型切换）
    private var header: some View {
        ZStack {
            // 中间：当前模型（点一下切换模型），箭头向下
            Button(action: { showModelPicker = true }) {
                HStack(spacing: Dimens.smallMargin) {
                    Text(activeModelName)
                        .font(.system(size: Dimens.normalFont))
                        .foregroundColor(Colors.subColor)
                        .lineLimit(1)

                    Image("icon_down")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: Dimens.smallIcon, height: Dimens.smallIcon)
                }
            }
            .buttonStyle(.plain)

            HStack(spacing: Dimens.middleMargin) {
                Button(action: { dismiss() }) {
                    Image("icon_back")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: Dimens.smallIcon, height: Dimens.smallIcon)
                }
                .buttonStyle(.plain)

                Spacer(minLength: Dimens.middleMargin)

                // 更多菜单（会话记录 / 切换模型）
                Button(action: { showMenu = true }) {
                    Image("icon_music_menu")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: Dimens.smallIcon, height: Dimens.smallIcon)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(Dimens.middleMargin)
        .background(Colors.whiteColor)
    }

    /// 会话记录抽屉（左侧）
    private var sessionDrawer: some View {
        ZStack(alignment: .leading) {
            // 遮罩：点一下关闭
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture { showSessions = false }

            VStack(spacing: 0) {
                HStack(spacing: Dimens.middleMargin) {
                    Text("会话记录")
                        .font(.system(size: Dimens.middleFont))
                        .foregroundColor(Colors.blackColor)
                    Spacer()
                    Button(action: { showSessions = false }) {
                        Image("icon_close")
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                            .frame(width: Dimens.smallIcon, height: Dimens.smallIcon)
                    }
                    .buttonStyle(.plain)
                }
                .padding(Dimens.middleMargin)

                Divider()

                if sessions.isEmpty {
                    Text(isSessionLoading ? "加载中..." : "暂无会话记录")
                        .font(.system(size: Dimens.normalFont))
                        .foregroundColor(Colors.subColor)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        LazyVStack(spacing: 0) {
                            ForEach(sessions) { session in
                                sessionRow(session)
                                Divider()
                            }
                            // 滚到最后一条自动加载下一页
                            if sessions.count < sessionTotal {
                                Text("加载中...")
                                    .font(.system(size: Dimens.tagFont))
                                    .foregroundColor(Colors.subColor)
                                    .padding(Dimens.middleMargin)
                                    .onAppear { loadMoreSessions() }
                            }
                        }
                    }
                }
            }
            .frame(width: UIScreen.main.bounds.width * 0.7)
            .background(Colors.whiteColor)
            .ignoresSafeArea(edges: .bottom)
        }
        .transition(.move(edge: .leading))
    }

    /// 会话列表的某一条
    private func sessionRow(_ session: ChatSession) -> some View {
        Button(action: { openSession(session) }) {
            VStack(alignment: .leading, spacing: Dimens.smallMargin) {
                Text(session.title?.isEmpty == false ? session.title! : "新会话")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.blackColor)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: Dimens.smallMargin) {
                    Text(session.lastTime ?? "")
                        .font(.system(size: Dimens.tagFont))
                        .foregroundColor(Colors.subColor)
                    Spacer()
                    Text("\(session.turnCount ?? 0) 轮")
                        .font(.system(size: Dimens.tagFont))
                        .foregroundColor(Colors.subColor)
                }
            }
            .padding(.horizontal, Dimens.middleMargin)
            .padding(.vertical, Dimens.middleMargin)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// 空态欢迎语
    private var welcomeView: some View {
        VStack(spacing: Dimens.middleMargin) {
            Image("icon_ai")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(width: Dimens.bigIcon, height: Dimens.bigIcon)

            Text("您好，我是智能音乐助手小吴同学，请问有什么可以帮助您")
                .font(.system(size: Dimens.normalFont))
                .foregroundColor(Colors.subColor)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, Dimens.bigIcon)
    }

    /// 消息气泡
    private func bubble(for item: ChatItem) -> some View {
        HStack(alignment: .top, spacing: 0) {
            if item.isUser { Spacer(minLength: Dimens.bigIcon) }

            if item.isUser {
                Text(item.text)
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.whiteColor)
                    .padding(Dimens.middleMargin)
                    .background(Colors.primaryColor)
                    .cornerRadius(Dimens.borderRadius)
                    .textSelection(.enabled)
            } else {
                // AI 回复：正文按 markdown 渲染，<music> 标签渲染成音乐卡片
                VStack(alignment: .leading, spacing: Dimens.smallMargin) {
                    if item.isStreaming && item.text.isEmpty {
                        Text("正在思考...")
                            .font(.system(size: Dimens.normalFont))
                            .foregroundColor(Colors.blackColor)
                    } else {
                        ForEach(ChatContentParser.parseChatContent(item.text, isCompleted: !item.isStreaming)) { segment in
                            switch segment.type {
                            case .music:
                                ChatMusicCardView(musics: segment.musicList, onPlay: { playChatMusic($0, in: segment.musicList) })
                            case .text:
                                MarkdownTextView(text: segment.content)
                            }
                        }
                    }
                }
                .padding(Dimens.middleMargin)
                .background(Colors.whiteColor)
                .cornerRadius(Dimens.borderRadius)
            }

            if !item.isUser { Spacer(minLength: Dimens.bigIcon) }
        }
    }

    /// 点 AI 回复里音乐卡片的播放按钮：把这些歌设为播放列表、播当前这首，并跳到播放页
    private func playChatMusic(_ music: Music, in list: [Music]) {
        if playerState.currentMusic?.id != music.id {
            playerState.setMusicList(list)
            playerState.setClassifyName(Constants.MusicConfig.chatClassifyName)
            playerState.setMusic(music, autoPlay: true)
        }
        showPlayerPage = true
    }

    /// 底部输入条
    private var inputBar: some View {
        HStack(spacing: Dimens.middleMargin) {
            TextField("", text: $inputText, prompt: Text("输入你的问题")
                .foregroundColor(Colors.grayColor))
                .font(.system(size: Dimens.normalFont))
                .foregroundColor(Colors.blackColor)
                .submitLabel(.send)
                .onSubmit(send)
                .padding(.horizontal, Dimens.middleMargin)
                .frame(height: Dimens.smallBtnHeight)
                .background(Colors.whiteColor)
                .cornerRadius(Dimens.smallBtnHeight / 2)

            Button(action: send) {
                Text("发送")
                    .font(.system(size: Dimens.normalFont))
                    .foregroundColor(Colors.whiteColor)
                    .padding(.horizontal, Dimens.middleMargin)
                    .frame(height: Dimens.smallBtnHeight)
                    .background(canSend ? Colors.primaryColor : Colors.grayColor)
                    .cornerRadius(Dimens.smallBtnHeight / 2)
            }
            .buttonStyle(.plain)
            .disabled(!canSend || isReceiving)
        }
        .padding(Dimens.middleMargin)
        .background(Colors.pageBackgroundColor)
    }

    // MARK: - 计算属性

    private var activeModelName: String {
        guard models.indices.contains(activeModelIndex) else { return "默认模型" }
        return models[activeModelIndex].modelName
    }

    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - 数据

    /// 拉取模型列表
    private func loadModels() {
        guard models.isEmpty else { return }
        HTTPClient.shared.getModelList(companyId: Constants.ChatConfig.companyId) { result in
            DispatchQueue.main.async {
                switch result {
                case .success(let (list, _)):
                    // 后端 chat 服务只支持 ollama 类型模型（online 会返回「不支持的模型类型」），
                    // 因此把 ollama 排前面，online 作为兜底
                    let usable = list.filter { ($0.disabled ?? 0) == 0 }
                    let local = usable.filter { $0.type != "online" }
                    let online = usable.filter { $0.type == "online" }
                    models = local + online
                    activeModelIndex = 0
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - 会话记录

    /// 打开会话记录抽屉（每次打开都重新拉第一页）
    private func openSessions() {
        showSessions = true
        loadSessions(reset: true)
    }

    /// 拉会话列表
    /// 接口：`GET /service/agent/getChatSessionList?pageNum=&pageSize=`
    private func loadSessions(reset: Bool) {
        guard !isSessionLoading else { return }
        isSessionLoading = true
        let page = reset ? 1 : sessionPageNum + 1

        HTTPClient.shared.getChatSessionList(pageNum: page, pageSize: Constants.ChatConfig.sessionPageSize) { result in
            DispatchQueue.main.async {
                isSessionLoading = false
                switch result {
                case .success(let (list, total)):
                    sessionTotal = total
                    sessionPageNum = page
                    if reset {
                        sessions = list
                    } else {
                        // 翻页去重（同一 chatId 只留一条）
                        for item in list where !sessions.contains(where: { $0.chatId == item.chatId }) {
                            sessions.append(item)
                        }
                    }
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    /// 滚到底加载下一页会话
    private func loadMoreSessions() {
        guard !isSessionLoading, sessions.count < sessionTotal else { return }
        loadSessions(reset: false)
    }

    /// 点击会话条目：拉该会话的多轮对话，铺到聊天框里
    /// 接口：`GET /service/agent/getChatHistoryDetail?chatId=&pageNum=&pageSize=`（按时间正序）
    private func openSession(_ session: ChatSession) {
        guard !isDetailLoading else { return }
        isDetailLoading = true

        HTTPClient.shared.getChatHistoryDetail(
            chatId: session.chatId,
            pageNum: 1,
            pageSize: Constants.ChatConfig.detailPageSize
        ) { result in
            DispatchQueue.main.async {
                isDetailLoading = false
                switch result {
                case .success(let (list, _)):
                    // 切换会话时停掉未完成的流
                    AgentChatService.shared.cancel()
                    isReceiving = false
                    chatId = session.chatId
                    messages = []
                    for item in list {
                        if let prompt = item.prompt, !prompt.isEmpty {
                            messages.append(ChatItem(isUser: true, text: prompt))
                        }
                        if let content = item.content, !content.isEmpty {
                            messages.append(ChatItem(isUser: false, text: content))
                        }
                    }
                    showSessions = false
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: - 交互

    /// 发送消息
    private func send() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isReceiving else { return }
        guard models.indices.contains(activeModelIndex) else {
            alertMessage = "暂无可用模型，请稍后再试"
            return
        }

        inputText = ""
        isReceiving = true

        messages.append(ChatItem(isUser: true, text: text))
        messages.append(ChatItem(isUser: false, text: "", isStreaming: true))

        let aiIndex = messages.count - 1
        let model = models[activeModelIndex]

        AgentChatService.shared.chat(
            prompt: text,
            chatId: chatId,
            modelId: model.id,
            showThink: Constants.ChatConfig.showThink,
            tenantId: "",
            onChunk: { chunk in
                guard messages.indices.contains(aiIndex) else { return }
                messages[aiIndex].text += chunk
            },
            onComplete: { error in
                if messages.indices.contains(aiIndex) {
                    messages[aiIndex].isStreaming = false
                }
                isReceiving = false
                if let error = error {
                    alertMessage = "AI 回复失败：\(error)"
                }
            }
        )
    }
}

#Preview {
    ChatPage()
}
