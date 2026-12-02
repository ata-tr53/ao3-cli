//
//  ClientConfig.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import Foundation

struct ClientConfig: Codable, Sendable, Equatable {
    var bypassAdultBlock: Bool
    var cullRequestsOnOutage: Bool
    var cacheTTLSeconds: Double
    var cacheDiskLimitMB: Int

    static let `default` = ClientConfig(
        bypassAdultBlock: true,
        cullRequestsOnOutage: true,
        cacheTTLSeconds: 360,
        cacheDiskLimitMB: 10
    )

    var cacheDiskLimitBytes: Int { cacheDiskLimitMB * 1024 * 1024 }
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
        bypassAdultBlock: Bool? = nil,
        cullOnOutage: Bool? = nil,
        cacheTTL: Double? = nil,
        cacheLimit: Int? = nil
    ) throws -> ClientConfig {
        var config = self.load()
        config.bypassAdultBlock = bypassAdultBlock ?? config.bypassAdultBlock
        config.cullRequestsOnOutage = cullOnOutage ?? config.cullRequestsOnOutage
        config.cacheTTLSeconds = cacheTTL ?? config.cacheTTLSeconds
        config.cacheDiskLimitMB = cacheLimit ?? config.cacheDiskLimitMB
        try self.save(config)
        return config
    }

    func reset() throws {
        if FileManager.default.fileExists(atPath: configFileURL.path) {
            try FileManager.default.removeItem(at: configFileURL)
        }
    }
}
