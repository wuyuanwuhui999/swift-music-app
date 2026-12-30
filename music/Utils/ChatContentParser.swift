//
//  ChatContentParser.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import Foundation

/// 会话正文的片段类型
enum ChatSegmentType {
    /// 普通正文（markdown，用 `MarkdownTextView` 渲染）
    case text
    /// `<music></music>` 标签里的歌曲列表（渲染成音乐卡片）
    case music
}

/// 会话正文片段
struct ChatSegment: Identifiable {
    let id = UUID()
    let type: ChatSegmentType
    /// 正文内容（type == .text 时有值）
    let content: String
    /// 歌曲列表（type == .music 时有值）
    let musicList: [Music]
}

/// 会话正文解析（对齐 uniapp `utils/util.ts` 的 `parseMusicList` / `parseChatContent`）
enum ChatContentParser {

    /// 正则：`<music> ... </music>`
    private static let musicTagPattern = try! NSRegularExpression(
        pattern: "<music\\s*>([\\s\\S]*?)</music\\s*>",
        options: [.caseInsensitive]
    )

    /// 未闭合的 `<music>` 标签
    private static let unClosedPattern = try! NSRegularExpression(
        pattern: "<music\\s*>",
        options: [.caseInsensitive]
    )

    /// 把 `<music></music>` 里的歌曲列表字符串解析成音乐对象数组
    /// - Parameter content: 大模型返回的音乐列表字符串（JSON 数组，兼容单引号、True/False/None、尾随逗号）
    /// - Returns: 音乐对象数组，解析失败返回空数组
    static func parseMusicList(_ content: String) -> [Music] {
        var text = content.trimmingCharacters(in: .whitespacesAndNewlines)
        // 去掉可能被 markdown 代码块包裹的标记
        text = text.replacingOccurrences(of: "^```[a-zA-Z]*\\s*", with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: "\\s*```$", with: "", options: .regularExpression)
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return [] }

        guard var data = text.data(using: .utf8) else { return [] }
        if let list = decodeMusicList(data) { return list }

        // 兼容单引号、True/False/None、尾随逗号等非标准 JSON 写法
        let formatted = text
            .replacingOccurrences(of: "'", with: "\"")
            .replacingOccurrences(of: "\\bTrue\\b", with: "true", options: .regularExpression)
            .replacingOccurrences(of: "\\bFalse\\b", with: "false", options: .regularExpression)
            .replacingOccurrences(of: "\\bNone\\b", with: "null", options: .regularExpression)
            .replacingOccurrences(of: ",\\s*([\\]}])", with: "$1", options: .regularExpression)
        data = formatted.data(using: .utf8) ?? Data()
        if let list = decodeMusicList(data) { return list }

        // 兼容外层包了一层对象，例如 { musicList: [...] }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for key in ["musicList", "data", "list"] {
                if let array = object[key],
                   let wrapped = try? JSONSerialization.data(withJSONObject: array),
                   let list = decodeMusicList(wrapped) {
                    return list
                }
            }
        }
        print("⚠️ 音乐列表解析失败: \(content.prefix(200))")
        return []
    }

    /// 解析 JSON 数组为歌曲列表，过滤掉没有歌曲 id 的数据
    private static func decodeMusicList(_ data: Data) -> [Music]? {
        guard let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return nil }
        var result: [Music] = []
        for item in array {
            // 过滤掉没有歌曲 id 的数据，避免播放时取不到歌曲
            guard let idValue = item["id"], "\(idValue)" != "", "\(idValue)" != "null" else { continue }
            if let itemData = try? JSONSerialization.data(withJSONObject: item),
               let music = try? JSONDecoder().decode(Music.self, from: itemData) {
                result.append(music)
            }
        }
        return result
    }

    /// 拆分正文：把 `<music></music>` 标签解析成音乐列表片段，其余内容作为正文片段
    /// - Parameters:
    ///   - content: 大模型输出的正文 / 会话详情里的 content
    ///   - isCompleted: 该条消息是否已经生成完：生成中不渲染未闭合的 `<music>`，避免露出半截 JSON
    static func parseChatContent(_ content: String, isCompleted: Bool = true) -> [ChatSegment] {
        var segments: [ChatSegment] = []
        let text = content
        let nsText = text as NSString

        let matches = musicTagPattern.matches(in: text, options: [], range: NSRange(location: 0, length: nsText.length))
        var lastIndex = 0

        for match in matches {
            // <music> 标签前面的正文
            let prevRange = NSRange(location: lastIndex, length: match.range.location - lastIndex)
            let prevText = nsText.substring(with: prevRange)
            if !prevText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                segments.append(ChatSegment(type: .text, content: prevText, musicList: []))
            }

            // 标签里的音乐列表
            let musicText = nsText.substring(with: match.range(at: 1))
            let musicList = parseMusicList(musicText)
            if !musicList.isEmpty {
                segments.append(ChatSegment(type: .music, content: "", musicList: musicList))
            } else {
                // 解析失败时把原文展示出来，避免内容丢失
                segments.append(ChatSegment(type: .text, content: nsText.substring(with: match.range), musicList: []))
            }
            lastIndex = match.range.location + match.range.length
        }

        // 剩余内容
        var rest = nsText.substring(from: lastIndex)
        if !isCompleted {
            // 生成中：丢掉半截的 <music> 标签
            let searchRange = NSRange(location: 0, length: (rest as NSString).length)
            if let unClosed = unClosedPattern.firstMatch(in: rest, options: [], range: searchRange) {
                rest = (rest as NSString).substring(to: unClosed.range.location)
            }
        }
        if !rest.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            segments.append(ChatSegment(type: .text, content: rest, musicList: []))
        }
        return segments
    }
}
