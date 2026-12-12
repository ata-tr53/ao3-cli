//
//  NewsCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

struct NewsCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "news",
        abstract: "Read and interact with AO3 Admin Posts (news and announcements).",
        subcommands: [
            List.self,
            Show.self,
            Kudos.self,
            KudosList.self,
            Comments.self,
            Comment.self,
        ],
        defaultSubcommand: List.self
    )
}

// MARK: - ao3 news list

extension NewsCommand {
    struct List: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "list",
            abstract: "List recent AO3 Admin Posts."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: [.short, .long], help: "Ignore cached admin posts.")
        var refresh: Bool = false

        mutating func run() async throws {
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.news.page(page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.news.all(
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { posts, pageInfo, out in
                    guard !posts.isEmpty else {
                        out.print(out.style("No admin posts found.", with: .dim))
                        return
                    }
                    for (index, post) in posts.enumerated() {
                        if index > 0 { out.print() }
                        let idTag = out.style("[\(post.id)]", with: .dim)
                        let date = post.publishDate.formatted(date: .abbreviated, time: .omitted)
                        out.print("\(idTag) \(out.style(post.title, with: .bold))")
                        out.print("  \(out.style(date, with: .dim))")
                        if !post.tags.isEmpty {
                            out.print("  \(out.style("Tags:", with: .dim)) \(post.tags.joined(separator: ", "))")
                        }
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(posts.count) post(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(posts.count) post(s) total", with: .dim))
                    }
                }
            )
        }
    }
}

// MARK: - ao3 news show

extension NewsCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Read a single AO3 Admin Post by its numeric ID."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 admin post ID (shown by 'ao3 news list').")
        var id: Int

        @Flag(name: [.short, .long], help: "Ignore cached post.")
        var refresh: Bool = false

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Admin post ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching admin post \(id)...")

            do {
                let post = try await AO3Client.shared.news.post(id: id, fallbackStrategy: strategy).value

                switch global.format {
                case .json:
                    try out.printJSON(post)
                case .text:
                    out.print(out.style(post.title, with: .bold))
                    out.print(out.style(post.publishDate.formatted(date: .abbreviated, time: .shortened), with: .dim))
                    if !post.tags.isEmpty {
                        out.print("\(out.style("Tags:", with: .dim)) \(post.tags.joined(separator: ", "))")
                    }
                    out.print()
                    out.printHTML(post.contentHTML)
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 news kudos / kudos-list

extension NewsCommand {
    struct Kudos: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "kudos",
            abstract: "Leave kudos on an AO3 Admin Post."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 admin post ID.")
        var id: Int

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Admin post ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            out.log("Leaving kudos on admin post \(id)...")

            do {
                let result = try await AO3Client.shared.kudos.leave(on: .adminPost(id: id))
                let alreadyLeft = (result == .alreadyLeft)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let adminPostID: Int
                        let kudosLeft: Bool
                        let alreadyLeft: Bool
                    }
                    try out.printJSON(Payload(adminPostID: id, kudosLeft: !alreadyLeft, alreadyLeft: alreadyLeft))
                case .text:
                    if alreadyLeft {
                        out.print(out.style("You have already left kudos on admin post #\(id).", with: .dim))
                    } else {
                        out.print("\(out.style("Kudos left", with: .green, .bold)) on admin post #\(id).")
                    }
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct KudosList: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "kudos-list",
            abstract: "List registered users and guest kudos count for an AO3 Admin Post."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 admin post ID.")
        var id: Int

        @Flag(name: [.short, .long], help: "Ignore cached kudos list.")
        var refresh: Bool = false

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Admin post ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching kudos list for admin post \(id)...")

            do {
                let kudos = try await AO3Client.shared.kudos.list(for: .adminPost(id: id), fallbackStrategy: strategy).value

                switch global.format {
                case .json:
                    try out.printJSON(kudos)
                case .text:
                    out.print("\(out.style("Registered:", with: .bold)) \(kudos.users.count)  •  \(out.style("Guests:", with: .bold)) \(kudos.guestCount)  •  \(out.style("Total:", with: .bold)) \(kudos.totalDisplayed)")
                    if !kudos.users.isEmpty {
                        out.print()
                        out.print(kudos.users.map(\.displayedName).joined(separator: ", "))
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

// MARK: - ao3 news comments / comment

extension NewsCommand {
    struct Comments: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "comments",
            abstract: "Read threaded comments on an AO3 Admin Post."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "Numeric AO3 admin post ID.")
        var id: Int

        @Flag(name: [.short, .long], help: "Ignore cached comments.")
        var refresh: Bool = false

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Admin post ID must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let target: AO3CommentTarget = .adminPost(id: id)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.comments.page(for: target, page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.comments.all(
                        for: target,
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { threads, pageInfo, out in
                    guard !threads.isEmpty else {
                        out.print(out.style("No comments found.", with: .dim))
                        return
                    }
                    for (index, thread) in threads.enumerated() {
                        if index > 0 { out.print() }
                        out.printCommentThread(thread)
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(threads.totalCommentsCount) comment(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(threads.totalCommentsCount) comment(s) total", with: .dim))
                    }
                }
            )
        }
    }

    struct Comment: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "comment",
            abstract: "Post a comment on an AO3 Admin Post as a signed-in user or guest."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 admin post ID.")
        var id: Int

        @Option(name: [.short, .long], help: "Comment text (pass '-' to read from stdin).")
        var body: String

        @Option(name: .long, help: "Pseud name to comment under (defaults to your default AO3 pseud).")
        var pseud: String?

        @Option(name: .long, help: "Guest display name (requires --guest-email).")
        var guestName: String?

        @Option(name: .long, help: "Guest email address (requires --guest-name).")
        var guestEmail: String?

        mutating func validate() throws {
            if id < 1 {
                throw ValidationError("Admin post ID must be a positive integer.")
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
                    out.error("Cannot post a guest comment while logged in. Run 'ao3 auth logout --local' first or omit guest flags.")
                    throw ExitCode.failure
                }
            } else if !AO3Client.shared.account.isLoggedIn {
                out.error("Not logged in. Run 'ao3 auth login' first, or pass --guest-name and --guest-email.")
                throw ExitCode.failure
            }

            do {
                let resolvedBody = body == "-" ? try out.readStdinText() : body
                guard !resolvedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    out.error("Comment body cannot be empty.")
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

                out.log("Posting comment on admin post \(id)...")
                let commentID = try await AO3Client.shared.comments.post(
                    on: .adminPost(id: id),
                    content: resolvedBody,
                    as: author
                )

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let adminPostID: Int
                        let commentID: Int?
                        let posted: Bool
                    }
                    try out.printJSON(Payload(adminPostID: id, commentID: commentID, posted: true))
                case .text:
                    let badge = out.style("Comment posted", with: .green, .bold)
                    let idSuffix = commentID.map { " (comment #\($0))" } ?? ""
                    out.print("\(badge) on admin post #\(id)\(idSuffix).")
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
