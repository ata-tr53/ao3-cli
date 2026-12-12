//
//  AccountMutations.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 2.12.2026.
//

import AO3Kit
import ArgumentParser
import Darwin
import Foundation

enum CLIInboxAction: String, ExpressibleByArgument, CaseIterable, Sendable {
    case read
    case unread
    case delete

    var ao3Value: AO3InboxAction {
        switch self {
        case .read: return .markRead
        case .unread: return .markUnread
        case .delete: return .delete
        }
    }
}

// MARK: - ao3 account inbox-manage

extension AccountCommand {
    struct InboxManage: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "inbox-manage",
            abstract: "Mark inbox comments as read/unread or delete them from your inbox."
        )

        @OptionGroup var global: GlobalOptions

        @Option(name: [.short, .long], help: "Action to perform (read, unread, delete).")
        var action: CLIInboxAction

        @Argument(help: "One or more numeric inbox comment IDs (shown by 'ao3 account inbox').")
        var ids: [Int]

        @Flag(name: [.short, .long], help: "Skip confirmation when deleting inbox items.")
        var yes: Bool = false

        mutating func validate() throws {
            guard !ids.isEmpty else {
                throw ValidationError("Provide at least one inbox comment ID.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            if action == .delete, !yes {
                guard isatty(STDIN_FILENO) != 0 else {
                    out.error("Refusing to delete inbox item(s) without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Delete \(ids.count) item(s) from your inbox?") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                try await AO3Client.shared.account.manageInbox(commentIDs: ids, action: action.ao3Value)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let action: String; let ids: [Int] }
                    try out.printJSON(Payload(action: action.rawValue, ids: ids))
                case .text:
                    out.print("\(out.style("Updated", with: .green, .bold)) \(ids.count) inbox item(s) (\(action.rawValue)).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 account favorite-add / favorite-remove

extension AccountCommand {
    struct FavoriteAdd: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "favorite-add",
            abstract: "Add a canonical tag to your favorite tags."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Tag name or AO3 tag URL.")
        var tag: TagTarget

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.addFavoriteTag(named: tag.name)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let tag: String; let favorited: Bool }
                    try out.printJSON(Payload(tag: tag.name, favorited: true))
                case .text:
                    out.print("\(out.style("Favorited", with: .green, .bold)) tag '\(tag.name)'.")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct FavoriteRemove: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "favorite-remove",
            abstract: "Remove a tag from your favorite tags."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Tag name or AO3 tag URL.")
        var tag: TagTarget

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.removeFavoriteTag(named: tag.name)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let tag: String; let favorited: Bool }
                    try out.printJSON(Payload(tag: tag.name, favorited: false))
                case .text:
                    out.print("\(out.style("Removed", with: .green, .bold)) favorite tag '\(tag.name)'.")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 account history-delete / history-clear

extension AccountCommand {
    struct HistoryDelete: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "history-delete",
            abstract: "Remove a single entry from your reading history by reading ID."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 reading history entry ID.")
        var readingID: Int

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.deleteFromHistory(id: readingID)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let readingID: Int; let deleted: Bool }
                    try out.printJSON(Payload(readingID: readingID, deleted: true))
                case .text:
                    out.print("\(out.style("Removed", with: .green, .bold)) reading history entry #\(readingID).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct HistoryClear: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "history-clear",
            abstract: "Permanently clear your entire AO3 reading history."
        )

        @OptionGroup var global: GlobalOptions

        @Flag(name: [.short, .long], help: "Skip interactive confirmation prompt.")
        var yes: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            if !yes {
                guard isatty(STDIN_FILENO) != 0 else {
                    out.error("Refusing to clear reading history without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Permanently clear your entire AO3 reading history?") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                try await AO3Client.shared.account.clearHistory()
                switch global.format {
                case .json:
                    struct Payload: Encodable { let cleared: Bool }
                    try out.printJSON(Payload(cleared: true))
                case .text:
                    out.print("\(out.style("Cleared", with: .green, .bold)) AO3 reading history.")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 account subscribe / unsubscribe

extension AccountCommand {
    struct Subscribe: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "subscribe",
            abstract: "Subscribe to a work, series, or user."
        )

        @OptionGroup var global: GlobalOptions

        @Option(name: .long, help: "Numeric AO3 work ID or work URL to subscribe to.")
        var work: WorkTarget?

        @Option(name: .long, help: "Numeric AO3 series ID or series URL to subscribe to.")
        var series: SeriesTarget?

        @Option(name: .long, help: "AO3 username or profile URL to subscribe to.")
        var user: UserTarget?

        mutating func validate() throws {
            let count = [work != nil, series != nil, user != nil].filter { $0 }.count
            guard count == 1 else {
                throw ValidationError("Provide exactly one of --work, --series, or --user.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                let target: AO3SubscriptionTarget
                let label: String
                if let work {
                    target = .work(id: work.id)
                    label = "work #\(work.id)"
                } else if let series {
                    target = .series(id: series.id)
                    label = "series #\(series.id)"
                } else if let user {
                    out.log("Resolving user ID for \(user.username)...")
                    let profile = try await AO3Client.shared.users.profile(for: user.username).value
                    target = .user(profile)
                    label = "user '\(user.username)'"
                } else {
                    throw ExitCode.validationFailure
                }

                try await AO3Client.shared.account.addSubscription(for: target)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let target: String; let subscribed: Bool }
                    try out.printJSON(Payload(target: label, subscribed: true))
                case .text:
                    out.print("\(out.style("Subscribed", with: .green, .bold)) to \(label).")
                }
            } catch let exitCode as ExitCode {
                throw exitCode
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct Unsubscribe: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "unsubscribe",
            abstract: "Delete a subscription by its record ID (shown by 'ao3 account subscriptions')."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 subscription record ID.")
        var id: Int

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Subscription ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.deleteSubscription(id: id)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let subscriptionID: Int; let unsubscribed: Bool }
                    try out.printJSON(Payload(subscriptionID: id, unsubscribed: true))
                case .text:
                    out.print("\(out.style("Unsubscribed", with: .green, .bold)) subscription #\(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 account mute / unmute / block / unblock

extension AccountCommand {
    struct Mute: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "mute",
            abstract: "Mute an AO3 user by username or profile URL."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "AO3 username or profile URL.")
        var user: UserTarget

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.mute(username: user.username)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let username: String; let muted: Bool }
                    try out.printJSON(Payload(username: user.username, muted: true))
                case .text:
                    out.print("\(out.style("Muted", with: .green, .bold)) user '\(user.username)'.")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct Unmute: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "unmute",
            abstract: "Unmute a user by their mute record ID (shown by 'ao3 account muted')."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric mute record ID.")
        var id: Int

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Mute record ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.unmute(id: id)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let muteID: Int; let unmuted: Bool }
                    try out.printJSON(Payload(muteID: id, unmuted: true))
                case .text:
                    out.print("\(out.style("Unmuted", with: .green, .bold)) record #\(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct Block: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "block",
            abstract: "Block an AO3 user by username or profile URL."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "AO3 username or profile URL.")
        var user: UserTarget

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.block(username: user.username)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let username: String; let blocked: Bool }
                    try out.printJSON(Payload(username: user.username, blocked: true))
                case .text:
                    out.print("\(out.style("Blocked", with: .green, .bold)) user '\(user.username)'.")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct Unblock: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "unblock",
            abstract: "Unblock a user by their block record ID (shown by 'ao3 account blocked')."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric block record ID.")
        var id: Int

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Block record ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.unblock(id: id)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let blockID: Int; let unblocked: Bool }
                    try out.printJSON(Payload(blockID: id, unblocked: true))
                case .text:
                    out.print("\(out.style("Unblocked", with: .green, .bold)) record #\(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
