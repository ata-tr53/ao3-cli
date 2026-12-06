//
//  WorkCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

// Wrapped in a CLI-local enum instead of retroactively conforming AO3Kit's
// AO3DownloadFormat to ExpressibleByArgument (avoids Swift 6 @retroactive issues).
enum CLIDownloadFormat: String, ExpressibleByArgument, CaseIterable, Sendable {
    case epub
    case pdf
    case html
    case mobi
    case azw3

    var ao3Value: AO3DownloadFormat {
        switch self {
        case .epub: return .epub
        case .pdf: return .pdf
        case .html: return .html
        case .mobi: return .mobi
        case .azw3: return .azw3
        }
    }
}

struct WorkCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "work",
        abstract: "Inspect, read, download, and interact with AO3 works.",
        subcommands: [
            Show.self,
            Read.self,
            Download.self,
            Kudos.self,
            KudosList.self,
            Later.self,
            Comments.self,
            Comment.self,
            Post.self,
            Update.self,
            PostDraft.self,
            AddChapter.self,
            Delete.self,
            Orphan.self,
        ],
        defaultSubcommand: Show.self
    )
}

// MARK: - ao3 work show

extension WorkCommand {
    struct Show: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "show",
            abstract: "Display metadata, tags, stats, and summary for a work."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Flag(name: [.short, .long], help: "Ignore cached metadata and fetch fresh from AO3.")
        var refresh: Bool = false

        @Flag(name: .long, help: "Also list all chapter titles.")
        var chapters: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Fetching metadata for work \(work.id)...")

            do {
                let metadata = try await AO3Client.shared.works.metadata(
                    for: work.id,
                    fallbackStrategy: strategy
                ).value

                switch global.format {
                case .json:
                    try out.printJSON(metadata)
                case .text:
                    renderMetadata(metadata, showChapters: chapters, to: out)
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }

        private func renderMetadata(_ work: AO3FicMetadata, showChapters: Bool, to out: Output) {
            let authorList = work.authors.isEmpty
                ? "Anonymous"
                : work.authors.map(\.displayedName).joined(separator: ", ")

            out.print(out.style(work.displayName, with: .bold))
            out.print("by \(out.style(authorList, with: .cyan))")
            out.print()

            let expected = work.expectedChapterCount.map(String.init) ?? "?"
            let chapterProgress = "\(work.currentChapterCount)/\(expected)"
            let rating = String(localized: work.contentRating.displayName)
            let status = String(localized: work.status.displayName)

            out.print("\(out.style("Rating:", with: .bold)) \(rating)  \(out.style("Status:", with: .bold)) \(status)  \(out.style("Language:", with: .bold)) \(work.language)")

            var stats = [
                "Words: \(work.wordCount.formatted())",
                "Chapters: \(chapterProgress)",
                "Kudos: \(work.kudosCount.formatted())",
                "Bookmarks: \(work.bookmarkCount.formatted())",
                "Comments: \(work.commentCount.formatted())",
            ]
            if let hits = work.hitCount {
                stats.append("Hits: \(hits.formatted())")
            }
            out.print(out.style(stats.joined(separator: "  •  "), with: .dim))

            if !work.fandoms.isEmpty {
                out.print("\(out.style("Fandoms:", with: .bold)) \(work.fandoms.joined(separator: ", "))")
            }
            if !work.relationships.isEmpty {
                out.print("\(out.style("Relationships:", with: .bold)) \(work.relationships.joined(separator: ", "))")
            }
            if !work.characters.isEmpty {
                out.print("\(out.style("Characters:", with: .bold)) \(work.characters.joined(separator: ", "))")
            }
            if !work.additionalTags.isEmpty {
                out.print("\(out.style("Tags:", with: .bold)) \(work.additionalTags.joined(separator: ", "))")
            }

            if let summary = work.summary, !summary.isEmpty {
                out.print()
                out.print(out.style("Summary", with: .bold, .underline))
                out.printHTML(summary)
            }

            if showChapters, !work.chapters.isEmpty {
                out.print()
                out.print(out.style("Chapters (\(work.chapters.count))", with: .bold, .underline))
                for chapter in work.chapters {
                    out.print("  \(chapter.index). \(chapter.name)")
                }
            }
        }
    }
}

// MARK: - ao3 work read

extension WorkCommand {
    struct Read: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "read",
            abstract: "Render a work or specific chapter as readable terminal text."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Option(name: [.short, .long], help: "Read only a specific 1-based chapter number.")
        var chapter: Int?

        @Flag(name: [.short, .long], help: "Ignore cached chapters and fetch fresh from AO3.")
        var refresh: Bool = false

