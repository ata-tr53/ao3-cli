//
//  TagFeed.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

// MARK: - ao3 tag feed

extension TagCommand {
    struct Feed: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "feed",
            abstract: "Fetch the Atom feed of recent works for a canonical tag."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Canonical tag name or AO3 tag URL.")
        var tag: TagTarget

        @Flag(name: [.short, .long], help: "Ignore cached feed data.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching Atom feed for tag '\(tag.name)'...")

            do {
                let feed = try await AO3Client.shared.tags.feed(
                    for: tag.name,
                    fallbackStrategy: strategy
                ).value

                switch global.format {
                case .json:
                    try out.printJSON(feed)
                case .text:
                    out.print(out.style(feed.title, with: .bold))
                    if let updated = feed.updated {
                        out.print(out.style("Updated \(updated.formatted(date: .abbreviated, time: .shortened))", with: .dim))
                    }
                    out.print()

                    guard !feed.entries.isEmpty else {
                        out.print(out.style("No feed entries found.", with: .dim))
                        return
                    }

                    for (index, entry) in feed.entries.enumerated() {
                        if index > 0 { out.print() }
                        let idTag = entry.workID.map { out.style("[\($0)]", with: .dim) + " " } ?? ""
                        let authors = entry.authors.isEmpty ? "Anonymous" : entry.authors.joined(separator: ", ")
                        out.print("\(idTag)\(out.style(entry.title, with: .bold))  by \(out.style(authors, with: .cyan))")

                        if let date = entry.published ?? entry.updated {
                            out.print("  \(out.style(date.formatted(date: .abbreviated, time: .shortened), with: .dim))")
                        }
                        if let url = entry.url {
                            out.print("  \(out.style(url.absoluteString, with: .dim))")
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
