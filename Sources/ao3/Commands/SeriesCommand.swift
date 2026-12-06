//
//  SeriesCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

struct SeriesCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "series",
        abstract: "Inspect AO3 series and their works.",
        subcommands: [
            Show.self,
        ],
        defaultSubcommand: Show.self
    )
}

// MARK: - ao3 series show

extension SeriesCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Display metadata and works in a series."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 series ID or series URL.")
        var series: SeriesTarget

        @Flag(name: [.short, .long], help: "Ignore cached series metadata.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching series \(series.id)...")

            do {
                let data = try await AO3Client.shared.series.metadata(
                    for: series.id,
                    fallbackStrategy: strategy
                ).value

                switch global.format {
                case .json:
                    try out.printJSON(data)
                case .text:
                    let creators = data.creators.isEmpty
                        ? "Anonymous"
                        : data.creators.map(\.displayedName).joined(separator: ", ")
                    let status = String(localized: data.status.displayName)

                    out.print(out.style(data.name, with: .bold))
                    out.print("by \(out.style(creators, with: .cyan))")
                    out.print(out.style("\(data.ficCount) works  •  \(data.wordCount.formatted()) words  •  \(data.bookmarks.formatted()) bookmarks  •  \(status)", with: .dim))

                    if let description = data.description, !description.isEmpty {
                        out.print()
                        out.print(out.style("Description", with: .bold, .underline))
                        out.printHTML(description)
                    }
                    if let notes = data.notes, !notes.isEmpty {
                        out.print()
                        out.print(out.style("Notes", with: .bold, .underline))
                        out.printHTML(notes)
                    }

                    out.print()
                    out.print(out.style("Works", with: .bold, .underline))
                    out.printWorkPreviews(data.fics)
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
