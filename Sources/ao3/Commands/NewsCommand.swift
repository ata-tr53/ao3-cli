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
        abstract: "Read AO3 Admin Posts (news and announcements).",
        subcommands: [
            List.self,
            Show.self,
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
