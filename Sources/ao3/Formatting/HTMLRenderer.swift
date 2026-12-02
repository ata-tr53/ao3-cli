//
//  HTMLRenderer.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import Foundation
import SwiftSoup

/// Converts AO3 / OTW HTML fragments into clean, ANSI-styled terminal text.
struct HTMLRenderer: Sendable {
    let useColor: Bool

    init(useColor: Bool) {
        self.useColor = useColor
    }

    init(output: Output) {
        self.useColor = output.useStdoutColor
    }

    /// Parses an HTML fragment and renders it for terminal display.
    func render(_ html: String) -> String {
        do {
            let document = try SwiftSoup.parseBodyFragment(html)
            guard let body = document.body() else { return html }

            var context = RenderContext(useColor: useColor)
            renderChildren(of: body, into: &context)
            return normalizeWhitespace(context.result)
        } catch {
            return html
        }
    }

    // MARK: - DOM Tree Traversal

    private func renderChildren(of element: Element, into context: inout RenderContext) {
        for child in element.getChildNodes() {
            renderNode(child, into: &context)
        }
    }

    private func renderNode(_ node: Node, into context: inout RenderContext) {
        if let textNode = node as? TextNode {
            let text = context.preserveWhitespace
                ? textNode.getWholeText()
                : collapseInlineWhitespace(textNode.text())
            guard !text.isEmpty else { return }
            context.appendText(text)
            return
        }

        guard let element = node as? Element else { return }
        let tag = element.tagName().lowercased()

        switch tag {
        // Line breaks & dividers
        case "br":
            context.appendNewline()
        case "hr":
            context.ensureBlankLine()
            context.withStyle(.dim) { $0.appendText("────────") }
            context.ensureBlankLine()

        // Inline styling
        case "strong", "b":
            context.withStyle(.bold) { renderChildren(of: element, into: &$0) }
        case "em", "i":
            context.withStyle(.italic) { renderChildren(of: element, into: &$0) }
        case "u":
            context.withStyle(.underline) { renderChildren(of: element, into: &$0) }
        case "s", "del", "strike":
            context.withStyle(.strikethrough) { renderChildren(of: element, into: &$0) }
        case "small":
            context.withStyle(.dim) { renderChildren(of: element, into: &$0) }
        case "code":
            context.withStyle(.cyan) { renderChildren(of: element, into: &$0) }

        // Links
        case "a":
            context.withStyle(.underline) { renderChildren(of: element, into: &$0) }
            if let href = try? element.attr("href").trimmingCharacters(in: .whitespacesAndNewlines),
               !href.isEmpty,
               !href.hasPrefix("#") {
                let linkText = (try? element.text().trimmingCharacters(in: .whitespacesAndNewlines)) ?? ""
                if linkText != href {
                    context.appendText(" ")
                    context.withStyle(.dim) { $0.appendText("(\(href))") }
                }
            }

        // Headings
        case "h1", "h2", "h3", "h4", "h5", "h6":
            context.ensureBlankLine()
            context.withStyle(.bold) { renderChildren(of: element, into: &$0) }
            context.ensureBlankLine()

        // Paragraphs & generic blocks
        case "p", "div", "section", "article":
            context.ensureBlankLine()
            renderChildren(of: element, into: &context)
            context.ensureBlankLine()

        // Preformatted text
        case "pre":
            context.ensureBlankLine()
            let previous = context.preserveWhitespace
            context.preserveWhitespace = true
            renderChildren(of: element, into: &context)
            context.preserveWhitespace = previous
            context.ensureBlankLine()

        // Blockquotes
        case "blockquote":
            context.ensureBlankLine()
            var inner = RenderContext(useColor: useColor)
            renderChildren(of: element, into: &inner)
            let quoted = normalizeWhitespace(inner.result)
                .split(separator: "\n", omittingEmptySubsequences: false)
                .map { line -> String in
                    let bar = useColor ? "\(Output.Style.dim.rawValue)│\(Output.Style.reset.rawValue)" : "│"
                    return line.isEmpty ? bar : "\(bar) \(line)"
                }
                .joined(separator: "\n")
            context.appendRaw(quoted)
            context.ensureBlankLine()

        // Lists
        case "ul":
            context.ensureBlankLine()
            for child in element.children() where child.tagName().lowercased() == "li" {
                context.ensureNewline()
                context.appendText("• ")
                renderChildren(of: child, into: &context)
                context.ensureNewline()
            }
            context.ensureBlankLine()

        case "ol":
            context.ensureBlankLine()
            var index = 1
            for child in element.children() where child.tagName().lowercased() == "li" {
                context.ensureNewline()
                context.appendText("\(index). ")
                renderChildren(of: child, into: &context)
                context.ensureNewline()
                index += 1
            }
            context.ensureBlankLine()

        // Non-visual tags
        case "script", "style":
            return

        // Default: transparently render children
        default:
            renderChildren(of: element, into: &context)
        }
    }

    // MARK: - Whitespace Cleanup

    private func collapseInlineWhitespace(_ text: String) -> String {
        text.replacing(/\s+/, with: " ")
    }

    private func normalizeWhitespace(_ text: String) -> String {
        // Trim trailing spaces on each line, collapse 3+ consecutive newlines to 2, and trim outer newlines.
        let lines = text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { $0.replacing(/[ \t]+$/, with: "") }
            .joined(separator: "\n")

        return lines
            .replacing(/\n{3,}/, with: "\n\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - ANSI Style Stack

/// Tracks active ANSI styles so nested tags (e.g. `<strong>a <em>b</em> c</strong>`)
/// cleanly restore outer styles instead of wiping them with a global reset.
private struct RenderContext {
    let useColor: Bool
    var preserveWhitespace: Bool = false
    private(set) var result: String = ""
    private var activeStyles: [Output.Style] = []

    init(useColor: Bool) {
        self.useColor = useColor
    }

    mutating func withStyle(_ style: Output.Style, body: (inout RenderContext) -> Void) {
        guard useColor else {
            body(&self)
            return
        }

        activeStyles.append(style)
        result += style.rawValue
        body(&self)
        activeStyles.removeLast()

        // Reset everything, then immediately re-apply any still-active outer styles.
        result += Output.Style.reset.rawValue
        if !activeStyles.isEmpty {
            result += activeStyles.map(\.rawValue).joined()
        }
    }

    mutating func appendText(_ text: String) {
        // Avoid leading spaces right after a newline unless preserving whitespace.
        if !preserveWhitespace, result.isEmpty || result.hasSuffix("\n") {
            let trimmed = text.replacing(/^[ \t]+/, with: "")
            guard !trimmed.isEmpty else { return }
            result += trimmed
        } else {
            result += text
        }
    }

    mutating func appendRaw(_ text: String) {
        result += text
    }

    mutating func appendNewline() {
        result += "\n"
    }

    mutating func ensureNewline() {
        guard !result.isEmpty, !result.hasSuffix("\n") else { return }
        result += "\n"
    }

    mutating func ensureBlankLine() {
        guard !result.isEmpty else { return }
        if result.hasSuffix("\n\n") { return }
        if result.hasSuffix("\n") {
            result += "\n"
        } else {
            result += "\n\n"
        }
    }
}
