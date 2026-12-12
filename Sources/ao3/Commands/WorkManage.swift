//
//  WorkManage.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 2.12.2026.
//

import AO3Kit
import ArgumentParser
import Darwin
import Foundation

// MARK: - ao3 work kudos-list

extension WorkCommand {
    struct KudosList: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "kudos-list",
            abstract: "List registered users and guest kudos count for a work."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Flag(name: [.short, .long], help: "Ignore cached kudos list.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching kudos list for work \(work.id)...")

            do {
                let kudos = try await AO3Client.shared.kudos.list(for: .work(id: work.id), fallbackStrategy: strategy).value

                switch global.format {
                case .json:
                    try out.printJSON(kudos)
                case .text:
                    out.print("\(out.style("Registered:", with: .bold)) \(kudos.users.count)  •  \(out.style("Guests:", with: .bold)) \(kudos.guestCount)  •  \(out.style("Total:", with: .bold)) \(kudos.totalDisplayed)")
                    if !kudos.users.isEmpty {
                        out.print()
                        out.print(kudos.users.map(\.displayedName).joined(separator: ", "))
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

// MARK: - ao3 work delete

extension WorkCommand {
    struct Delete: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "delete",
            abstract: "Permanently delete one of your AO3 works."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Flag(name: [.short, .long], help: "Skip interactive confirmation prompt.")
        var yes: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            if !yes {
                guard isatty(STDIN_FILENO) != 0 else {
                    out.error("Refusing to delete work #\(work.id) without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Permanently delete work #\(work.id)? This cannot be undone.") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                try await AO3Client.shared.works.delete(id: work.id)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let workID: Int; let deleted: Bool }
                    try out.printJSON(Payload(workID: work.id, deleted: true))
                case .text:
                    out.print("\(out.style("Deleted", with: .green, .bold)) work #\(work.id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 work orphan

extension WorkCommand {
    struct Orphan: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "orphan",
            abstract: "Permanently orphan one or more of your AO3 works (irreversible)."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "One or more numeric AO3 work IDs or AO3 work URLs.")
        var works: [WorkTarget]

        @Flag(name: .long, help: "Make a copy of your pseud on the orphan_account instead of using the default pseud.")
        var keepPseudCopy: Bool = false

        @Option(name: .long, help: "Optional numeric pseud ID to restrict orphaning to a single pseud.")
        var pseudID: Int?

        @Flag(name: [.short, .long], help: "Skip interactive confirmation prompt.")
        var yes: Bool = false

        mutating func validate() throws {
            guard !works.isEmpty else {
                throw ValidationError("Provide at least one work ID or URL.")
            }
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

            let ids = works.map(\.id)
            let label = ids.count == 1 ? "work #\(ids[0])" : "\(ids.count) work(s) (\(ids.map { "#\($0)" }.joined(separator: ", ")))"

            if !yes {
                guard isatty(STDIN_FILENO) != 0 else {
                    out.error("Refusing to orphan \(label) without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Permanently orphan \(label)? You will lose all control over these work(s).") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                if ids.count == 1 {
                    try await AO3Client.shared.works.orphan(
                        id: ids[0],
                        useDefaultPseud: !keepPseudCopy,
                        pseudID: pseudID
                    )
                } else {
                    try await AO3Client.shared.works.orphan(
                        ids: ids,
                        useDefaultPseud: !keepPseudCopy,
                        pseudID: pseudID
                    )
                }
                switch global.format {
                case .json:
                    struct Payload: Encodable { let workIDs: [Int]; let orphaned: Bool }
                    try out.printJSON(Payload(workIDs: ids, orphaned: true))
                case .text:
                    out.print("\(out.style("Orphaned", with: .green, .bold)) \(label).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
