import SwiftUI

/// Reading view for Markdown notes, styled to feel like Obsidian's reading mode.
struct MarkdownView: View {
    let source: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(Array(MarkdownParser.parse(source).enumerated()), id: \.offset) { _, block in
                MarkdownBlockView(block: block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Inline styling on top of the core's inline parse: links take the accent colour.
enum MarkdownStyle {
    static func inline(_ text: String) -> AttributedString {
        var s = MarkdownInline.attributed(text)
        let linkRanges = s.runs.compactMap { $0.link == nil ? nil : $0.range }
        for range in linkRanges {
            s[range].foregroundColor = Theme.accent
        }
        return s
    }
}

private struct MarkdownBlockView: View {
    let block: MDBlock

    var body: some View {
        switch block {
        case .heading(let level, let text):
            Text(MarkdownStyle.inline(text))
                .font(Theme.titleFont(headingSize(level)))
                .padding(.top, level <= 2 ? 8 : 2)

        case .paragraph(let text):
            Text(MarkdownStyle.inline(text))
                .lineSpacing(4)

        case .list(let items):
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    MarkdownListRow(item: item)
                }
            }

        case .quote(let lines):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Theme.accent)
                    .frame(width: 3)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                        Text(MarkdownStyle.inline(line))
                            .foregroundStyle(.secondary)
                    }
                }
            }

        case .callout(let kind, let title, let lines):
            MarkdownCallout(kind: kind, title: title, lines: lines)

        case .code(let language, let text):
            MarkdownCode(language: language, text: text)

        case .table(let header, let rows):
            MarkdownTable(header: header, rows: rows)

        case .rule:
            Divider().padding(.vertical, 4)
        }
    }

    private func headingSize(_ level: Int) -> CGFloat {
        switch level {
        case 1: 30
        case 2: 24
        case 3: 20
        case 4: 18
        default: 16
        }
    }
}

private struct MarkdownListRow: View {
    let item: MDListItem

    private static let bullets = ["•", "◦", "▪"]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            marker
            Text(MarkdownStyle.inline(item.text))
                .strikethrough(item.checked == true, color: .secondary)
                .foregroundStyle(item.checked == true ? .secondary : .primary)
        }
        .padding(.leading, CGFloat(item.depth) * 22)
    }

    @ViewBuilder
    private var marker: some View {
        if let checked = item.checked {
            Image(systemName: checked ? "checkmark.square.fill" : "square")
                .foregroundStyle(checked ? Theme.accent : .secondary)
        } else {
            switch item.marker {
            case .bullet:
                Text(Self.bullets[min(item.depth, Self.bullets.count - 1)])
                    .foregroundStyle(.secondary)
                    .frame(width: 14, alignment: .center)
            case .number(let n):
                Text("\(n).")
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(minWidth: 14, alignment: .trailing)
            }
        }
    }
}

private struct MarkdownCallout: View {
    let kind: String
    let title: String
    let lines: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(Theme.accent)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                Text(MarkdownStyle.inline(line))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.accent.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(Theme.accent).frame(width: 3).padding(.vertical, 10)
        }
    }

    private var icon: String {
        switch kind {
        case "tip", "hint", "important": "lightbulb"
        case "warning", "caution", "danger": "exclamationmark.triangle"
        case "question", "help", "faq": "questionmark.circle"
        case "quote", "cite": "quote.opening"
        case "success", "check", "done": "checkmark.circle"
        case "info", "abstract", "summary": "info.circle"
        default: "pencil.line"
        }
    }
}

private struct MarkdownCode: View {
    let language: String?
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let language {
                Text(language)
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal) {
                Text(text)
                    .font(.system(.callout, design: .monospaced))
                    .fixedSize(horizontal: true, vertical: false)
            }
            .scrollIndicators(.hidden)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

private struct MarkdownTable: View {
    let header: [String]
    let rows: [[String]]

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 8) {
            GridRow {
                ForEach(Array(header.enumerated()), id: \.offset) { _, cell in
                    Text(MarkdownStyle.inline(cell)).fontWeight(.semibold)
                }
            }
            Divider()
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                GridRow {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                        Text(MarkdownStyle.inline(cell))
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.separator)
        }
    }
}
