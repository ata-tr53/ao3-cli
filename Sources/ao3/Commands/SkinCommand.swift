//
//  SkinCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 2.12.2026.
//

import AO3Kit
import ArgumentParser
import Darwin
import Foundation

enum CLISkinType: String, ExpressibleByArgument, CaseIterable, Sendable {
    case site
    case work

    var ao3Value: AO3SkinType {
        switch self {
        case .site: return .site
        case .work: return .work
        }
    }
}

struct SkinCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "skin",
        abstract: "List, inspect, activate, and push local CSS files to AO3 site/work skins.",
        subcommands: [
            List.self,
            Show.self,
            Set.self,
            Unset.self,
            Create.self,
            Update.self,
            Delete.self,
        ],
        defaultSubcommand: List.self
    )

    fileprivate static func loadCSS(from path: String) throws -> String {
        if path == "-" {
            let data = try FileHandle.standardInput.readToEnd() ?? Data()
            return String(decoding: data, as: UTF8.self)
        }
        let expanded = (path as NSString).expandingTildeInPath
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
        let url = URL(fileURLWithPath: expanded, relativeTo: cwd).standardizedFileURL
        return try String(contentsOf: url, encoding: .utf8)
    }
}

// MARK: - ao3 skin list

extension SkinCommand {
    struct List: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "list",
            abstract: "List your AO3 skins (or public AO3 site skins with --public)."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var pagination: PaginationOptions

        @Flag(name: .long, help: "List public AO3 site skins instead of your personal skins.")
        var `public`: Bool = false

        @Flag(name: [.short, .long], help: "Ignore cached skin lists.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            if !`public`, !AO3Client.shared.account.isLoggedIn {
                out.error("Not logged in. Pass --public to browse public skins, or run 'ao3 auth login'.")
                throw ExitCode.failure
            }

            let isPublic = `public`
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            try await PaginationRunner.run(
                global: global,
                pagination: pagination,
                fetchPage: { page in
                    if isPublic {
                        return try await AO3Client.shared.account.publicSkinsPage(page: page, fallbackStrategy: strategy)
                    } else {
                        return try await AO3Client.shared.account.userSkinsPage(page: page, fallbackStrategy: strategy)
                    }
                },
                fetchAll: { maxPages, progress in
                    if isPublic {
                        return try await AO3Client.shared.account.allPublicSkins(
                            maxPages: maxPages,
                            fallbackStrategy: strategy,
                            progressHandler: progress
                        )
                    } else {
                        return try await AO3Client.shared.account.allUserSkins(
                            maxPages: maxPages,
                            fallbackStrategy: strategy,
                            progressHandler: progress
                        )
                    }
                },
                renderText: { skins, pageInfo, out in
                    guard !skins.isEmpty else {
                        out.print(out.style("No skins found.", with: .dim))
                        return
                    }
                    for skin in skins {
                        let idTag = out.style("[\(skin.id)]", with: .dim)
                        let active = skin.isActive ? " " + out.style("ACTIVE", with: .green, .bold) : ""
                        let typeTag = out.style("[\(skin.type.rawValue)]", with: .cyan)
                        let author = skin.author.map { " by \($0)" } ?? ""
                        out.print("\(idTag) \(out.style(skin.title, with: .bold)) \(typeTag)\(active)\(out.style(author, with: .dim))")
                    }
                    out.print()
                    if let pageInfo {
                        out.print(out.style("Page \(pageInfo.current) of \(pageInfo.total)  •  \(skins.count) skin(s) shown", with: .dim))
                    } else {
                        out.print(out.style("\(skins.count) skin(s) total", with: .dim))
                    }
                }
            )
        }
    }
}

// MARK: - ao3 skin show

