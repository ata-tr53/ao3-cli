//
//  PaginationRunner.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

/// Centralizes single-page vs `--all` pagination, live stderr progress, JSON/text dispatch,
/// and consistent error handling across all paginated CLI commands.
enum PaginationRunner {
    static func run<Item: Codable & Sendable & AO3Response>(
        global: GlobalOptions,
        pagination: PaginationOptions,
        fetchPage: (_ page: Int) async throws -> AO3Loaded<AO3PaginatedResult<Item>>,
        fetchAll: (
            _ maxPages: AO3PageLimit,
            _ progress: @escaping @Sendable (_ current: Int, _ total: Int) -> Void
        ) async throws -> AO3Loaded<[Item]>,
        renderText: (_ items: [Item], _ pageInfo: (current: Int, total: Int)?, _ out: Output) -> Void
    ) async throws {
        let out = Output(options: global)

        do {
            if pagination.all {
                let limit: AO3PageLimit = pagination.maxPages.map(AO3PageLimit.pages) ?? .unlimited
                out.log("Fetching all pages...")
                let loaded = try await fetchAll(limit) { current, total in
                    out.progress("Fetching page \(current) of \(total)...")
                }
                out.clearProgress()
                logProvenance(loaded.source, to: out)

                switch global.format {
                case .json:
                    try out.printJSON(loaded.value)
                case .text:
                    renderText(loaded.value, nil, out)
                }
            } else {
                out.log("Fetching page \(pagination.page)...")
                let loaded = try await fetchPage(pagination.page)
                logProvenance(loaded.source, to: out)
                let result = loaded.value

                switch global.format {
                case .json:
                    try out.printJSON(result)
                case .text:
                    renderText(result.items, (result.currentPage, result.totalPages), out)
                }
            }
        } catch let exitCode as ExitCode {
            out.clearProgress()
            throw exitCode
        } catch {
            out.clearProgress()
            out.error(error.localizedDescription)
            out.log(String(describing: error))
            throw ExitCode.failure
        }
    }

    private static func logProvenance(_ source: AO3DataSource, to out: Output) {
        switch source {
        case .network:
            out.log("Loaded fresh from AO3.")
        case .cache(let cachedAt, let isStale):
            let freshness = isStale ? "stale cache" : "cache"
            out.log("Loaded from \(freshness) (cached \(cachedAt.formatted(date: .abbreviated, time: .shortened))).")
        }
    }
}
