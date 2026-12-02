//
//  LocalDocumentParser.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 2.12.2026.
//

import Foundation

/// Parses a local `.md`, `.txt`, or `.html` file with optional `---` key/value frontmatter
/// into metadata fields + AO3-ready HTML body content.
struct LocalDocument: Sendable {
    let frontmatter: [String: String]
    let bodyHTML: String
    let wordCount: Int

    /// Reads a list value separated by commas (e.g. `tags: Fluff, Slow Burn`).
    func list(for key: String) -> [String] {
        guard let raw = frontmatter[key.lowercased()] else { return [] }
        return raw
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    func value(for key: String) -> String? {
        guard let raw = frontmatter[key.lowercased()]?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else {
            return nil
        }
        return raw
    }

    static func load(path: String, rawHTML: Bool = false) throws -> LocalDocument {
        let rawText: String
        let fileExtension: String

        if path == "-" {
            let data = try FileHandle.standardInput.readToEnd() ?? Data()
            rawText = String(decoding: data, as: UTF8.self)
            fileExtension = rawHTML ? "html" : "md"
        } else {
            let expanded = (path as NSString).expandingTildeInPath
            let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
            let url = URL(fileURLWithPath: expanded, relativeTo: cwd).standardizedFileURL
            rawText = try String(contentsOf: url, encoding: .utf8)
            fileExtension = url.pathExtension.lowercased()
        }

        let (metadata, body) = splitFrontmatter(rawText)
        let treatAsHTML = rawHTML || fileExtension == "html" || fileExtension == "htm"
        let bodyHTML = treatAsHTML ? body.trimmingCharacters(in: .whitespacesAndNewlines) : convertMarkdownToAO3HTML(body)
        let wordCount = body
            .split { $0.isWhitespace || $0.isNewline }
            .count

        return LocalDocument(frontmatter: metadata, bodyHTML: bodyHTML, wordCount: wordCount)
    }

    // MARK: - Frontmatter Parsing

    private static func splitFrontmatter(_ input: String) -> ([String: String], String) {
        let normalized = input.replacingOccurrences(of: "\r\n", with: "\n")
        guard normalized.hasPrefix("---\n") else {
            return ([:], normalized)
        }

        let afterOpening = normalized.dropFirst(4)
        guard let closingRange = afterOpening.range(of: "\n---\n") ?? afterOpening.range(of: "\n---") else {
            return ([:], normalized)
        }

        let headerBlock = String(afterOpening[..<closingRange.lowerBound])
        let body = String(afterOpening[closingRange.upperBound...])

        var fields: [String: String] = [:]
        for line in headerBlock.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let colonIndex = line.firstIndex(of: ":") else { continue }
            let key = line[..<colonIndex].trimmingCharacters(in: .whitespaces).lowercased()
            var value = line[line.index(after: colonIndex)...].trimmingCharacters(in: .whitespaces)
            // Strip matching surrounding quotes if present (e.g. title: "My Story").
            if (value.hasPrefix("\"") && value.hasSuffix("\"")) || (value.hasPrefix("'") && value.hasSuffix("'")),
               value.count >= 2 {
                value = String(value.dropFirst().dropLast())
            }
            if !key.isEmpty {
                fields[key] = value
            }
        }
        return (fields, body)
    }

    // MARK: - Lightweight Markdown / Plain Text -> AO3 HTML

    private static func convertMarkdownToAO3HTML(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        let paragraphs = trimmed
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        return paragraphs.map { block -> String in
            if block == "---" || block == "***" {
                return "<hr />"
            }
            var escaped = escapeHTML(block)
            // Bold (**text**), then italic (*text*)
            escaped = escaped.replacing(/\*\*(.+?)\*\*/) { "<strong>\($0.output.1)</strong>" }
            escaped = escaped.replacing(/\*(.+?)\*/) { "<em>\($0.output.1)</em>" }
            escaped = escaped.replacingOccurrences(of: "\n", with: "<br />\n")
            return "<p>\(escaped)</p>"
        }.joined(separator: "\n\n")
    }

    private static func escapeHTML(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
}
