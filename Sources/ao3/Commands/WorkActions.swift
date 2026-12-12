//
//  WorkActions.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

// MARK: - ao3 work kudos

extension WorkCommand {
    struct Kudos: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "kudos",
            abstract: "Leave kudos on a work."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        mutating func run() async throws {
            let out = Output(options: global)
            out.log("Leaving kudos on work \(work.id)...")

            do {
                let result = try await AO3Client.shared.kudos.leave(on: .work(id: work.id))
                let alreadyLeft = (result == .alreadyLeft)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let workID: Int
                        let kudosLeft: Bool
                        let alreadyLeft: Bool
                    }
                    try out.printJSON(Payload(workID: work.id, kudosLeft: !alreadyLeft, alreadyLeft: alreadyLeft))
                case .text:
                    if alreadyLeft {
                        out.print(out.style("You have already left kudos on work \(work.id).", with: .dim))
                    } else {
                        let badge = out.style("Kudos left", with: .green, .bold)
                        out.print("\(badge) on work \(work.id).")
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

// MARK: - ao3 work later

extension WorkCommand {
    struct Later: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "later",
            abstract: "Mark a work for later (or remove it with --remove)."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Flag(name: .long, help: "Remove the work from Marked for Later instead of adding it.")
        var remove: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            let markingForLater = !remove
            out.log("\(markingForLater ? "Marking" : "Removing") work \(work.id) for later...")

            do {
                try await AO3Client.shared.works.toggleMarkForLater(
                    id: work.id,
                    isMarkingForLater: markingForLater
                )

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let workID: Int
                        let markedForLater: Bool
                    }
                    try out.printJSON(Payload(workID: work.id, markedForLater: markingForLater))
                case .text:
                    let badge = out.style(markingForLater ? "Marked for later" : "Removed from later", with: .green, .bold)
                    out.print("\(badge): work \(work.id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
