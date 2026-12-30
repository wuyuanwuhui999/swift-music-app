//
//  MarkdownTextView.swift
//  music
//
//  Created by 吴文强 on 2026/11/01.
//

import SwiftUI

/// 轻量 markdown 渲染（AI 回复是 markdown 文本）
///
/// 块级：标题（`#`~`######`）、无序列表（`-` / `*` / `+`）、有序列表（`1.`）、代码块（```）、段落
/// 行内：`**粗体**`、`*斜体*`、`` `行内代码` ``、`[链接](url)` 交给 `AttributedString(markdown:)`
struct MarkdownTextView: View {
    /// markdown 原文
    let text: String
    /// 字号（默认跟随正文）
    var fontSize: CGFloat = Dimens.normalFont
    /// 文字颜色
    var textColor: Color = Colors.blackColor

    var body: some View {
        VStack(alignment: .leading, spacing: Dimens.smallMargin) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 块

    /// markdown 块
    private enum Block {
        case heading(String, Int)      // 文本、级别
        case bullet(String)            // 无序列表项
        case ordered(String, String)   // 序号、文本
        case code(String)              // 代码块
        case paragraph(String)         // 段落
    }

    @ViewBuilder
    private func blockView(_ block: Block) -> some View {
        switch block {
        case .heading(let text, let level):
            Text(inline(text))
                .font(.system(size: headingSize(level), weight: level <= 2 ? .bold : .semibold))
                .foregroundColor(textColor)
                .frame(maxWidth: .infinity, alignment: .leading)

        case .bullet(let text):
            HStack(alignment: .top, spacing: Dimens.smallMargin / 2) {
                Text("•")
                    .font(.system(size: fontSize))
                    .foregroundColor(textColor)
                Text(inline(text))
                    .font(.system(size: fontSize))
                    .foregroundColor(textColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .ordered(let index, let text):
            HStack(alignment: .top, spacing: Dimens.smallMargin / 2) {
                Text("\(index).")
                    .font(.system(size: fontSize))
                    .foregroundColor(textColor)
                Text(inline(text))
                    .font(.system(size: fontSize))
                    .foregroundColor(textColor)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .code(let text):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(text)
                    .font(.system(size: fontSize - 2, design: .monospaced))
                    .foregroundColor(textColor)
                    .padding(Dimens.smallMargin)
            }
            .background(Colors.pageBackgroundColor)
            .cornerRadius(Dimens.borderRadius / 2)

        case .paragraph(let text):
            Text(inline(text))
                .font(.system(size: fontSize))
                .foregroundColor(textColor)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 标题字号
    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: return fontSize + 6
        case 2: return fontSize + 4
        case 3: return fontSize + 2
        default: return fontSize
        }
    }

    /// 行内 markdown → AttributedString（失败时退回纯文本）
    /// `AttributedString(markdown:)` 生成的是 inlinePresentationIntent，这里显式换成字重/字体，
    /// 否则外层 `.font()` 会把粗体盖掉
    private func inline(_ text: String) -> AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        guard var attributed = try? AttributedString(markdown: text, options: options) else {
            return AttributedString(text)
        }
        // 先收集要改的区间，再统一赋值（边遍历边改会漏）
        var boldRanges: [Range<AttributedString.Index>] = []
        var italicRanges: [Range<AttributedString.Index>] = []
        var codeRanges: [Range<AttributedString.Index>] = []
        for run in attributed.runs {
            guard let intent = run.inlinePresentationIntent else { continue }
            if intent.contains(.stronglyEmphasized) {
                boldRanges.append(run.range)
            } else if intent.contains(.emphasized) {
                italicRanges.append(run.range)
            } else if intent.contains(.code) {
                codeRanges.append(run.range)
            }
        }
        for range in boldRanges {
            attributed[range].font = .system(size: fontSize, weight: .bold)
        }
        for range in italicRanges {
            attributed[range].font = .system(size: fontSize).italic()
        }
        for range in codeRanges {
            attributed[range].font = .system(size: fontSize - 2, design: .monospaced)
        }
        return attributed
    }

    // MARK: - 解析

    /// 把 markdown 拆成块
    private var blocks: [Block] {
        var result: [Block] = []
        var paragraphLines: [String] = []
        var codeLines: [String] = []
        var inCode = false

        func flushParagraph() {
            guard !paragraphLines.isEmpty else { return }
            result.append(.paragraph(paragraphLines.joined(separator: "\n")))
            paragraphLines.removeAll()
        }

        for rawLine in text.components(separatedBy: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces)

            // 代码块围栏
            if line.hasPrefix("```") {
                if inCode {
                    result.append(.code(codeLines.joined(separator: "\n")))
                    codeLines.removeAll()
                    inCode = false
                } else {
                    flushParagraph()
                    inCode = true
                }
                continue
            }
            if inCode {
                codeLines.append(rawLine)
                continue
            }

            if line.isEmpty {
                flushParagraph()
                continue
            }

            // 标题
            if let heading = match(line, pattern: "^(#{1,6})\\s+(.*)$") {
                flushParagraph()
                result.append(.heading(heading[1], heading[0].count))
                continue
            }

            // 无序列表
            if let bullet = match(line, pattern: "^[-*+]\\s+(.*)$") {
                flushParagraph()
                result.append(.bullet(bullet[0]))
                continue
            }

            // 有序列表
            if let ordered = match(line, pattern: "^(\\d+)[.)]\\s+(.*)$") {
                flushParagraph()
                result.append(.ordered(ordered[0], ordered[1]))
                continue
            }

            paragraphLines.append(line)
        }

        if inCode && !codeLines.isEmpty {
            result.append(.code(codeLines.joined(separator: "\n")))
        }
        flushParagraph()
        return result
    }

    /// 正则匹配：返回捕获组数组（index 0 为第一个捕获组）
    private func match(_ text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsText = text as NSString
        guard let result = regex.firstMatch(in: text, options: [], range: NSRange(location: 0, length: nsText.length)) else {
            return nil
        }
        guard result.numberOfRanges > 1 else { return nil }
        var groups: [String] = []
        for index in 1..<result.numberOfRanges {
            groups.append(nsText.substring(with: result.range(at: index)))
        }
        return groups
    }
}
