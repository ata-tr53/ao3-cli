//
//  BookmarkExtras.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 2.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

// MARK: - ao3 bookmark edit

extension BookmarkCommand {
    struct Edit: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "edit",
            abstract: "Update an existing bookmark by its bookmark ID."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 bookmark ID (shown by 'ao3 bookmark list').")
        var id: Int

        @Option(name: [.short, .long], help: "Updated bookmark notes (pass '-' to read from stdin).")
        var notes: String?

        @Option(name: [.short, .long], help: "Bookmarker tag (repeatable).")
        var tag: [String] = []

        @Option(name: [.short, .long], help: "Collection name (repeatable).")
        var collection: [String] = []

        @Flag(name: .long, help: "Mark bookmark as private.")
        var `private`: Bool = false

        @Flag(name: .long, help: "Mark bookmark as a recommendation (rec).")
        var rec: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                let resolvedNotes = notes == "-" ? try out.readStdinText() : (notes ?? "")
                let draft = AO3BookmarkDraft(
                    notes: resolvedNotes,
                    tags: tag,
                    collections: collection,
                    isPrivate: `private`,
                    isRec: rec
                )
                try await AO3Client.shared.bookmarks.update(id: id, draft: draft)

                switch global.format {
                case .json:
                    struct Payload: Encodable { let bookmarkID: Int; let updated: Bool }
                    try out.printJSON(Payload(bookmarkID: id, updated: true))
                case .text:
                    out.print("\(out.style("Updated", with: .green, .bold)) bookmark #\(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 bookmark search

extension BookmarkCommand {
    struct Search: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "search",
            abstract: "Search public AO3 bookmarks."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "Optional work query string.")
        var query: String?

        @Option(name: .long, help: "Search within bookmarker notes.")
        var notes: String?

        @Option(name: .long, help: "Filter by bookmarker username.")
        var bookmarker: String?

        @Flag(name: .long, help: "Only show recommendations (recs).")
        var rec: Bool = false

        @Flag(name: .long, help: "Only show bookmarks with notes.")
        var withNotes: Bool = false

        @Flag(name: [.short, .long], help: "Ignore cached search results.")
        var refresh: Bool = false

        mutating func run() async throws {
            let filter = AO3BookmarkSearchFilter(
                workQuery: query,
                bookmarkNotesQuery: notes,
                bookmarker: bookmarker,
                recsOnly: rec,
                withNotesOnly: withNotes
            )
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.search.bookmarksPage(filter: filter, page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.search.allBookmarks(
                        filter: filter,
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { bookmarks, pageInfo, out in
                    guard !bookmarks.isEmpty else {
                        out.print(out.style("No bookmarks found.", with: .dim))
                        return
                    }
                    for (index, item) in bookmarks.enumerated() {
                        if index > 0 { out.print() }
                        let title: String = switch item.target {
                        case .work(let fic): fic.displayName
                        case .series(let series): "[Series] \(series.name)"
                        case .externalWork(_, let title, _, _): "[External] \(title)"
                        case .deleted: "Deleted / Unavailable Work"
                        }
                        out.print("\(out.style("[bookmark:\(item.id)]", with: .dim)) \(out.style(title, with: .bold))  by \(out.style(item.user.displayedName, with: .cyan))")
                        if let notes = item.notes, !notes.isEmpty {
                            for line in out.renderHTML(notes).split(separator: "\n") {
                                out.print("  \(line)")
                            }
                        }
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(bookmarks.count) bookmark(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(bookmarks.count) bookmark(s) total", with: .dim))
                    }
                }
            )
        }
    }
}
