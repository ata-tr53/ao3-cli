//
//  InspectCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 2.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

struct InspectCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "inspect",
        abstract: "Dissect any AO3 URL and automatically route it to the matching show view."
    )

    @OptionGroup var global: GlobalOptions

    @Argument(help: "Any AO3 URL (work, user, tag, series, collection, or admin post).")
    var url: String

    @Flag(name: [.short, .long], help: "Ignore cached data when fetching the target.")
    var refresh: Bool = false

    @Flag(name: .long, help: "Print only the dissected AO3Endpoint without fetching from AO3.")
    var endpointOnly: Bool = false

    mutating func run() async throws {
        let out = Output(options: global)
        guard let parsedURL = URL(string: url.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            out.error("Invalid URL: \(url)")
            throw ExitCode.validationFailure
        }

        let endpoint = AO3Client.dissect(url: parsedURL)
        out.log("Dissected endpoint: \(String(describing: endpoint))")

        if endpointOnly {
            switch global.format {
            case .json:
                struct Payload: Encodable {
                    let url: String
                    let endpoint: String
                }
                try out.printJSON(Payload(url: parsedURL.absoluteString, endpoint: String(describing: endpoint)))
            case .text:
                out.print(String(describing: endpoint))
            }
            return
        }

        switch endpoint {
        case .work(let id, _):
            var cmd = try WorkCommand.Show.parse(buildForwardArgs(target: String(id)))
            try await cmd.run()

        case .user(let username, _):
            var cmd = try UserCommand.Show.parse(buildForwardArgs(target: username))
            try await cmd.run()

        case .tag(let name, _):
            var cmd = try TagCommand.Show.parse(buildForwardArgs(target: name))
            try await cmd.run()

        case .series(let id, _):
            var cmd = try SeriesCommand.Show.parse(buildForwardArgs(target: String(id)))
            try await cmd.run()

        case .collection(let name, _):
            var cmd = try CollectionCommand.Show.parse(buildForwardArgs(target: name))
            try await cmd.run()

        case .news(let id?, _):
            var cmd = try NewsCommand.Show.parse(buildForwardArgs(target: String(id)))
            try await cmd.run()

        case .commentThread(let id):
            var cmd = try CommentCommand.Show.parse(buildForwardArgs(target: String(id)))
            try await cmd.run()

        default:
            out.error("Unsupported or unrecognized AO3 URL endpoint: \(String(describing: endpoint))")
            throw ExitCode.failure
        }
    }

    private func buildForwardArgs(target: String) -> [String] {
        var args = [target, "--format", global.format.rawValue]
        if global.verbose { args.append("--verbose") }
        if global.noColor { args.append("--no-color") }
        if refresh { args.append("--refresh") }
        return args
    }
}
