//
//  ClientConfig.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

/// CLI-local wrapper for `AO3DiskCachePolicy` to avoid retroactive `ExpressibleByArgument` conformances.
enum CLICachePolicy: String, Codable, ExpressibleByArgument, CaseIterable, Sendable, Equatable {
    case publicOnly = "public-only"
    case all = "all"

    var ao3Value: AO3DiskCachePolicy {
        switch self {
        case .publicOnly: return .publicOnly
        case .all: return .all
        }
    }
}

/// CLI-local wrapper for usable `AO3Host` mirrors. Accepts either short aliases (`org`, `com`, `net`, `gay`, `transformativeworks`)
/// or full hostnames (`archiveofourown.org`, `archiveofourown.gay`, etc.).
enum CLIHost: String, Codable, ExpressibleByArgument, CaseIterable, Sendable, Equatable {
    case org = "archiveofourown.org"
    case com = "archiveofourown.com"
    case net = "archiveofourown.net"
    case gay = "archiveofourown.gay"
    case transformativeworks = "archive.transformativeworks.org"

    init?(argument: String) {
        let normalized = argument.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "org", "main", "archiveofourown.org":
            self = .org
        case "com", "archiveofourown.com":
            self = .com
        case "net", "archiveofourown.net":
            self = .net
        case "gay", "archiveofourown.gay":
            self = .gay
        case "transformativeworks", "otw", "archive.transformativeworks.org":
            self = .transformativeworks
        default:
            return nil
        }
    }

    var ao3Value: AO3Host {
        switch self {
        case .org: return .org
        case .com: return .com
        case .net: return .net
        case .gay: return .gay
        case .transformativeworks: return .transformativeworks
        }
    }
}

struct ClientConfig: Codable, Sendable, Equatable {
    var host: CLIHost
    var bypassAdultBlock: Bool
    var cullRequestsOnOutage: Bool
    var cacheTTLSeconds: Double
    var cacheDiskLimitMB: Int
    var cachePolicy: CLICachePolicy
    var encryptCache: Bool
    var restrictImagesToAO3Hosts: Bool
    var maxImageMB: Int

    static let `default` = ClientConfig(
        host: .org,
        bypassAdultBlock: true,
        cullRequestsOnOutage: true,
        cacheTTLSeconds: 360,
        cacheDiskLimitMB: 10,
        cachePolicy: .publicOnly,
        encryptCache: false,
        restrictImagesToAO3Hosts: true,
        maxImageMB: 25
    )

    var cacheDiskLimitBytes: Int { cacheDiskLimitMB * 1024 * 1024 }
    var maxImageBytes: Int { maxImageMB * 1024 * 1024 }

    init(
        host: CLIHost = .org,
        bypassAdultBlock: Bool = true,
        cullRequestsOnOutage: Bool = true,
        cacheTTLSeconds: Double = 360,
        cacheDiskLimitMB: Int = 10,
        cachePolicy: CLICachePolicy = .publicOnly,
        encryptCache: Bool = false,
        restrictImagesToAO3Hosts: Bool = true,
        maxImageMB: Int = 25
    ) {
        self.host = host
        self.bypassAdultBlock = bypassAdultBlock
        self.cullRequestsOnOutage = cullRequestsOnOutage
        self.cacheTTLSeconds = cacheTTLSeconds
        self.cacheDiskLimitMB = cacheDiskLimitMB
        self.cachePolicy = cachePolicy
        self.encryptCache = encryptCache
        self.restrictImagesToAO3Hosts = restrictImagesToAO3Hosts
        self.maxImageMB = maxImageMB
    }

