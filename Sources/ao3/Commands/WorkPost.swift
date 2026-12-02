//
//  WorkPost.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 2.12.2026.
//

import AO3Kit
import ArgumentParser
import Darwin
import Foundation

// MARK: - Shared Work Draft OptionGroup

struct WorkDraftOptions: ParsableArguments {
    @Option(name: .long, help: "Work title (overrides frontmatter 'title').")
    var title: String?

    @Option(name: .long, help: "Fandom tag (repeatable; overrides frontmatter 'fandoms').")
    var fandom: [String] = []

    @Option(name: .long, help: "Content rating (not-rated, general, teen, mature, explicit).")
    var rating: CLIRating?

    @Option(name: .long, help: "Archive warning (repeatable; overrides frontmatter 'warnings').")
    var warning: [CLIWarning] = []

    @Option(name: .long, help: "Relationship category (repeatable; overrides frontmatter 'categories').")
    var category: [CLICategory] = []

    @Option(name: .long, help: "Relationship tag (repeatable; overrides frontmatter 'relationships').")
    var relationship: [String] = []

    @Option(name: .long, help: "Character tag (repeatable; overrides frontmatter 'characters').")
    var character: [String] = []

    @Option(name: .long, help: "Additional tag (repeatable; overrides frontmatter 'tags').")
    var tag: [String] = []

    @Option(name: .long, help: "Work summary (overrides frontmatter 'summary').")
    var summary: String?

    @Option(name: .long, help: "Beginning author notes (overrides frontmatter 'notes').")
    var notes: String?

    @Option(name: .long, help: "End notes (overrides frontmatter 'end_notes').")
    var endNotes: String?

    @Option(name: .long, help: "Pseud name to credit (repeatable).")
    var pseud: [String] = []

    @Flag(name: .long, help: "Restrict work to registered AO3 users only.")
    var restricted: Bool = false

    @Flag(name: .long, help: "Treat file body as raw HTML even if extension is .md or .txt.")
    var rawHTML: Bool = false

    @Flag(name: .long, help: "Parse and preview the resolved payload without posting to AO3.")
    var dryRun: Bool = false

    func buildDraft(from file: String, saveAsDraft: Bool, out: Output) throws -> (draft: AO3WorkDraft, wordCount: Int) {
        let doc = try LocalDocument.load(path: file, rawHTML: rawHTML)

        guard let resolvedTitle = title ?? doc.value(for: "title"), !resolvedTitle.isEmpty else {
            out.error("Missing work title. Pass --title or set 'title:' in frontmatter.")
            throw ExitCode.validationFailure
        }

        let resolvedFandoms = !fandom.isEmpty ? fandom : doc.list(for: "fandoms")
        guard !resolvedFandoms.isEmpty else {
            out.error("At least one fandom is required. Pass --fandom or set 'fandoms:' in frontmatter.")
            throw ExitCode.validationFailure
        }

        guard !doc.bodyHTML.isEmpty else {
            out.error("Work body cannot be empty.")
            throw ExitCode.validationFailure
        }

        let resolvedRating: AO3ContentRating = if let rating {
            rating.ao3Value
        } else if let fmRating = doc.value(for: "rating"), let parsed = CLIRating(argument: fmRating.lowercased()) {
            parsed.ao3Value
        } else {
            .notGiven
        }

        let frontmatterWarnings = doc.list(for: "warnings").compactMap { CLIWarning(argument: $0.lowercased())?.ao3Value }
        let resolvedWarnings: [AO3ContentWarning] = if !warning.isEmpty {
            warning.map(\.ao3Value)
        } else if !frontmatterWarnings.isEmpty {
            frontmatterWarnings
        } else {
            [.noArchiveWarnings]
        }

        let resolvedCategories: [AO3RelationshipCategory] = if !category.isEmpty {
            category.map(\.ao3Value)
        } else {
            doc.list(for: "categories").compactMap { CLICategory(argument: $0.lowercased())?.ao3Value }
        }

        let draft = AO3WorkDraft(
            title: resolvedTitle,
            chapterContent: doc.bodyHTML,
            fandoms: resolvedFandoms,
            rating: resolvedRating,
            archiveWarnings: resolvedWarnings,
            categories: resolvedCategories,
            relationships: !relationship.isEmpty ? relationship : doc.list(for: "relationships"),
            characters: !character.isEmpty ? character : doc.list(for: "characters"),
            additionalTags: !tag.isEmpty ? tag : doc.list(for: "tags"),
            summary: summary ?? doc.value(for: "summary") ?? "",
            notes: notes ?? doc.value(for: "notes") ?? "",
            endNotes: endNotes ?? doc.value(for: "end_notes") ?? "",
            isRestricted: restricted,
            pseudNames: !pseud.isEmpty ? pseud : doc.list(for: "pseuds"),
            saveAsDraft: saveAsDraft
        )
        return (draft, doc.wordCount)
    }

