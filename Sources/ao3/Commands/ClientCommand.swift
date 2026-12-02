//
//  ClientCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

struct ClientCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "client",
        abstract: "Inspect and configure AO3Kit client and cache settings.",
        subcommands: [
            Show.self,
            Set.self,
            Reset.self,
            Cache.self,
        ],
        defaultSubcommand: Show.self
    )
}

// MARK: - ao3 client show

extension ClientCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Display the active client configuration."
        )

        @OptionGroup var global: GlobalOptions

        mutating func run() async throws {
            let out = Output(options: global)
            let store = ClientConfigStore.shared
            let config = store.load()

            switch global.format {
            case .json:
                struct Payload: Encodable {
                    let configPath: String
                    let config: ClientConfig
                }
                try out.printJSON(Payload(configPath: store.configFileURL.path, config: config))
            case .text:
                out.print("\(out.style("Config File:", with: .dim)) \(store.configFileURL.path)")
                out.print("\(out.style("Bypass Adult Block:", with: .bold)) \(config.bypassAdultBlock)")
                out.print("\(out.style("Cull Requests on Outage:", with: .bold)) \(config.cullRequestsOnOutage)")
                out.print("\(out.style("Cache TTL:", with: .bold)) \(Int(config.cacheTTLSeconds))s")
                out.print("\(out.style("Cache Disk Limit:", with: .bold)) \(config.cacheDiskLimitMB) MB")
            }
        }
    }
}

// MARK: - ao3 client set

extension ClientCommand {
    struct Set: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "set",
            abstract: "Update one or more client configuration settings."
        )

        @OptionGroup var global: GlobalOptions

        @Option(name: .long, help: "Bypass the AO3 adult content warning (true or false).")
        var bypassAdultBlock: Bool?

        @Option(name: .long, help: "Cull network requests during known AO3 outages (true or false).")
        var cullOnOutage: Bool?

        @Option(name: .long, help: "Response cache lifetime in seconds.")
        var cacheTTL: Double?

        @Option(name: .long, help: "Response disk cache limit in MB.")
        var cacheLimit: Int?

        mutating func validate() throws {
            let hasAnyUpdate = bypassAdultBlock != nil
                || cullOnOutage != nil
                || cacheTTL != nil
                || cacheLimit != nil

            guard hasAnyUpdate else {
                throw ValidationError("Provide at least one option to update (run 'ao3 client set --help').")
            }
            if let cacheTTL, cacheTTL < 0 {
                throw ValidationError("--cache-ttl must be 0 or greater.")
            }
            if let cacheLimit, cacheLimit < 1 {
                throw ValidationError("--cache-limit must be at least 1 MB.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            do {
                let updated = try ClientConfigStore.shared.update(
                    bypassAdultBlock: bypassAdultBlock,
                    cullOnOutage: cullOnOutage,
                    cacheTTL: cacheTTL,
                    cacheLimit: cacheLimit
                )

                switch global.format {
                case .json:
                    try out.printJSON(updated)
                case .text:
                    let badge = out.style("Updated", with: .green, .bold)
                    out.print("\(badge) client configuration.")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 client reset

extension ClientCommand {
    struct Reset: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "reset",
            abstract: "Reset client configuration back to default values."
        )

        @OptionGroup var global: GlobalOptions

        mutating func run() async throws {
            let out = Output(options: global)
            do {
                try ClientConfigStore.shared.reset()
                switch global.format {
                case .json:
                    try out.printJSON(ClientConfig.default)
                case .text:
                    let badge = out.style("Reset", with: .green, .bold)
                    out.print("\(badge) client configuration to defaults.")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 client cache (clear / purge)

extension ClientCommand {
    struct Cache: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "cache",
            abstract: "Manage the local AO3Kit response disk cache.",
            subcommands: [
                Clear.self,
                Purge.self,
            ]
        )

        struct Clear: AsyncParsableCommand {
            static let configuration = CommandConfiguration(
                commandName: "clear",
                abstract: "Delete all cached AO3 responses from disk."
            )

            @OptionGroup var global: GlobalOptions

            mutating func run() async throws {
                let out = Output(options: global)
                out.log("Clearing AO3 response cache...")
                await AO3Client.shared.cache.clearAll()

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let cleared: Bool
                    }
                    try out.printJSON(Payload(cleared: true))
                case .text:
                    let badge = out.style("Cleared", with: .green, .bold)
                    out.print("\(badge) local AO3Kit response cache.")
                }
            }
        }

        struct Purge: AsyncParsableCommand {
            static let configuration = CommandConfiguration(
                commandName: "purge",
                abstract: "Remove only expired entries from the response disk cache."
            )

            @OptionGroup var global: GlobalOptions

            mutating func run() async throws {
                let out = Output(options: global)
                out.log("Purging expired entries from AO3 response cache...")
                await AO3Client.shared.cache.purgeExpired()

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let purgedExpired: Bool
                    }
                    try out.printJSON(Payload(purgedExpired: true))
                case .text:
                    let badge = out.style("Purged", with: .green, .bold)
                    out.print("\(badge) expired cache entries.")
                }
            }
        }
    }
}
