//
//  AO3Target.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

/// Accepts either a numeric AO3 work ID (e.g. `12345678`) or any AO3 work/chapter URL.
struct WorkTarget: ExpressibleByArgument, Sendable {
    let id: Int

    init?(argument: String) {
        let trimmed = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = Int(trimmed), id > 0 {
            self.id = id
            return
        }
        if let url = URL(string: trimmed),
           case .work(let id, _) = AO3Client.dissect(url: url) {
            self.id = id
            return
        }
        return nil
    }
}

/// Accepts either a numeric AO3 series ID or an AO3 series URL.
struct SeriesTarget: ExpressibleByArgument, Sendable {
    let id: Int

    init?(argument: String) {
        let trimmed = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        if let id = Int(trimmed), id > 0 {
            self.id = id
            return
        }
        if let url = URL(string: trimmed),
           case .series(let id, _) = AO3Client.dissect(url: url) {
            self.id = id
            return
        }
        return nil
    }
}

/// Accepts either an AO3 username or an AO3 user profile URL.
struct UserTarget: ExpressibleByArgument, Sendable {
    let username: String

    init?(argument: String) {
        let trimmed = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let url = URL(string: trimmed),
           case .user(let username, _) = AO3Client.dissect(url: url) {
            self.username = username
            return
        }

        // Reject arbitrary non-user URLs rather than treating a full URL as a username.
        if trimmed.contains("://") {
            return nil
        }

        self.username = trimmed
    }
}

/// Accepts either a tag name or an AO3 tag URL.
struct TagTarget: ExpressibleByArgument, Sendable {
    let name: String

    init?(argument: String) {
        let trimmed = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let url = URL(string: trimmed),
           case .tag(let name, _) = AO3Client.dissect(url: url) {
            self.name = name
            return
        }

        if trimmed.contains("://") {
            return nil
        }

        self.name = trimmed
    }
}

/// Accepts either a collection name or an AO3 collection URL.
struct CollectionTarget: ExpressibleByArgument, Sendable {
    let name: String

    init?(argument: String) {
        let trimmed = argument.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let url = URL(string: trimmed),
           case .collection(let name, _) = AO3Client.dissect(url: url) {
            self.name = name
            return
        }

        if trimmed.contains("://") {
            return nil
        }

        self.name = trimmed
    }
}
