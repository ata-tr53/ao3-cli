//
//  TagCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

struct TagCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "tag",
        abstract: "Inspect AO3 tags and browse works tagged with them.",
        subcommands: [
            Show.self,
            Works.self,
            Feed.self,
        ],
        defaultSubcommand: Show.self
    )
}

// MARK: - ao3 tag show

extension TagCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Display canonical status, parents, synonyms, and related tags."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Tag name or AO3 tag URL.")
        var tag: TagTarget

        @Flag(name: [.short, .long], help: "Ignore cached tag details.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching tag details for '\(tag.name)'...")

            do {
                let details = try await AO3Client.shared.tags.details(
                    for: tag.name,
                    fallbackStrategy: strategy
                ).value

                switch global.format {
                case .json:
                    try out.printJSON(details)
                case .text:
                    let badge = details.isCanonical
                        ? out.style("Canonical", with: .green, .bold)
                        : out.style("Non-Canonical", with: .yellow)
                    out.print("\(out.style(details.name, with: .bold))  [\(badge)]")

                    if let category = details.category {
                        out.print("\(out.style("Category:", with: .bold)) \(category)")
                    }
                    if let merger = details.canonicalMerger {
                        out.print("\(out.style("Merged Into:", with: .bold)) \(out.style(merger, with: .cyan))")
                    }
                    if !details.parentTags.isEmpty {
                        out.print("\(out.style("Parents:", with: .bold)) \(details.parentTags.joined(separator: ", "))")
                    }
                    if !details.metaTags.isEmpty {
                        out.print("\(out.style("Metatags:", with: .bold)) \(details.metaTags.joined(separator: ", "))")
                    }
                    if !details.subTags.isEmpty {
                        out.print("\(out.style("Subtags:", with: .bold)) \(details.subTags.prefix(10).joined(separator: ", "))")
                    }
                    if !details.synonyms.isEmpty {
                        let preview = details.synonyms.prefix(10).joined(separator: ", ")
                        let extra = details.synonyms.count > 10 ? " (+\(details.synonyms.count - 10) more)" : ""
                        out.print("\(out.style("Synonyms:", with: .bold)) \(preview)\(extra)")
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

// MARK: - ao3 tag works

extension TagCommand {
    struct Works: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "works",
            abstract: "Browse works under a tag (with optional filters)."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var filterOptions: WorkFilterOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "Tag name or AO3 tag URL.")
        var tag: TagTarget

        @Flag(name: [.short, .long], help: "Ignore cached results.")
        var refresh: Bool = false

        mutating func run() async throws {
            let source: AO3WorkSource = .tag(name: tag.name, filter: filterOptions.makeFilter())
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
