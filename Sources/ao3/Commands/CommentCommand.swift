//
//  CommentCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 12.12.2026.
//

import AO3Kit
import ArgumentParser
import Darwin
import Foundation

enum CLICommentModerationAction: String, ExpressibleByArgument, CaseIterable, Sendable {
    case approve
    case reject
    case review
    case freeze
    case unfreeze
    case hide
    case unhide

    var ao3Value: AO3CommentModerationAction {
        switch self {
        case .approve: return .approve
        case .reject: return .reject
        case .review: return .review
        case .freeze: return .freeze
        case .unfreeze: return .unfreeze
        case .hide: return .hide
        case .unhide: return .unhide
        }
    }
}

struct CommentCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "comment",
        abstract: "Inspect, reply to, edit, delete, and moderate AO3 comment threads.",
        subcommands: [
            Show.self,
            Reply.self,
            Edit.self,
            Delete.self,
            Moderate.self,
        ],
        defaultSubcommand: Show.self
    )
}

// MARK: - ao3 comment show

extension CommentCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Fetch and display a single comment thread by its numeric ID."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 comment ID.")
        var id: Int

        @Flag(name: [.short, .long], help: "Ignore cached comment thread.")
        var refresh: Bool = false

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Comment ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching comment thread #\(id)...")

            do {
                let thread = try await AO3Client.shared.comments.thread(id: id, fallbackStrategy: strategy).value
                switch global.format {
                case .json:
                    try out.printJSON(thread)
                case .text:
                    out.printCommentThread(thread)
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 comment reply

extension CommentCommand {
    struct Reply: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "reply",
            abstract: "Reply directly to a comment thread by its numeric ID."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 comment ID to reply to.")
        var id: Int

        @Option(name: [.short, .long], help: "Reply text (pass '-' to read from stdin).")
        var body: String

        @Option(name: .long, help: "Pseud name to reply under (defaults to your default AO3 pseud).")
        var pseud: String?

        @Option(name: .long, help: "Guest display name (requires --guest-email).")
        var guestName: String?

        @Option(name: .long, help: "Guest email address (requires --guest-name).")
        var guestEmail: String?

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Comment ID must be a positive integer.")
            }
            if (guestName != nil) != (guestEmail != nil) {
                throw ValidationError("--guest-name and --guest-email must be provided together.")
            }
            if guestName != nil && pseud != nil {
                throw ValidationError("--pseud cannot be combined with guest comment flags.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            let isGuest = guestName != nil

            if isGuest {
                if AO3Client.shared.account.isLoggedIn {
                    out.error("Cannot post a guest reply while logged in. Run 'ao3 auth logout --local' first or omit guest flags.")
                    throw ExitCode.failure
                }
            } else if !AO3Client.shared.account.isLoggedIn {
                out.error("Not logged in. Run 'ao3 auth login' first, or pass --guest-name and --guest-email.")
                throw ExitCode.failure
            }

            do {
                let resolvedBody = body == "-" ? try out.readStdinText() : body
                guard !resolvedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    out.error("Reply body cannot be empty.")
                    throw ExitCode.validationFailure
                }

                let author: AO3CommentAuthor
                if let guestName, let guestEmail {
                    author = .guest(name: guestName, email: guestEmail)
                } else if let pseud, !pseud.isEmpty {
                    author = .pseud(name: pseud)
                } else {
                    author = .defaultPseud
                }

                out.log("Replying to comment #\(id)...")
                let createdID = try await AO3Client.shared.comments.post(
                    on: .comment(id: id),
                    content: resolvedBody,
                    as: author
                )

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let parentCommentID: Int
                        let commentID: Int?
                        let posted: Bool
                    }
                    try out.printJSON(Payload(parentCommentID: id, commentID: createdID, posted: true))
                case .text:
                    let badge = out.style("Reply posted", with: .green, .bold)
                    let idSuffix = createdID.map { " (comment #\($0))" } ?? ""
                    out.print("\(badge) to comment #\(id)\(idSuffix).")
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
}

// MARK: - ao3 comment edit / delete / moderate

extension CommentCommand {
    struct Edit: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "edit",
            abstract: "Edit the body of one of your existing comments."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 comment ID.")
        var id: Int

        @Option(name: [.short, .long], help: "Updated comment text (pass '-' to read from stdin).")
        var body: String

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Comment ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                let resolvedBody = body == "-" ? try out.readStdinText() : body
                guard !resolvedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    out.error("Comment body cannot be empty.")
                    throw ExitCode.validationFailure
                }

                out.log("Editing comment #\(id)...")
                try await AO3Client.shared.comments.edit(id: id, content: resolvedBody)

                switch global.format {
                case .json:
                    struct Payload: Encodable { let commentID: Int; let updated: Bool }
                    try out.printJSON(Payload(commentID: id, updated: true))
                case .text:
                    out.print("\(out.style("Updated", with: .green, .bold)) comment #\(id).")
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

    struct Delete: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "delete",
            abstract: "Permanently delete a comment by its numeric ID."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 comment ID.")
        var id: Int

        @Flag(name: [.short, .long], help: "Skip interactive confirmation prompt.")
        var yes: Bool = false

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Comment ID must be a positive integer.")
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
                    out.error("Refusing to delete comment #\(id) without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Permanently delete comment #\(id)?") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                out.log("Deleting comment #\(id)...")
                try await AO3Client.shared.comments.delete(id: id)

                switch global.format {
                case .json:
                    struct Payload: Encodable { let commentID: Int; let deleted: Bool }
                    try out.printJSON(Payload(commentID: id, deleted: true))
                case .text:
                    out.print("\(out.style("Deleted", with: .green, .bold)) comment #\(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct Moderate: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "moderate",
            abstract: "Apply a moderation action (approve, reject, review, freeze, unfreeze, hide, unhide) to a comment."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 comment ID.")
        var id: Int

        @Option(name: [.short, .long], help: "Moderation action (approve, reject, review, freeze, unfreeze, hide, unhide).")
        var action: CLICommentModerationAction

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Comment ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                out.log("Applying '\(action.rawValue)' to comment #\(id)...")
                try await AO3Client.shared.comments.moderate(id: id, action: action.ao3Value)

                switch global.format {
                case .json:
                    struct Payload: Encodable { let commentID: Int; let action: String }
                    try out.printJSON(Payload(commentID: id, action: action.rawValue))
                case .text:
                    out.print("\(out.style("Moderated", with: .green, .bold)) comment #\(id) (\(action.rawValue)).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
