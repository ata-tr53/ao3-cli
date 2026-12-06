//
//  BrowseCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

struct BrowseCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "browse",
        abstract: "Browse AO3 languages, media categories, and fandom directories.",
        subcommands: [
            Languages.self,
            Media.self,
            Fandoms.self,
        ]
    )
}

// MARK: - ao3 browse languages

extension BrowseCommand {
    struct Languages: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "languages",
            abstract: "List supported AO3 languages and their IDs (for --language filters)."
        )

        @OptionGroup var global: GlobalOptions

        @Flag(name: [.short, .long], help: "Ignore cached language list.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching AO3 languages...")

            do {
                let languages = try await AO3Client.shared.browse.languages(fallbackStrategy: strategy).value

                switch global.format {
                case .json:
                    try out.printJSON(languages)
                case .text:
                    for lang in languages {
                        let id = out.style("[\(lang.id)]", with: .cyan)
                        let count = out.style("(\(lang.workCount.formatted()) works)", with: .dim)
                        out.print("\(id) \(out.style(lang.name, with: .bold)) \(count)")
                    }
                    out.print()
                    out.print(out.style("\(languages.count) language(s)", with: .dim))
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 browse media

extension BrowseCommand {
    struct Media: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "media",
            abstract: "List top-level AO3 media categories and featured fandoms."
        )

        @OptionGroup var global: GlobalOptions

        @Flag(name: [.short, .long], help: "Ignore cached media categories.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching AO3 media categories...")

            do {
                let categories = try await AO3Client.shared.browse.mediaCategories(fallbackStrategy: strategy).value

                switch global.format {
                case .json:
                    try out.printJSON(categories)
                case .text:
                    guard !categories.isEmpty else {
                        out.print(out.style("No media categories found.", with: .dim))
                        return
                    }
                    for (index, category) in categories.enumerated() {
                        if index > 0 { out.print() }
                        out.print("\(out.style(category.name, with: .bold))  \(out.style("(id: \(category.id))", with: .dim))")
                        for fandom in category.featuredFandoms.prefix(5) {
                            out.print("  • \(fandom.name) \(out.style("(\(fandom.workCount.formatted()))", with: .dim))")
                        }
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

// MARK: - ao3 browse fandoms

extension BrowseCommand {
    struct Fandoms: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "fandoms",
            abstract: "List fandoms under a media category ID (from 'ao3 browse media')."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Media category ID (e.g. 'Books & Literature').")
        var mediaID: String

        @Option(name: .long, help: "Filter fandom names containing this substring.")
        var filter: String?

        @Flag(name: [.short, .long], help: "Ignore cached fandom list.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching fandoms for media '\(mediaID)'...")

            do {
                var fandoms = try await AO3Client.shared.browse.fandoms(
                    in: mediaID,
                    fallbackStrategy: strategy
                ).value
                if let filter, !filter.isEmpty {
                    fandoms = fandoms.filter { $0.name.localizedStandardContains(filter) }
                }

                switch global.format {
                case .json:
                    try out.printJSON(fandoms)
                case .text:
                    guard !fandoms.isEmpty else {
                        out.print(out.style("No fandoms matched.", with: .dim))
                        return
                    }
                    for fandom in fandoms {
                        let count = out.style("(\(fandom.workCount.formatted()) works)", with: .dim)
                        out.print("\(out.style(fandom.name, with: .bold)) \(count)")
                    }
                    out.print()
                    out.print(out.style("\(fandoms.count) fandom(s)", with: .dim))
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
