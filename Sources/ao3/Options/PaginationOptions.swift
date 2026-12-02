//
//  PaginationOptions.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import ArgumentParser

struct PaginationOptions: ParsableArguments {
    @Option(name: [.short, .long], help: "Page number to fetch (1-based).")
    var page: Int = 1

    @Flag(name: .long, help: "Fetch all available pages instead of a single page.")
    var all: Bool = false

    @Option(name: .long, help: "Maximum number of pages to fetch when using --all.")
    var maxPages: Int?

    mutating func validate() throws {
        if page < 1 {
            throw ValidationError("--page must be at least 1.")
        }
        if let maxPages, maxPages < 1 {
            throw ValidationError("--max-pages must be at least 1.")
        }
        if maxPages != nil && !all {
            throw ValidationError("--max-pages can only be used together with --all.")
        }
    }
}
