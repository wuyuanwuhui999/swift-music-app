//
//  ChatSession.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation

/// 智能体会话（`GET /service/agent/getChatSessionList` 返回，每个 chatId 一条）
struct ChatSession: Codable, Identifiable, Hashable {
    /// 会话 id（点击后用它对 `getChatHistoryDetail` 拉该会话的多轮对话）
    var chatId: String
    /// 会话标题 = 该会话首条提问（超 20 字截断加 …；无提问时为「新会话」）
    var title: String?
    /// 该会话最后一轮的提问
    var lastPrompt: String?
    /// 最后对话时间（yyyy-MM-dd HH:mm:ss）
    var lastTime: String?
    /// 该会话的轮次数（= 该 chatId 在 chat_history 的行数）
    var turnCount: Int?

    var id: String { chatId }

    private enum CodingKeys: String, CodingKey {
        case chatId, title, lastPrompt, lastTime, turnCount
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        chatId = c.flexibleString(.chatId) ?? ""
        title = c.flexibleString(.title)
        lastPrompt = c.flexibleString(.lastPrompt)
        lastTime = c.flexibleString(.lastTime)
        turnCount = c.flexibleInt(.turnCount)
    }
}

/// 会话详情里的一轮对话（`GET /service/agent/getChatHistoryDetail` 返回）
struct ChatSessionDetail: Codable, Identifiable {
    var id: Int?
    var chatId: String?
    /// 该轮提问
    var prompt: String?
    /// 该轮回复内容（可能含 <think> / <music> 标签）
    var content: String?
    var modelId: String?
    var createTime: String?

    private enum CodingKeys: String, CodingKey {
        case id, chatId, prompt, content, modelId, createTime
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.flexibleInt(.id)
        chatId = c.flexibleString(.chatId)
        prompt = c.flexibleString(.prompt)
        content = c.flexibleString(.content)
        modelId = c.flexibleString(.modelId)
        createTime = c.flexibleString(.createTime)
    }
}
