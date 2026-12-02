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
        fetchPage: (_ page: Int) async throws -> AO3PaginatedResult<Item>,
        fetchAll: (
            _ maxPages: Int?,
            _ progress: @escaping @Sendable (_ current: Int, _ total: Int) -> Void
        ) async throws -> [Item],
        renderText: (_ items: [Item], _ pageInfo: (current: Int, total: Int)?, _ out: Output) -> Void
    ) async throws {
        let out = Output(options: global)

        do {
            if pagination.all {
                out.log("Fetching all pages...")
                let items = try await fetchAll(pagination.maxPages) { current, total in
                    out.progress("Fetching page \(current) of \(total)...")
                }
                out.clearProgress()

                switch global.format {
                case .json:
                    try out.printJSON(items)
                case .text:
                    renderText(items, nil, out)
                }
            } else {
                out.log("Fetching page \(pagination.page)...")
                let result = try await fetchPage(pagination.page)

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
}