    /// Backward-compatible decoding so existing `config.json` files from older CLI versions load cleanly.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.default
        self.host = try container.decodeIfPresent(CLIHost.self, forKey: .host) ?? defaults.host
        self.bypassAdultBlock = try container.decodeIfPresent(Bool.self, forKey: .bypassAdultBlock) ?? defaults.bypassAdultBlock
        self.cullRequestsOnOutage = try container.decodeIfPresent(Bool.self, forKey: .cullRequestsOnOutage) ?? defaults.cullRequestsOnOutage
        self.cacheTTLSeconds = try container.decodeIfPresent(Double.self, forKey: .cacheTTLSeconds) ?? defaults.cacheTTLSeconds
        self.cacheDiskLimitMB = try container.decodeIfPresent(Int.self, forKey: .cacheDiskLimitMB) ?? defaults.cacheDiskLimitMB
        self.cachePolicy = try container.decodeIfPresent(CLICachePolicy.self, forKey: .cachePolicy) ?? defaults.cachePolicy
        self.encryptCache = try container.decodeIfPresent(Bool.self, forKey: .encryptCache) ?? defaults.encryptCache
        self.restrictImagesToAO3Hosts = try container.decodeIfPresent(Bool.self, forKey: .restrictImagesToAO3Hosts) ?? defaults.restrictImagesToAO3Hosts
        self.maxImageMB = try container.decodeIfPresent(Int.self, forKey: .maxImageMB) ?? defaults.maxImageMB
    }
}

struct ClientConfigStore: Sendable {
    static let shared = ClientConfigStore()

    private let customFileURL: URL?

    init(configFileURL: URL? = nil) {
        self.customFileURL = configFileURL
    }

    /// Follows the XDG Base Directory specification:
    /// `$XDG_CONFIG_HOME/ao3-cli/config.json`, falling back to `~/.config/ao3-cli/config.json`.
    var configFileURL: URL {
        if let customFileURL {
            return customFileURL
        }
        let env = ProcessInfo.processInfo.environment
        let baseDir: URL
        if let xdg = env["XDG_CONFIG_HOME"], !xdg.isEmpty {
            baseDir = URL(fileURLWithPath: xdg, isDirectory: true)
        } else {
            baseDir = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(".config", isDirectory: true)
        }
        return baseDir
            .appendingPathComponent("ao3-cli", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    func load() -> ClientConfig {
        guard let data = try? Data(contentsOf: configFileURL),
              let config = try? JSONDecoder().decode(ClientConfig.self, from: data) else {
            return .default
        }
        return config
    }

    func save(_ config: ClientConfig) throws {
        let dir = configFileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        // Atomic write prevents a half-written config file if the process is interrupted.
        try data.write(to: configFileURL, options: .atomic)
    }

    @discardableResult
    func update(
        host: CLIHost? = nil,
        bypassAdultBlock: Bool? = nil,
        cullOnOutage: Bool? = nil,
        cacheTTL: Double? = nil,
        cacheLimit: Int? = nil,
        cachePolicy: CLICachePolicy? = nil,
        encryptCache: Bool? = nil,
        restrictImagesToAO3Hosts: Bool? = nil,
        maxImageMB: Int? = nil
    ) throws -> ClientConfig {
        var config = self.load()
        config.host = host ?? config.host
        config.bypassAdultBlock = bypassAdultBlock ?? config.bypassAdultBlock
        config.cullRequestsOnOutage = cullOnOutage ?? config.cullRequestsOnOutage
        config.cacheTTLSeconds = cacheTTL ?? config.cacheTTLSeconds
        config.cacheDiskLimitMB = cacheLimit ?? config.cacheDiskLimitMB
        config.cachePolicy = cachePolicy ?? config.cachePolicy
        config.encryptCache = encryptCache ?? config.encryptCache
        config.restrictImagesToAO3Hosts = restrictImagesToAO3Hosts ?? config.restrictImagesToAO3Hosts
        config.maxImageMB = maxImageMB ?? config.maxImageMB
        try self.save(config)
        return config
    }

    func reset() throws {
        if FileManager.default.fileExists(atPath: configFileURL.path) {
            try FileManager.default.removeItem(at: configFileURL)
        }
    }
}
