//
//  SearchCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

// MARK: - CLI Tag Search Enums

enum CLITagType: String, ExpressibleByArgument, CaseIterable, Sendable {
    case fandom
    case character
    case relationship
    case freeform

    var ao3Value: AO3TagSearchFilter.TagType {
        switch self {
        case .fandom: return .fandom
        case .character: return .character
        case .relationship: return .relationship
        case .freeform: return .freeform
        }
    }
}

enum CLITagStatus: String, ExpressibleByArgument, CaseIterable, Sendable {
    case canonical
    case nonCanonical = "non-canonical"
    case synonymous

    var ao3Value: AO3TagSearchFilter.WranglingStatus {
        switch self {
        case .canonical: return .canonical
        case .nonCanonical: return .nonCanonical
        case .synonymous: return .synonymous
        }
    }
}

// MARK: - ao3 search

struct SearchCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "search",
        abstract: "Search AO3 works, tags, and people.",
        subcommands: [
            Works.self,
            Tags.self,
            People.self,
            Autocomplete.self,
        ],
        defaultSubcommand: Works.self
    )
}

// MARK: - ao3 search works

extension SearchCommand {
    struct Works: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "works",
            abstract: "Search AO3 works using keywords and filters."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var filterOptions: WorkFilterOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "Optional free-text search query.")
        var query: String?

        @Flag(name: [.short, .long], help: "Ignore cached search results and fetch fresh from AO3.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let filter = filterOptions.makeFilter(query: query)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            do {
                if pagination.all {
                    let limit: AO3PageLimit = pagination.maxPages.map(AO3PageLimit.pages) ?? .unlimited
                    out.log("Fetching all search result pages...")
                    let works = try await AO3Client.shared.search.allWorks(
                        filter: filter,
                        maxPages: limit,
                        fallbackStrategy: strategy
                    ) { current, total in
                        out.progress("Fetching page \(current) of \(total)...")
                    }.value
                    out.clearProgress()

                    switch global.format {
                    case .json:
                        try out.printJSON(works)
                    case .text:
                        out.printWorkPreviews(works)
                    }
                } else {
                    out.log("Fetching search results page \(pagination.page)...")
                    let result = try await AO3Client.shared.search.worksPage(
                        filter: filter,
                        page: pagination.page,
                        fallbackStrategy: strategy
                    ).value

                    switch global.format {
                    case .json:
                        try out.printJSON(result)
                    case .text:
                        out.printWorkPreviews(
                            result.items,
                            pageInfo: (result.currentPage, result.totalPages)
                        )
                    }
                }
            } catch {
                out.clearProgress()
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 search tags

extension SearchCommand {
    struct Tags: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "tags",
            abstract: "Search AO3 tags by name, fandom, type, or wrangling status."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "Tag name or partial match.")
        var name: String?

        @Option(name: .long, help: "Filter by fandom (repeatable).")
        var fandom: [String] = []

        @Option(name: .long, help: "Filter by tag type (fandom, character, relationship, freeform).")
        var type: CLITagType?

        @Option(name: .long, help: "Filter by wrangling status (canonical, non-canonical, synonymous).")
        var status: CLITagStatus?

        @Flag(name: [.short, .long], help: "Ignore cached search results.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let filter = AO3TagSearchFilter(
                name: name,
                fandoms: fandom,
                type: type?.ao3Value,
                wranglingStatus: status?.ao3Value
            )
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            do {
                let items: [AO3TagSearchResult]
                var pageInfo: (Int, Int)?

                if pagination.all {
                    let limit: AO3PageLimit = pagination.maxPages.map(AO3PageLimit.pages) ?? .unlimited
                    items = try await AO3Client.shared.search.allTags(
                        filter: filter,
                        maxPages: limit,
                        fallbackStrategy: strategy
                    ) { current, total in
                        out.progress("Fetching page \(current) of \(total)...")
                    }.value
                    out.clearProgress()
                } else {
                    let result = try await AO3Client.shared.search.tagsPage(
                        filter: filter,
                        page: pagination.page,
                        fallbackStrategy: strategy
                    ).value
                    if global.format == .json {
                        try out.printJSON(result)
                        return
                    }
                    items = result.items
                    pageInfo = (result.currentPage, result.totalPages)
                }

                switch global.format {
                case .json:
                    try out.printJSON(items)
                case .text:
                    guard !items.isEmpty else {
                        out.print(out.style("No tags found.", with: .dim))
                        return
                    }
                    for tag in items {
                        let canonical = tag.isCanonical ? out.style("✓", with: .green, .bold) : " "
                        let typeLabel = tag.type.map { out.style("[\($0.rawValue)]", with: .cyan) } ?? ""
                        let uses = out.style("(\(tag.usesCount.formatted()) uses)", with: .dim)
                        out.print("\(canonical) \(out.style(tag.name, with: .bold)) \(typeLabel) \(uses)")
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.0) of \(pageInfo.1)  •  \(items.count) tag(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(items.count) tag(s) total", with: .dim))
                    }
                }
            } catch {
                out.clearProgress()
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 search people

extension SearchCommand {
    struct People: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "people",
            abstract: "Search AO3 users and pseuds."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Argument(help: "Optional free-text search query.")
        var query: String?

        @Option(name: .long, help: "Filter by username or pseud.")
        var name: String?

        @Option(name: .long, help: "Filter by fandom.")
        var fandom: String?

        @Flag(name: [.short, .long], help: "Ignore cached search results.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let filter = AO3PeopleSearchFilter(query: query, name: name, fandom: fandom)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            do {
                let items: [AO3PersonSearchResult]
                var pageInfo: (Int, Int)?

                if pagination.all {
                    let limit: AO3PageLimit = pagination.maxPages.map(AO3PageLimit.pages) ?? .unlimited
                    items = try await AO3Client.shared.search.allPeople(
                        filter: filter,
                        maxPages: limit,
                        fallbackStrategy: strategy
                    ) { current, total in
                        out.progress("Fetching page \(current) of \(total)...")
                    }.value
                    out.clearProgress()
                } else {
                    let result = try await AO3Client.shared.search.peoplePage(
                        filter: filter,
                        page: pagination.page,
                        fallbackStrategy: strategy
                    ).value
                    if global.format == .json {
                        try out.printJSON(result)
                        return
                    }
                    items = result.items
                    pageInfo = (result.currentPage, result.totalPages)
                }

                switch global.format {
                case .json:
                    try out.printJSON(items)
                case .text:
                    guard !items.isEmpty else {
                        out.print(out.style("No people found.", with: .dim))
                        return
                    }
                    for person in items {
                        let name = out.style(person.author.displayedName, with: .bold)
                        let stats = out.style("(\(person.workCount) works, \(person.bookmarkCount) bookmarks)", with: .dim)
                        out.print("\(name) \(stats)")
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.0) of \(pageInfo.1)  •  \(items.count) result(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(items.count) result(s) total", with: .dim))
                    }
                }
            } catch {
                out.clearProgress()
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
