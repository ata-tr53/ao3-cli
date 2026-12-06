//
//  BookmarkCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Darwin
import Foundation

struct BookmarkCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "bookmark",
        abstract: "List, create, and delete AO3 bookmarks.",
        subcommands: [
            List.self,
            Search.self,
            Add.self,
            Edit.self,
            Delete.self,
        ],
        defaultSubcommand: List.self
    )
}

// MARK: - ao3 bookmark list

extension BookmarkCommand {
    struct List: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "list",
            abstract: "List bookmarks for a user (defaults to the logged-in user)."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "AO3 username or profile URL (omit to list your own bookmarks).")
        var user: UserTarget?

        @Flag(name: [.short, .long], help: "Ignore cached bookmark pages.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            let username: String
            if let user {
                username = user.username
            } else {
                guard AO3Client.shared.account.isLoggedIn else {
                    out.error("Pass a username or log in first with 'ao3 auth login'.")
                    throw ExitCode.failure
                }
                do {
                    username = try await AO3Client.shared.account.userLink(fallbackStrategy: strategy).value.username
                } catch {
                    out.error(error.localizedDescription)
                    out.log(String(describing: error))
                    throw ExitCode.failure
                }
            }

            let source: AO3BookmarkSource = .user(username: username)

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.bookmarks.page(from: source, page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.bookmarks.all(
                        from: source,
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
                        let idTag = out.style("[bookmark:\(item.id)]", with: .dim)
                        let title: String = switch item.target {
                        case .work(let fic): fic.displayName
                        case .series(let series): "[Series] \(series.name)"
                        case .externalWork(_, let title, _, _): "[External] \(title)"
                        case .deleted: "Deleted / Unavailable Work"
                        }
                        var badgeList: [String] = []
                        if item.isRec { badgeList.append(out.style("REC", with: .yellow, .bold)) }
                        switch item.visibility {
                        case .private: badgeList.append(out.style("PRIVATE", with: .dim))
                        case .hidden: badgeList.append(out.style("HIDDEN", with: .red))
                        case .public: break
                        }
                        let badges = badgeList.joined(separator: " ")

                        let badgePrefix = badges.isEmpty ? "" : " \(badges)"
                        out.print("\(idTag)\(badgePrefix) \(out.style(title, with: .bold))")
                        out.print("  \(out.style("Bookmarked \(item.bookmarkDate.formatted(date: .abbreviated, time: .omitted))", with: .dim))")

                        if !item.tags.isEmpty {
                            out.print("  \(out.style("Tags:", with: .dim)) \(item.tags.joined(separator: ", "))")
                        }
                        if let notes = item.notes, !notes.isEmpty {
                            let rendered = out.renderHTML(notes)
                            for line in rendered.split(separator: "\n") {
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

// MARK: - ao3 bookmark add

extension BookmarkCommand {
    struct Add: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "add",
            abstract: "Create (or update) a bookmark on a work."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Option(name: [.short, .long], help: "Bookmark notes (pass '-' to read from stdin).")
        var notes: String?

        @Option(name: [.short, .long], help: "Bookmarker tag (repeatable).")
        var tag: [String] = []

        @Option(name: [.short, .long], help: "Collection name to add bookmark to (repeatable).")
        var collection: [String] = []

        @Flag(name: .long, help: "Mark bookmark as private.")
        var `private`: Bool = false

        @Flag(name: .long, help: "Mark bookmark as a recommendation (rec).")
        var rec: Bool = false

        @Option(name: .long, help: "Pseud name to bookmark under.")
        var pseud: String?

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                let resolvedNotes: String
                if notes == "-" {
                    resolvedNotes = try out.readStdinText()
                } else {
                    resolvedNotes = notes ?? ""
                }

                let draft = AO3BookmarkDraft(
                    notes: resolvedNotes,
                    tags: tag,
                    collections: collection,
                    isPrivate: `private`,
                    isRec: rec,
                    pseudName: pseud
                )

                out.log("Saving bookmark for work \(work.id)...")
                let bookmarkID = try await AO3Client.shared.bookmarks.create(for: .work(id: work.id), draft: draft)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let workID: Int
                        let bookmarkID: Int?
                        let bookmarked: Bool
                        let isPrivate: Bool
                        let isRec: Bool
                    }
                    try out.printJSON(Payload(workID: work.id, bookmarkID: bookmarkID, bookmarked: true, isPrivate: `private`, isRec: rec))
                case .text:
                    let badge = out.style("Bookmarked", with: .green, .bold)
                    let idSuffix = bookmarkID.map { " (bookmark #\($0))" } ?? ""
                    out.print("\(badge) work \(work.id)\(idSuffix).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 bookmark delete

extension BookmarkCommand {
    struct Delete: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "delete",
            abstract: "Permanently delete a bookmark by its bookmark ID."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 bookmark ID (shown by 'ao3 bookmark list').")
        var id: Int

        @Flag(name: [.short, .long], help: "Skip interactive confirmation prompt.")
        var yes: Bool = false

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Bookmark ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            if !yes {
                guard isatty(STDIN_FILENO) != 0 else {
                    out.error("Refusing to delete bookmark \(id) without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Delete bookmark \(id)?") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                out.log("Deleting bookmark \(id)...")
                try await AO3Client.shared.bookmarks.delete(id: id)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let bookmarkID: Int
                        let deleted: Bool
                    }
                    try out.printJSON(Payload(bookmarkID: id, deleted: true))
                case .text:
                    let badge = out.style("Deleted", with: .green, .bold)
                    out.print("\(badge) bookmark \(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
