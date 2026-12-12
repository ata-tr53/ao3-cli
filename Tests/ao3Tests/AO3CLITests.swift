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

    @Test("CLIHost accepts short aliases and full mirror hostnames while rejecting non-host domains")
    func hostParsing() {
        #expect(CLIHost(argument: "org") == .org)
        #expect(CLIHost(argument: "main") == .org)
        #expect(CLIHost(argument: "gay") == .gay)
        #expect(CLIHost(argument: "archiveofourown.gay") == .gay)
        #expect(CLIHost(argument: "otw") == .transformativeworks)
        #expect(CLIHost(argument: "archive.transformativeworks.org") == .transformativeworks)
        #expect(CLIHost(argument: "ao3.org") == nil)
        #expect(CLIHost(argument: "insecure.archiveofourown.org") == nil)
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

    @Test("ClientCommand.Set requires at least one valid option and validates new 0.5.0 options")
    func clientSetValidation() {
        #expect(throws: Error.self) { _ = try ClientCommand.Set.parse([]) }
        #expect(throws: Error.self) { _ = try ClientCommand.Set.parse(["--cache-limit", "0"]) }
        #expect(throws: Error.self) { _ = try ClientCommand.Set.parse(["--cache-ttl", "-10"]) }
        #expect(throws: Error.self) { _ = try ClientCommand.Set.parse(["--max-image-mb", "0"]) }
        let parsed = try? ClientCommand.Set.parse([
            "--host", "gay",
            "--cache-limit", "25",
            "--cache-policy", "all",
            "--encrypt-cache", "true",
            "--restrict-images", "false",
            "--max-image-mb", "50",
        ])
        #expect(parsed?.host == .gay)
        #expect(parsed?.cacheLimit == 25)
        #expect(parsed?.cachePolicy == .all)
        #expect(parsed?.encryptCache == true)
        #expect(parsed?.restrictImages == false)
        #expect(parsed?.maxImageMB == 50)
    }

    @Test("WorkCommand.Comment validates guest comment and pseud flag combinations")
    func commentAuthorValidation() {
        #expect(throws: Error.self) {
            _ = try WorkCommand.Comment.parse(["123", "--body", "hi", "--guest-name", "Guest"])
        }
        #expect(throws: Error.self) {
            _ = try WorkCommand.Comment.parse(["123", "--body", "hi", "--pseud", "me", "--guest-name", "Guest", "--guest-email", "g@example.com"])
        }
        let validGuest = try? WorkCommand.Comment.parse(["123", "--body", "hi", "--guest-name", "Guest", "--guest-email", "g@example.com"])
        #expect(validGuest?.guestName == "Guest")
        #expect(validGuest?.guestEmail == "g@example.com")
    }

    @Test("AccountCommand.Subscribe requires exactly one target flag")
    func subscribeValidation() {
        #expect(throws: Error.self) { _ = try AccountCommand.Subscribe.parse([]) }
        #expect(throws: Error.self) { _ = try AccountCommand.Subscribe.parse(["--work", "123", "--series", "456"]) }
        let valid = try? AccountCommand.Subscribe.parse(["--work", "123"])
        #expect(valid?.work?.id == 123)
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

        let updated = try store.update(
            host: .gay,
            bypassAdultBlock: false,
            cacheLimit: 42,
            cachePolicy: .all,
            encryptCache: true,
            restrictImagesToAO3Hosts: false,
            maxImageMB: 50
        )
        #expect(updated.host == .gay)
        #expect(updated.bypassAdultBlock == false)
        #expect(updated.cacheDiskLimitMB == 42)
        #expect(updated.cachePolicy == .all)
        #expect(updated.encryptCache == true)
        #expect(updated.restrictImagesToAO3Hosts == false)
        #expect(updated.maxImageMB == 50)
        #expect(store.load() == updated)

        try store.reset()
        #expect(store.load() == .default)
    }

    @Test("Decodes legacy config.json files missing new AO3Kit 0.5.0 fields")
    func legacyConfigDecoding() throws {
        let legacyJSON = """
        {
          "bypassAdultBlock": false,
          "cacheDiskLimitMB": 25,
          "cacheTTLSeconds": 600,
          "cullRequestsOnOutage": false
        }
        """
        let decoded = try JSONDecoder().decode(ClientConfig.self, from: Data(legacyJSON.utf8))
        #expect(decoded.bypassAdultBlock == false)
        #expect(decoded.cacheDiskLimitMB == 25)
        #expect(decoded.cacheTTLSeconds == 600)
        #expect(decoded.cullRequestsOnOutage == false)
        #expect(decoded.host == .org)
        #expect(decoded.cachePolicy == .publicOnly)
        #expect(decoded.encryptCache == false)
        #expect(decoded.restrictImagesToAO3Hosts == true)
        #expect(decoded.maxImageMB == 25)
    }
}
