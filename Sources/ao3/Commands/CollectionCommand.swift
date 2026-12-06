//
//  CollectionCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

struct CollectionCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "collection",
        abstract: "Inspect AO3 collections, their works, and open challenges.",
        subcommands: [
            Show.self,
            Works.self,
            Challenges.self,
        ],
        defaultSubcommand: Show.self
    )
}

// MARK: - ao3 collection show

extension CollectionCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Display a collection's profile, flags, stats, and summary."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Collection short name or AO3 collection URL.")
        var collection: CollectionTarget

        @Flag(name: [.short, .long], help: "Ignore cached collection profile.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching collection '\(collection.name)'...")

            do {
                let profile = try await AO3Client.shared.collections.profile(
                    for: collection.name,
                    fallbackStrategy: strategy
                ).value

                switch global.format {
                case .json:
                    try out.printJSON(profile)
                case .text:
                    out.print("\(out.style(profile.displayName, with: .bold))  \(out.style("(\(profile.id))", with: .dim))")

                    var flags: [String] = []
                    flags.append(profile.isOpen ? out.style("Open", with: .green) : out.style("Closed", with: .red))
                    if profile.isModerated { flags.append(out.style("Moderated", with: .yellow)) }
                    if profile.isUnrevealed { flags.append(out.style("Unrevealed", with: .dim)) }
                    if profile.isAnonymous { flags.append(out.style("Anonymous", with: .dim)) }
                    if let challenge = profile.challengeType {
                        flags.append(out.style(challenge.rawValue, with: .cyan))
                    }
                    out.print(flags.joined(separator: "  •  "))

                    if !profile.maintainers.isEmpty {
                        let names = profile.maintainers.map(\.displayedName).joined(separator: ", ")
                        out.print("\(out.style("Maintainers:", with: .bold)) \(names)")
                    }

                    let stats = [
                        "Works: \(profile.workCount.formatted())",
                        "Bookmarks: \(profile.bookmarkCount.formatted())",
                        "Fandoms: \(profile.fandomCount.formatted())",
                        "Subcollections: \(profile.subCollectionCount.formatted())",
                    ].joined(separator: "  •  ")
                    out.print(out.style(stats, with: .dim))

                    if let summary = profile.summaryHTML, !summary.isEmpty {
                        out.print()
                        out.print(out.style("Summary", with: .bold, .underline))
                        out.printHTML(summary)
                    }
                    if let rules = profile.rulesHTML, !rules.isEmpty {
                        out.print()
                        out.print(out.style("Rules", with: .bold, .underline))
                        out.printHTML(rules)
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

// MARK: - ao3 collection works

extension CollectionCommand {
    struct Works: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "works",
            abstract: "List works inside a collection (with optional filters)."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var filterOptions: WorkFilterOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "Collection short name or AO3 collection URL.")
        var collection: CollectionTarget

        @Flag(name: [.short, .long], help: "Ignore cached results.")
        var refresh: Bool = false

        mutating func run() async throws {
            let source: AO3WorkSource = .collection(id: collection.name, filter: filterOptions.makeFilter())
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

// MARK: - ao3 collection challenges

extension CollectionCommand {
    struct Challenges: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "challenges",
            abstract: "Browse open AO3 challenges."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: [.short, .long], help: "Ignore cached results.")
        var refresh: Bool = false

        mutating func run() async throws {
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    try await AO3Client.shared.collections.openChallengesPage(page: page, fallbackStrategy: strategy)
                },
                fetchAll: { maxPages, progress in
                    try await AO3Client.shared.collections.allOpenChallenges(
                        maxPages: maxPages,
                        fallbackStrategy: strategy,
                        progressHandler: progress
                    )
                },
                renderText: { items, pageInfo, out in
                    guard !items.isEmpty else {
                        out.print(out.style("No open challenges found.", with: .dim))
                        return
                    }
                    for (index, item) in items.enumerated() {
                        if index > 0 { out.print() }
                        out.print("\(out.style("[\(item.id)]", with: .dim)) \(out.style(item.displayName, with: .bold))")
                        out.print("  \(out.style("\(item.workCount) works  •  \(item.bookmarkCount) bookmarks", with: .dim))")
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(items.count) challenge(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(items.count) challenge(s) total", with: .dim))
                    }
                }
            )
        }
    }
}
