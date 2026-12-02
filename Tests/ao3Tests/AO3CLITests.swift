//
//  AO3CLITests.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import ArgumentParser
import Foundation
import Testing
@testable import ao3

@Suite("AO3 Target Argument Parsing")
struct TargetParsingTests {
    @Test("WorkTarget accepts numeric IDs, work URLs, and chapter URLs")
    func workTargetValid() {
        #expect(WorkTarget(argument: "12345678")?.id == 12345678)
        #expect(WorkTarget(argument: "https://archiveofourown.org/works/12345678")?.id == 12345678)
        #expect(WorkTarget(argument: "https://archiveofourown.org/works/12345678/chapters/999")?.id == 12345678)
    }

    @Test("WorkTarget rejects non-work URLs and non-positive IDs")
    func workTargetInvalid() {
        #expect(WorkTarget(argument: "0") == nil)
        #expect(WorkTarget(argument: "-5") == nil)
        #expect(WorkTarget(argument: "not-a-work") == nil)
        #expect(WorkTarget(argument: "https://archiveofourown.org/users/someone") == nil)
    }

    @Test("UserTarget, TagTarget, and CollectionTarget accept names and matching URLs")
    func namedTargets() {
        #expect(UserTarget(argument: "jane_doe")?.username == "jane_doe")
        #expect(UserTarget(argument: "https://archiveofourown.org/users/jane_doe")?.username == "jane_doe")
        #expect(UserTarget(argument: "https://archiveofourown.org/works/123") == nil)

        #expect(TagTarget(argument: "Fluff")?.name == "Fluff")
        #expect(TagTarget(argument: "https://archiveofourown.org/tags/Fluff/works")?.name == "Fluff")
        #expect(TagTarget(argument: "https://archiveofourown.org/works/123") == nil)

        #expect(CollectionTarget(argument: "yuletide2025")?.name == "yuletide2025")
        #expect(CollectionTarget(argument: "https://archiveofourown.org/collections/yuletide2025")?.name == "yuletide2025")
        #expect(CollectionTarget(argument: "https://archiveofourown.org/works/123") == nil)
    }
}

@Suite("CLI Argument Validation")
struct ValidationTests {
    @Test("PaginationOptions rejects invalid page numbers and --max-pages without --all")
    func paginationValidation() {
        #expect(throws: Error.self) { _ = try PaginationOptions.parse(["--page", "0"]) }
        #expect(throws: Error.self) { _ = try PaginationOptions.parse(["--max-pages", "3"]) }
        let valid = try? PaginationOptions.parse(["--all", "--max-pages", "3"])
        #expect(valid?.all == true)
        #expect(valid?.maxPages == 3)
    }

    @Test("WorkFilterOptions rejects mutually exclusive flags")
    func workFilterValidation() {
        #expect(throws: Error.self) { _ = try WorkFilterOptions.parse(["--complete", "--wip"]) }
        #expect(throws: Error.self) { _ = try WorkFilterOptions.parse(["--only-crossovers", "--exclude-crossovers"]) }
        let parsed = try? WorkFilterOptions.parse(["--fandom", "Original Work", "--rating", "teen", "--complete"])
        #expect(parsed?.makeFilter(query: "space").fandoms == ["Original Work"])
    }

    @Test("ClientCommand.Set requires at least one valid option")
    func clientSetValidation() {
        #expect(throws: Error.self) { _ = try ClientCommand.Set.parse([]) }
        #expect(throws: Error.self) { _ = try ClientCommand.Set.parse(["--cache-limit", "0"]) }
        #expect(throws: Error.self) { _ = try ClientCommand.Set.parse(["--cache-ttl", "-10"]) }
        #expect((try? ClientCommand.Set.parse(["--cache-limit", "25"]))?.cacheLimit == 25)
    }
}

@Suite("HTMLRenderer")
struct HTMLRendererTests {
    @Test("Preserves outer bold style across nested italic tags")
    func nestedANSIStyleStack() {
        let renderer = HTMLRenderer(useColor: true)
        let output = renderer.render("<strong>hello <em>world</em> again</strong>")
        #expect(output.contains("\u{001B}[0m\u{001B}[1m again"))
    }
}

@Suite("ClientConfigStore")
struct ClientConfigStoreTests {
    @Test("Loads defaults, persists partial updates, and resets cleanly")
    func configRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ao3-cli-tests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let store = ClientConfigStore(configFileURL: tempDir.appendingPathComponent("config.json"))
        #expect(store.load() == .default)

        let updated = try store.update(bypassAdultBlock: false, cacheLimit: 42)
        #expect(updated.bypassAdultBlock == false)
        #expect(updated.cacheDiskLimitMB == 42)
        #expect(store.load() == updated)

        try store.reset()
        #expect(store.load() == .default)
    }
}
