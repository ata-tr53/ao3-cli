//
//  WorkPreviewFormatter.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import Foundation

extension Output {
    /// Renders a list of work previews as scannable terminal cards.
    func printWorkPreviews(
        _ works: [AO3FicPreview],
        pageInfo: (current: Int, total: Int)? = nil
    ) {
        guard !works.isEmpty else {
            print(style("No works found.", with: .dim))
            return
        }

        for (index, work) in works.enumerated() {
            if index > 0 { print() }

            let idTag = style("[\(work.id)]", with: .dim)
            let title = style(work.displayName, with: .bold)
            let authors = work.authors.isEmpty
                ? "Anonymous"
                : work.authors.map(\.displayedName).joined(separator: ", ")

            print("\(idTag) \(title)  by \(style(authors, with: .cyan))")

            let expected = work.expectedChapterCount.map(String.init) ?? "?"
            let rating = String(localized: work.contentRating.displayName)
            let stats = [
                rating,
                "\(work.wordCount.formatted()) words",
                "\(work.currentChapterCount)/\(expected) ch",
                "\(work.kudosCount.formatted()) kudos",
                work.language,
            ].joined(separator: "  •  ")
            print("  \(style(stats, with: .dim))")

            if !work.fandoms.isEmpty {
                let previewFandoms = work.fandoms.prefix(3).joined(separator: ", ")
                let extra = work.fandoms.count > 3 ? " (+\(work.fandoms.count - 3) more)" : ""
                print("  \(style("Fandoms:", with: .dim)) \(previewFandoms)\(extra)")
            }

            if let summary = work.summary, !summary.isEmpty {
                let plain = renderHTML(summary)
                    .replacing(/\s+/, with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !plain.isEmpty {
                    let snippet = plain.count > 160 ? String(plain.prefix(157)) + "..." : plain
                    print("  \(snippet)")
                }
            }
        }

        print()
        if let pageInfo {
            let footer = "Page \(pageInfo.current) of \(pageInfo.total)  •  \(works.count) work(s) shown"
            print(style(footer, with: .dim))
        } else {
            print(style("\(works.count) work(s) total", with: .dim))
        }
    }
}
