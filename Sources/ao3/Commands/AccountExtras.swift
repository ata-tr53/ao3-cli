//
//  AccountExtras.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

// MARK: - ao3 account stats

extension AccountCommand {
    struct Stats: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "stats",
            abstract: "Display your AO3 author statistics and per-fandom totals."
        )

        @OptionGroup var global: GlobalOptions

        @Flag(name: [.short, .long], help: "Ignore cached statistics.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching account statistics...")

            do {
                let stats = try await AO3Client.shared.account.statistics(fallbackStrategy: strategy).value

                switch global.format {
                case .json:
                    try out.printJSON(stats)
                case .text:
                    out.print(out.style("Totals", with: .bold, .underline))
                    out.print("  \(out.style("Words:", with: .bold)) \(stats.totalWordCount.formatted())")
                    out.print("  \(out.style("Hits:", with: .bold)) \(stats.totalHits.formatted())")
                    out.print("  \(out.style("Kudos:", with: .bold)) \(stats.totalKudos.formatted())")
                    out.print("  \(out.style("Bookmarks:", with: .bold)) \(stats.totalBookmarks.formatted())")
                    out.print("  \(out.style("Comment Threads:", with: .bold)) \(stats.totalCommentThreads.formatted())")
                    out.print("  \(out.style("Subscriptions:", with: .bold)) \(stats.totalSubscriptions.formatted()) (user: \(stats.userSubscriptions.formatted()))")

                    if !stats.fandoms.isEmpty {
                        out.print()
                        out.print(out.style("By Fandom", with: .bold, .underline))
                        for fandom in stats.fandoms {
                            out.print("  \(out.style(fandom.fandomName, with: .cyan, .bold))")
                            for work in fandom.works {
                                let line = "[\(work.id)] \(work.workTitle) — \(work.hits.formatted()) hits, \(work.kudos.formatted()) kudos, \(work.bookmarks.formatted()) bookmarks"
                                out.print("    \(line)")
                            }
                        }
                    }
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 account drafts

extension AccountCommand {
    struct Drafts: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "drafts",
            abstract: "List your unpublished AO3 work drafts."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: [.short, .long], help: "Ignore cached drafts.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.account.draftsPage(page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.account.allDrafts(
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { drafts, pageInfo, out in
                    out.printWorkPreviews(drafts, pageInfo: pageInfo)
                }
            )
        }
    }
}

// MARK: - ao3 account favorites

extension AccountCommand {
    struct Favorites: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "favorites",
            abstract: "List your AO3 favorite tags."
        )

        @OptionGroup var global: GlobalOptions

        @Flag(name: [.short, .long], help: "Ignore cached favorite tags.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching favorite tags...")

            do {
                let tags = try await AO3Client.shared.account.favoriteTags(fallbackStrategy: strategy).value

                switch global.format {
                case .json:
                    try out.printJSON(tags)
                case .text:
                    guard !tags.isEmpty else {
                        out.print(out.style("No favorite tags saved.", with: .dim))
                        return
                    }
                    for tag in tags {
                        out.print("• \(out.style(tag.name, with: .bold))")
                    }
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 account muted & blocked

extension AccountCommand {
    struct Muted: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "muted",
            abstract: "List users you have muted."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: [.short, .long], help: "Ignore cached list.")
        var refresh: Bool = false

        mutating func run() async throws {
            try await AccountCommand.runModerationList(.muted, global: global, pagination: pagination, refresh: refresh)
        }
    }

    struct Blocked: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "blocked",
            abstract: "List users you have blocked."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: [.short, .long], help: "Ignore cached list.")
        var refresh: Bool = false

        mutating func run() async throws {
            try await AccountCommand.runModerationList(.blocked, global: global, pagination: pagination, refresh: refresh)
        }
    }

    private static func runModerationList(
        _ type: AO3ModerationListType,
        global: GlobalOptions,
        pagination: PaginationOptions,
        refresh: Bool
    ) async throws {
        let out = Output(options: global)
        guard AO3Client.shared.account.isLoggedIn else {
            out.error("Not logged in. Run 'ao3 auth login' first.")
            throw ExitCode.failure
        }
        let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
        let label = type == .muted ? "muted" : "blocked"

        try await PaginationRunner.run(
            global: global,
            pagination: pagination,
            fetchPage: { page in
                try await AO3Client.shared.account.moderationListPage(type, page: page, fallbackStrategy: strategy)
            },
            fetchAll: { maxPages, progress in
                try await AO3Client.shared.account.allModerationList(
                    type,
                    maxPages: maxPages,
                    fallbackStrategy: strategy,
                    progressHandler: progress
                )
            },
            renderText: { users, pageInfo, out in
                guard !users.isEmpty else {
                    out.print(out.style("No \(label) users.", with: .dim))
                    return
                }
                for entry in users {
                    let recordID = (type == .muted ? entry.unmuteActionID : entry.unblockActionID)
                    let idPrefix = recordID.map { out.style("[\($0)] ", with: .dim) } ?? ""
                    out.print("• \(idPrefix)\(out.style(entry.authorLink.displayedName, with: .bold))")
                }
                out.print()
                if let pageInfo {
                    out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(users.count) user(s) shown", with: .dim))
                } else {
                    out.print(out.style("\(users.count) user(s) total", with: .dim))
                }
            }
        )
    }
}
