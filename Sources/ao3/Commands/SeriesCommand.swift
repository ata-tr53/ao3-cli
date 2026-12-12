//
//  SeriesCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Darwin
import Foundation

struct SeriesCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "series",
        abstract: "Inspect and manage AO3 series.",
        subcommands: [
            Show.self,
            Orphan.self,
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

// MARK: - ao3 series orphan

extension SeriesCommand {
    struct Orphan: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "orphan",
            abstract: "Permanently orphan one of your AO3 series and its works (irreversible)."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 series ID or series URL.")
        var series: SeriesTarget

        @Flag(name: .long, help: "Make a copy of your pseud on the orphan_account instead of using the default pseud.")
        var keepPseudCopy: Bool = false

        @Option(name: .long, help: "Optional numeric pseud ID to restrict orphaning to a single pseud.")
        var pseudID: Int?

        @Flag(name: [.short, .long], help: "Skip interactive confirmation prompt.")
        var yes: Bool = false

        mutating func validate() throws {
            if let pseudID, pseudID < 1 {
                throw ValidationError("--pseud-id must be a positive integer.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            if !yes {
                guard isatty(STDIN_FILENO) != 0 else {
                    out.error("Refusing to orphan series #\(series.id) without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Permanently orphan series #\(series.id) and its works? This cannot be undone.") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                try await AO3Client.shared.series.orphan(
                    id: series.id,
                    useDefaultPseud: !keepPseudCopy,
                    pseudID: pseudID
                )
                switch global.format {
                case .json:
                    struct Payload: Encodable { let seriesID: Int; let orphaned: Bool }
                    try out.printJSON(Payload(seriesID: series.id, orphaned: true))
                case .text:
                    out.print("\(out.style("Orphaned", with: .green, .bold)) series #\(series.id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