        mutating func validate() throws {
            if let chapter, chapter < 1 {
                throw ValidationError("--chapter must be at least 1.")
            }
        }

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            do {
                let chapters: [AO3Chapter]
                if let chapterNumber = chapter {
                    out.log("Fetching chapter list for work \(work.id)...")
                    let links = try await AO3Client.shared.works.chaptersList(
                        for: work.id,
                        fallbackStrategy: strategy
                    ).value
                    guard chapterNumber <= links.count else {
                        out.error("Chapter \(chapterNumber) does not exist (work has \(links.count) chapter(s)).")
                        throw ExitCode.failure
                    }
                    out.log("Fetching chapter \(chapterNumber)...")
                    let single = try await AO3Client.shared.works.chapterContent(
                        for: links[chapterNumber - 1],
                        fallbackStrategy: strategy
                    ).value
                    chapters = [single]
                } else {
                    out.log("Fetching all chapters for work \(work.id)...")
                    chapters = try await AO3Client.shared.works.allChapters(
                        for: work.id,
                        fallbackStrategy: strategy
                    ).value
                }

                switch global.format {
                case .json:
                    try out.printJSON(chapters)
                case .text:
                    for (offset, item) in chapters.enumerated() {
                        if offset > 0 {
                            out.print()
                            out.print(out.style("────────────────────────", with: .dim))
                            out.print()
                        }
                        renderChapter(item, to: out)
                    }
                }
            } catch let exitCode as ExitCode {
                throw exitCode
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }

        private func renderChapter(_ chapter: AO3Chapter, to out: Output) {
            out.print(out.style(chapter.title, with: .bold))
            if let date = chapter.publicationDate {
                out.print(out.style(date.formatted(date: .abbreviated, time: .omitted), with: .dim))
            }

            if let summary = chapter.summary, !summary.isEmpty {
                out.print()
                out.print(out.style("Chapter Summary:", with: .dim, .bold))
                out.printHTML(summary)
            }
            if let notes = chapter.notes, !notes.isEmpty {
                out.print()
                out.print(out.style("Notes:", with: .dim, .bold))
                out.printHTML(notes)
            }

            out.print()
            out.printHTML(chapter.content)

            if let endNotes = chapter.endNotes, !endNotes.isEmpty {
                out.print()
                out.print(out.style("End Notes:", with: .dim, .bold))
                out.printHTML(endNotes)
            }
        }
    }
}

// MARK: - ao3 work download

extension WorkCommand {
    struct Download: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "download",
            abstract: "Download a work as EPUB, PDF, HTML, MOBI, or AZW3."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        // Named --type (-t) rather than --format (-f) so it never collides
        // with GlobalOptions's -f / --format (text|json).
        @Option(name: [.customShort("t"), .customLong("type")], help: "Download file type (epub, pdf, html, mobi, azw3).")
        var fileType: CLIDownloadFormat = .epub

        @Option(name: [.short, .long], help: "Destination file path, directory, or '-' to write raw bytes to stdout.")
        var output: String?

        @Flag(name: .long, help: "Overwrite the destination file if it already exists.")
        var force: Bool = false

        @Flag(name: [.short, .long], help: "Ignore cached download links and fetch fresh from AO3.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache
            out.log("Downloading work \(work.id) as \(fileType.rawValue)...")

            do {
                let download = try await AO3Client.shared.works.download(
                    id: work.id,
                    format: fileType.ao3Value,
                    fallbackStrategy: strategy
                )

                // Unix convention: `-o -` streams raw binary bytes to stdout for piping.
                if output == "-" {
                    FileHandle.standardOutput.write(download.data)
                    return
                }

                let destinationURL = resolveDestinationURL(
                    requestedPath: output,
                    suggestedFilename: download.suggestedFilename,
                    fallbackName: "work-\(work.id).\(fileType.rawValue)"
                )

                if FileManager.default.fileExists(atPath: destinationURL.path), !force {
                    out.error("File already exists at \(destinationURL.path). Pass --force to overwrite.")
                    throw ExitCode.failure
                }

                let parentDir = destinationURL.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
                try download.data.write(to: destinationURL, options: .atomic)

                switch global.format {
                case .json:
                    struct DownloadPayload: Encodable {
                        let workID: Int
                        let format: String
                        let bytes: Int
                        let path: String
                    }
                    try out.printJSON(
                        DownloadPayload(
                            workID: work.id,
                            format: fileType.rawValue,
                            bytes: download.data.count,
                            path: destinationURL.path
                        )
                    )
                case .text:
                    let size = ByteCountFormatter.string(fromByteCount: Int64(download.data.count), countStyle: .file)
                    let badge = out.style("Saved", with: .green, .bold)
                    out.print("\(badge) \(destinationURL.path) (\(size))")
                }
            } catch let exitCode as ExitCode {
                throw exitCode
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }

        private func resolveDestinationURL(
            requestedPath: String?,
            suggestedFilename: String,
            fallbackName: String
        ) -> URL {
            let safeFilename = sanitizeFilename(suggestedFilename, fallback: fallbackName)
            let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)

            guard let requestedPath, !requestedPath.isEmpty else {
                return cwd.appendingPathComponent(safeFilename)
            }

            let expanded = (requestedPath as NSString).expandingTildeInPath
            let targetURL = URL(fileURLWithPath: expanded, relativeTo: cwd).standardizedFileURL

            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: targetURL.path, isDirectory: &isDir), isDir.boolValue {
                return targetURL.appendingPathComponent(safeFilename)
            }
            return targetURL
        }

        /// Prevents path traversal (e.g. `../`) or illegal `/` / `:` characters from remote filenames.
        private func sanitizeFilename(_ raw: String, fallback: String) -> String {
            let base = URL(fileURLWithPath: raw).lastPathComponent
            let cleaned = base
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: ":", with: "_")
                .trimmingCharacters(in: .whitespacesAndNewlines)

            if cleaned.isEmpty || cleaned == "." || cleaned == ".." {
                return fallback
            }
            return cleaned
        }
    }
}
