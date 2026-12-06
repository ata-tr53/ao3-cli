//
//  UserCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

struct UserCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "user",
        abstract: "Inspect AO3 user profiles, works, and series.",
        subcommands: [
            Show.self,
            Works.self,
            Series.self,
            Avatar.self,
        ],
        defaultSubcommand: Show.self
    )
}

// MARK: - ao3 user show

extension UserCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Display a user's public profile, pseuds, stats, and bio."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "AO3 username or profile URL.")
        var user: UserTarget

        @Flag(name: [.short, .long], help: "Ignore cached profile data.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching profile for \(user.username)...")

            do {
                let profile = try await AO3Client.shared.users.profile(
                    for: user.username,
                    fallbackStrategy: strategy
                ).value

                switch global.format {
                case .json:
                    try out.printJSON(profile)
                case .text:
                    out.print(out.style(profile.username, with: .bold))
                    out.print(out.style("Joined \(profile.joinDate.formatted(date: .abbreviated, time: .omitted))", with: .dim))

                    if !profile.pseuds.isEmpty {
                        out.print("\(out.style("Pseuds:", with: .bold)) \(profile.pseuds.joined(separator: ", "))")
                    }

                    let stats = [
                        "Works: \(profile.workCount)",
                        "Series: \(profile.seriesCount)",
                        "Bookmarks: \(profile.bookmarkCount)",
                        "Collections: \(profile.collectionCount)",
                        "Gifts: \(profile.giftsCount)",
                    ].joined(separator: "  •  ")
                    out.print(out.style(stats, with: .dim))

                    if let bio = profile.biography, !bio.isEmpty {
                        out.print()
                        out.print(out.style("Bio", with: .bold, .underline))
                        out.printHTML(bio)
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

// MARK: - ao3 user works

extension UserCommand {
    struct Works: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "works",
            abstract: "List works published by a user (with optional filters)."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var filterOptions: WorkFilterOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "AO3 username or profile URL.")
        var user: UserTarget

        @Option(name: .long, help: "Filter to a specific pseud.")
        var pseud: String?

        @Flag(name: [.short, .long], help: "Ignore cached results.")
        var refresh: Bool = false

        mutating func run() async throws {
            let filter = filterOptions.makeFilter()
            let source: AO3WorkSource = if let pseud {
                .pseudWorks(username: user.username, pseud: pseud, filter: filter)
            } else {
                .userWorks(username: user.username, filter: filter)
            }
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.works.page(from: source, page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.works.all(
                        from: source,
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { works, pageInfo, out in
                    out.printWorkPreviews(works, pageInfo: pageInfo)
                }
            )
        }
    }
}

// MARK: - ao3 user series

extension UserCommand {
    struct Series: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "series",
            abstract: "List series created by a user."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "AO3 username or profile URL.")
        var user: UserTarget

        @Flag(name: [.short, .long], help: "Ignore cached results.")
        var refresh: Bool = false

        mutating func run() async throws {
            let username = user.username
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.users.seriesPage(for: username, page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.users.allSeries(
                        for: username,
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { seriesList, pageInfo, out in
                    guard !seriesList.isEmpty else {
                        out.print(out.style("No series found.", with: .dim))
                        return
                    }
                    for (index, item) in seriesList.enumerated() {
                        if index > 0 { out.print() }
                        let idTag = out.style("[\(item.id)]", with: .dim)
                        let status = String(localized: item.status.displayName)
                        out.print("\(idTag) \(out.style(item.name, with: .bold))")
                        out.print("  \(out.style("\(item.ficCount) works  •  \(item.wordCount.formatted()) words  •  \(status)", with: .dim))")
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(seriesList.count) series shown", with: .dim))
                    } else {
                        out.print(out.style("\(seriesList.count) series total", with: .dim))
                    }
                }
            )
        }
    }
}