    func printDryRun(draft: AO3WorkDraft, wordCount: Int, label: String, out: Output) throws {
        switch out.format {
        case .json:
            try out.printJSON(draft)
        case .text:
            let badge = out.style(label, with: .yellow, .bold)
            out.print("\(badge)  \(out.style(draft.title, with: .bold))")
            out.print("  \(out.style("Fandoms:", with: .bold)) \(draft.fandoms.joined(separator: ", "))")
            out.print("  \(out.style("Rating:", with: .bold)) \(String(localized: draft.rating.displayName))  •  \(wordCount.formatted()) words")
            if !draft.additionalTags.isEmpty {
                out.print("  \(out.style("Tags:", with: .bold)) \(draft.additionalTags.joined(separator: ", "))")
            }
            out.print()
            out.print(out.style("Body Preview", with: .bold, .underline))
            out.printHTML(draft.chapterContent)
        }
    }
}

// MARK: - ao3 work post

extension WorkCommand {
    struct Post: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "post",
            abstract: "Create a new AO3 work from a local file (saves as draft by default)."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var draftOptions: WorkDraftOptions

        @Argument(help: "Path to a local .md, .txt, or .html file (or '-' to read from stdin).")
        var file: String

        @Flag(name: .long, help: "Publish immediately instead of saving as an AO3 draft.")
        var publish: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)

            do {
                let (draft, wordCount) = try draftOptions.buildDraft(
                    from: file,
                    saveAsDraft: !publish,
                    out: out
                )

                if draftOptions.dryRun {
                    let label = publish ? "PUBLISH (dry-run)" : "DRAFT (dry-run)"
                    try draftOptions.printDryRun(draft: draft, wordCount: wordCount, label: label, out: out)
                    return
                }

                guard AO3Client.shared.account.isLoggedIn else {
                    out.error("Not logged in. Run 'ao3 auth login' first.")
                    throw ExitCode.failure
                }

                out.log("\(publish ? "Publishing" : "Saving draft") '\(draft.title)' to AO3...")
                let createdID = try await AO3Client.shared.works.create(draft)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let workID: Int?
                        let title: String
                        let published: Bool
                    }
                    try out.printJSON(Payload(workID: createdID, title: draft.title, published: publish))
                case .text:
                    let badge = out.style(publish ? "Published" : "Draft saved", with: .green, .bold)
                    let idSuffix = createdID.map { " (work #\($0))" } ?? ""
                    out.print("\(badge): \(out.style(draft.title, with: .bold))\(idSuffix)")
                }
            } catch let exitCode as ExitCode {
                throw exitCode
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 work update

extension WorkCommand {
    struct Update: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "update",
            abstract: "Update an existing AO3 work from a local file."
        )

        @OptionGroup var global: GlobalOptions
        @OptionGroup var draftOptions: WorkDraftOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Argument(help: "Path to a local .md, .txt, or .html file (or '-' to read from stdin).")
        var file: String

        mutating func run() async throws {
            let out = Output(options: global)

            do {
                let (draft, wordCount) = try draftOptions.buildDraft(
                    from: file,
                    saveAsDraft: false,
                    out: out
                )

                if draftOptions.dryRun {
                    try draftOptions.printDryRun(
                        draft: draft,
                        wordCount: wordCount,
                        label: "UPDATE #\(work.id) (dry-run)",
                        out: out
                    )
                    return
                }

                guard AO3Client.shared.account.isLoggedIn else {
                    out.error("Not logged in. Run 'ao3 auth login' first.")
                    throw ExitCode.failure
                }

                out.log("Updating work \(work.id)...")
                try await AO3Client.shared.works.update(workID: work.id, draft: draft)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let workID: Int
                        let title: String
                        let updated: Bool
                    }
                    try out.printJSON(Payload(workID: work.id, title: draft.title, updated: true))
                case .text:
                    let badge = out.style("Updated", with: .green, .bold)
                    out.print("\(badge) work #\(work.id): \(out.style(draft.title, with: .bold))")
                }
            } catch let exitCode as ExitCode {
                throw exitCode
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 work post-draft

extension WorkCommand {
    struct PostDraft: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "post-draft",
            abstract: "Publish an existing unpublished AO3 work draft."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 draft work ID or URL (shown by 'ao3 account drafts').")
        var work: WorkTarget

        @Flag(name: [.short, .long], help: "Skip interactive confirmation prompt.")
        var yes: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            guard AO3Client.shared.account.isLoggedIn else {
                out.error("Not logged in. Run 'ao3 auth login' first.")
                throw ExitCode.failure
            }

            if !yes {
                guard isatty(STDIN_FILENO) != 0 else {
                    out.error("Refusing to publish draft #\(work.id) without a terminal. Pass --yes to confirm.")
                    throw ExitCode.validationFailure
                }
                guard out.confirm("Publish draft work #\(work.id) publicly on AO3?") else {
                    out.print(out.style("Cancelled.", with: .dim))
                    return
                }
            }

            do {
                out.log("Publishing draft work \(work.id)...")
                try await AO3Client.shared.works.postDraft(workID: work.id)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let workID: Int
                        let published: Bool
                    }
                    try out.printJSON(Payload(workID: work.id, published: true))
                case .text:
                    let badge = out.style("Published", with: .green, .bold)
                    out.print("\(badge) draft work #\(work.id).")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 work add-chapter

extension WorkCommand {
    struct AddChapter: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "add-chapter",
            abstract: "Append a new chapter to an existing work from a local file (saves as draft by default)."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "Numeric AO3 work ID or AO3 work URL.")
        var work: WorkTarget

        @Argument(help: "Path to a local .md, .txt, or .html file (or '-' to read from stdin).")
        var file: String

        @Option(name: .long, help: "Chapter title (overrides frontmatter 'title').")
        var title: String?

        @Option(name: .long, help: "Chapter summary (overrides frontmatter 'summary').")
        var summary: String?

        @Option(name: .long, help: "Chapter beginning notes (overrides frontmatter 'notes').")
        var notes: String?

        @Option(name: .long, help: "Chapter end notes (overrides frontmatter 'end_notes').")
        var endNotes: String?

        @Flag(name: .long, help: "Treat file body as raw HTML even if extension is .md or .txt.")
        var rawHTML: Bool = false

        @Flag(name: .long, help: "Publish the chapter immediately instead of saving as a draft.")
        var publish: Bool = false

        @Flag(name: .long, help: "Parse and preview the chapter without posting to AO3.")
        var dryRun: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)

            do {
                let doc = try LocalDocument.load(path: file, rawHTML: rawHTML)
                guard !doc.bodyHTML.isEmpty else {
                    out.error("Chapter body cannot be empty.")
                    throw ExitCode.validationFailure
                }

                let draft = AO3ChapterDraft(
                    content: doc.bodyHTML,
                    title: title ?? doc.value(for: "title") ?? "",
                    summary: summary ?? doc.value(for: "summary") ?? "",
                    notes: notes ?? doc.value(for: "notes") ?? "",
                    endNotes: endNotes ?? doc.value(for: "end_notes") ?? "",
                    saveAsDraft: !publish
                )

                if dryRun {
                    switch global.format {
                    case .json:
                        try out.printJSON(draft)
                    case .text:
                        let mode = draft.saveAsDraft
                            ? out.style("DRAFT (dry-run)", with: .yellow, .bold)
                            : out.style("PUBLISH (dry-run)", with: .cyan, .bold)
                        let heading = draft.title.isEmpty ? "Untitled Chapter" : draft.title
                        out.print("\(mode)  Work #\(work.id) — \(out.style(heading, with: .bold)) (\(doc.wordCount.formatted()) words)")
                        out.print()
                        out.printHTML(draft.content)
                    }
                    return
                }

                guard AO3Client.shared.account.isLoggedIn else {
                    out.error("Not logged in. Run 'ao3 auth login' first.")
                    throw ExitCode.failure
                }

                out.log("Uploading chapter to work \(work.id)...")
                try await AO3Client.shared.works.addChapter(toWorkID: work.id, draft: draft)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let workID: Int
                        let title: String
                        let published: Bool
                    }
                    try out.printJSON(Payload(workID: work.id, title: draft.title, published: publish))
                case .text:
                    let badge = out.style(publish ? "Chapter published" : "Chapter draft saved", with: .green, .bold)
                    out.print("\(badge) on work \(work.id).")
                }
            } catch let exitCode as ExitCode {
                throw exitCode
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
