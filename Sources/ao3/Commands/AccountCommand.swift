//
//  AccountCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

enum CLISubscriptionFilter: String, ExpressibleByArgument, CaseIterable, Sendable {
    case works
    case series
    case users

    var ao3Value: AO3SubscriptionFilter {
        switch self {
        case .works: return .works
        case .series: return .series
        case .users: return .users
        }
    }
}

struct AccountCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "account",
        abstract: "Access your authenticated AO3 inbox, history, marked for later, subscriptions, and moderation lists.",
        subcommands: [
            Inbox.self,
            InboxManage.self,
            History.self,
            HistoryDelete.self,
            HistoryClear.self,
            Later.self,
            Subscriptions.self,
            Subscribe.self,
            Unsubscribe.self,
            Stats.self,
            Drafts.self,
            Favorites.self,
            FavoriteAdd.self,
            FavoriteRemove.self,
            Muted.self,
            Mute.self,
            Unmute.self,
            Blocked.self,
            Block.self,
            Unblock.self,
        ]
    )

    /// Fails fast with a helpful message before making network calls when no session exists.
    fileprivate static func requireLogin(out: Output) throws {
        guard AO3Client.shared.account.isLoggedIn else {
            out.error("Not logged in. Run 'ao3 auth login' first.")
            throw ExitCode.failure
        }
    }
}

// MARK: - ao3 account inbox

extension AccountCommand {
    struct Inbox: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "inbox",
            abstract: "List comments in your AO3 inbox."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: [.short, .long], help: "Ignore cached inbox pages.")
        var refresh: Bool = false

        mutating func run() async throws {
            try AccountCommand.requireLogin(out: Output(options: global))
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.account.inboxPage(page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.account.allInbox(
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { items, pageInfo, out in
                    guard !items.isEmpty else {
                        out.print(out.style("Your inbox is empty.", with: .dim))
                        return
                    }
                    for (index, item) in items.enumerated() {
                        if index > 0 { out.print() }
                        let badge = item.isRead
                            ? out.style("READ", with: .dim)
                            : out.style("UNREAD", with: .yellow, .bold)
                        let replied = item.isRepliedTo ? " " + out.style("[replied]", with: .green) : ""
                        let header = "[\(item.id)] \(badge)\(replied) \(out.style(item.user.displayName, with: .cyan)) on \(out.style(item.commentLocation.workTitle, with: .bold)) (\(out.style(item.relativeDate, with: .dim)))"
                        out.print(header)
                        out.printHTML(item.contentHTML)
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(items.count) notification(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(items.count) notification(s) total", with: .dim))
                    }
                }
            )
        }
    }
}

// MARK: - ao3 account history

extension AccountCommand {
    struct History: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "history",
            abstract: "List works in your AO3 reading history."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: [.short, .long], help: "Ignore cached history pages.")
        var refresh: Bool = false

        mutating func run() async throws {
            try AccountCommand.requireLogin(out: Output(options: global))
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.account.historyPage(
                        showMarkedForLater: false,
                        page: page,
                        fallbackStrategy: strategy
                    )
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.account.allHistory(
                        showMarkedForLater: false,
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { items, pageInfo, out in
                    out.printWorkPreviews(items.map(\.preview), pageInfo: pageInfo)
                }
            )
        }
    }
}

// MARK: - ao3 account later

extension AccountCommand {
    struct Later: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "later",
            abstract: "List works you have Marked for Later."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: [.short, .long], help: "Ignore cached Marked for Later pages.")
        var refresh: Bool = false

        mutating func run() async throws {
            try AccountCommand.requireLogin(out: Output(options: global))
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.account.historyPage(
                        showMarkedForLater: true,
                        page: page,
                        fallbackStrategy: strategy
                    )
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.account.allHistory(
                        showMarkedForLater: true,
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { items, pageInfo, out in
                    out.printWorkPreviews(items.map(\.preview), pageInfo: pageInfo)
                }
            )
        }
    }
}

// MARK: - ao3 account subscriptions

extension AccountCommand {
    struct Subscriptions: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "subscriptions",
            abstract: "List your AO3 user, work, and series subscriptions."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Option(name: [.customShort("t"), .long], help: "Filter by subscription type (works, series, or users).")
        var type: CLISubscriptionFilter?

        @Flag(name: [.short, .long], help: "Ignore cached subscriptions.")
        var refresh: Bool = false

        mutating func run() async throws {
            try AccountCommand.requireLogin(out: Output(options: global))
            let filter = type?.ao3Value
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.account.subscriptionsPage(
                        filter: filter,
                        page: page,
                        fallbackStrategy: strategy
                    )
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.account.allSubscriptions(
                        filter: filter,
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { items, pageInfo, out in
                    guard !items.isEmpty else {
                        out.print(out.style("No subscriptions found.", with: .dim))
                        return
                    }
                    for sub in items {
                        let idTag = out.style("[\(sub.id)]", with: .dim)
                        let typeLabel = out.style("[\(String(localized: sub.type.typeName))]", with: .cyan)
                        out.print("\(idTag) \(typeLabel) \(out.style(sub.name, with: .bold))")
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(items.count) subscription(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(items.count) subscription(s) total", with: .dim))
                    }
                }
            )
        }
    }
}
