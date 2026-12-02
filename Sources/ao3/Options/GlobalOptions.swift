//
//  GlobalOptions.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import ArgumentParser

enum OutputFormat: String, ExpressibleByArgument, CaseIterable, Sendable {
    case text
    case json
}

struct GlobalOptions: ParsableArguments {
    @Option(name: [.short, .long], help: "Output format (text or json).")
    var format: OutputFormat = .text

    @Flag(name: [.short, .long], help: "Print diagnostic logs to stderr.")
    var verbose: Bool = false

    @Flag(name: .long, help: "Disable ANSI color output.")
    var noColor: Bool = false
}