extension SkinCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Inspect a skin's metadata and CSS (use --css-only to export raw CSS)."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 skin ID.")
        var id: Int

        @Flag(name: .long, help: "Print only the raw CSS to stdout (ideal for redirecting to a .css file).")
        var cssOnly: Bool = false

        @Flag(name: [.short, .long], help: "Ignore cached skin details.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching skin #\(id)...")

            do {
                let details = try await AO3Client.shared.account.skinDetails(for: id, fallbackStrategy: strategy).value

                if cssOnly {
                    out.print(details.css)
                    return
                }

                switch global.format {
                case .json:
                    try out.printJSON(details)
                case .text:
                    let active = details.isActive ? " " + out.style("ACTIVE", with: .green, .bold) : ""
                    out.print("\(out.style(details.title, with: .bold))  \(out.style("[\(details.type.rawValue)]", with: .cyan))\(active)")
                    if let author = details.author {
                        out.print("by \(out.style(author, with: .cyan))")
                    }
                    if let desc = details.description, !desc.isEmpty {
                        out.print()
                        out.printHTML(desc)
                    }
                    if !details.css.isEmpty {
                        out.print()
                        out.print(out.style("CSS", with: .bold, .underline))
                        out.print(details.css)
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

// MARK: - ao3 skin set / unset

extension SkinCommand {
    struct Set: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "set",
            abstract: "Activate a site skin on your AO3 account."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 skin ID.")
        var id: Int

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.setSkin(id: id)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let skinID: Int; let active: Bool }
                    try out.printJSON(Payload(skinID: id, active: true))
                case .text:
                    out.print("\(out.style("Activated", with: .green, .bold)) skin #\(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct Unset: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "unset",
            abstract: "Revert to the default AO3 site skin."
        )

        @OptionGroup var global: GlobalOptions

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                try await AO3Client.shared.account.unsetSkin()
                switch global.format {
                case .json:
                    struct Payload: Encodable { let revertedToDefault: Bool }
                    try out.printJSON(Payload(revertedToDefault: true))
                case .text:
                    out.print("\(out.style("Reverted", with: .green, .bold)) to default AO3 site skin.")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 skin create / update / delete

extension SkinCommand {
    struct Create: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "create",
            abstract: "Create a new AO3 site or work skin from a local CSS file."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Path to a local .css file (or '-' to read CSS from stdin).")
        var cssFile: String

        @Option(name: [.short, .long], help: "Skin title.")
        var title: String

        @Option(name: [.short, .long], help: "Skin description.")
        var description: String = ""

        @Option(name: .long, help: "Skin type (site or work).")
        var type: CLISkinType = .site

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                let css = try SkinCommand.loadCSS(from: cssFile)
                let draft = AO3SkinDraft(title: title, css: css, description: description, type: type.ao3Value)
                let createdID = try await AO3Client.shared.account.createSkin(draft)

                switch global.format {
                case .json:
                    struct Payload: Encodable { let skinID: Int?; let title: String }
                    try out.printJSON(Payload(skinID: createdID, title: title))
                case .text:
                    let idSuffix = createdID.map { " (skin #\($0))" } ?? ""
                    out.print("\(out.style("Created", with: .green, .bold)) skin '\(title)'\(idSuffix).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct Update: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "update",
            abstract: "Update an existing AO3 skin from a local CSS file."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 skin ID.")
        var id: Int

        @Argument(help: "Path to a local .css file (or '-' to read CSS from stdin).")
        var cssFile: String

        @Option(name: [.short, .long], help: "Skin title.")
        var title: String

        @Option(name: [.short, .long], help: "Skin description.")
        var description: String = ""

        @Option(name: .long, help: "Skin type (site or work).")
        var type: CLISkinType = .site

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            do {
                let css = try SkinCommand.loadCSS(from: cssFile)
                let draft = AO3SkinDraft(title: title, css: css, description: description, type: type.ao3Value)
                try await AO3Client.shared.account.updateSkin(id: id, draft: draft)

                switch global.format {
                case .json:
                    struct Payload: Encodable { let skinID: Int; let updated: Bool }
                    try out.printJSON(Payload(skinID: id, updated: true))
                case .text:
                    out.print("\(out.style("Updated", with: .green, .bold)) skin #\(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }

    struct Delete: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "delete",
            abstract: "Permanently delete an AO3 skin by ID."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 skin ID.")
        var id: Int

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
                    out.error("Refusing to delete skin #\(id) without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Delete skin #\(id)?") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                try await AO3Client.shared.account.deleteSkin(id: id)
                switch global.format {
                case .json:
                    struct Payload: Encodable { let skinID: Int; let deleted: Bool }
                    try out.printJSON(Payload(skinID: id, deleted: true))
                case .text:
                    out.print("\(out.style("Deleted", with: .green, .bold)) skin #\(id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
