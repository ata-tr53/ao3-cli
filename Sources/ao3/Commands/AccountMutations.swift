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
                try await AO3Client.shared.account.deleteFromHistory(readingID: readingID)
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
