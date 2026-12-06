//
//  WorkComments.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

// MARK: - ao3 work comments

extension WorkCommand {
    struct Comments: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "comments",
            abstract: "Read threaded comments on a work."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Flag(name: [.short, .long], help: "Ignore cached comments.")
        var refresh: Bool = false

        mutating func run() async throws {
            let target: AO3CommentTarget = .work(id: work.id)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.works.commentsPage(for: target, page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.works.allComments(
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
                        Self.renderThread(thread, depth: 0, to: out)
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

        private static func renderThread(_ thread: AO3ChapterCommentThread, depth: Int, to out: Output) {
            let indent = depth == 0 ? "" : String(repeating: "  ", count: depth - 1) + out.style("│ ", with: .dim)
            let comment = thread.rootComment
            let author = comment.user?.displayName ?? "Anonymous"
            let date = comment.postDate.formatted(date: .abbreviated, time: .shortened)

            if comment.isDeleted {
                out.print("\(indent)\(out.style("[\(comment.id)] (deleted comment)", with: .dim))")
            } else {
                out.print("\(indent)\(out.style("[\(comment.id)]", with: .dim)) \(out.style(author, with: .cyan, .bold))  \(out.style(date, with: .dim))")
                let body = out.renderHTML(comment.contentHTML)
                for line in body.split(separator: "\n", omittingEmptySubsequences: false) {
                    out.print("\(indent)  \(line)")
                }
            }

            if let replies = thread.replies {
                for reply in replies {
                    renderThread(reply, depth: depth + 1, to: out)
                }
            }
        }
    }
}

// MARK: - ao3 work comment (post)

extension WorkCommand {
    struct Comment: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "comment",
            abstract: "Post a comment on a work (or reply to a comment)."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Option(name: [.short, .long], help: "Comment text (pass '-' to read from stdin).")
        var body: String

        @Option(name: .long, help: "Pseud name to comment under (defaults to your AO3 username).")
        var pseud: String?

        @Option(name: .long, help: "Chapter number (1-based) to comment on (defaults to chapter 1).")
        var chapter: Int = 1

        @Option(name: .long, help: "Optional comment ID to reply to.")
        var replyTo: Int?

        mutating func validate() throws {
            if chapter < 1 {
                throw ValidationError("--chapter must be at least 1.")
            }
            if let replyTo, replyTo < 1 {
                throw ValidationError("--reply-to must be a positive comment ID.")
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

                let resolvedPseud: String
                if let pseud, !pseud.isEmpty {
                    resolvedPseud = pseud
                } else {
                    resolvedPseud = try await AO3Client.shared.account.userLink().value.username
                }

                out.log("Resolving chapter \(chapter) for work \(work.id)...")
                let links = try await AO3Client.shared.works.chaptersList(for: work.id).value
                guard chapter <= links.count else {
                    out.error("Chapter \(chapter) does not exist (work has \(links.count) chapter(s)).")
                    throw ExitCode.failure
                }

                out.log("Posting comment as \(resolvedPseud)...")
                let commentID = try await AO3Client.shared.works.postComment(
                    on: links[chapter - 1].id,
                    content: resolvedBody,
                    pseudName: resolvedPseud,
                    replyToCommentID: replyTo
                )

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let workID: Int
                        let chapter: Int
                        let commentID: Int?
                        let posted: Bool
                    }
                    try out.printJSON(Payload(workID: work.id, chapter: chapter, commentID: commentID, posted: true))
                case .text:
                    let badge = out.style("Comment posted", with: .green, .bold)
                    let idSuffix = commentID.map { " (comment #\($0))" } ?? ""
                    out.print("\(badge) on work \(work.id) (chapter \(chapter))\(idSuffix).")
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
