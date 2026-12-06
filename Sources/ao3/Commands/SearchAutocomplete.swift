//
//  SearchAutocomplete.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

enum CLIAutocompleteScope: String, ExpressibleByArgument, CaseIterable, Sendable {
    case all
    case fandom
    case character
    case relationship
    case freeform
    case collection
    case pseud
    case skins
}

// MARK: - ao3 search autocomplete

extension SearchCommand {
    struct Autocomplete: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "autocomplete",
            abstract: "Query AO3 autocomplete suggestions for tags, fandoms, collections, or pseuds."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Search prefix/term to autocomplete.")
        var term: String

        @Option(name: [.short, .long], help: "Autocomplete scope (all, fandom, character, relationship, freeform, collection, pseud, skins).")
        var scope: CLIAutocompleteScope = .all

        @Option(name: .long, help: "Narrow character/relationship autocomplete to specific fandom(s) (repeatable).")
        var fandom: [String] = []

        @Flag(name: [.short, .long], help: "Ignore cached suggestions.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            let resolvedScope: AO3AutocompleteScope = switch scope {
            case .all: .allTags
            case .fandom: .fandom
            case .character: .character(inFandoms: fandom)
            case .relationship: .relationship(inFandoms: fandom)
            case .freeform: .freeform
            case .collection: .collection
            case .pseud: .pseud
            case .skins: .siteSkins
            }

            out.log("Fetching \(scope.rawValue) autocomplete suggestions for '\(term)'...")

            do {
                let results = try await AO3Client.shared.search.autocomplete(
                    scope: resolvedScope,
                    for: term,
                    fallbackStrategy: strategy
                ).value

                switch global.format {
                case .json:
                    try out.printJSON(results)
                case .text:
                    guard !results.isEmpty else {
                        out.print(out.style("No suggestions found.", with: .dim))
                        return
                    }
                    for item in results {
                        if item.id == item.name {
                            out.print(item.name)
                        } else {
                            out.print("\(out.style(item.name, with: .bold))  \(out.style("(\(item.id))", with: .dim))")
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
