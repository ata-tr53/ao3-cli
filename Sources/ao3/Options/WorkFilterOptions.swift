//
//  WorkFilterOptions.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser

// MARK: - CLI-Friendly Filter Enums

enum CLIRating: String, ExpressibleByArgument, CaseIterable, Sendable {
    case notRated = "not-rated"
    case general = "general"
    case teen = "teen"
    case mature = "mature"
    case explicit = "explicit"

    var ao3Value: AO3ContentRating {
        switch self {
        case .notRated: return .notGiven
        case .general: return .generalAudiences
        case .teen: return .teenAndUpAudiences
        case .mature: return .mature
        case .explicit: return .explicit
        }
    }
}

enum CLIWarning: String, ExpressibleByArgument, CaseIterable, Sendable {
    case creatorChoseNotToWarn = "cntw"
    case noWarnings = "none"
    case violence = "violence"
    case majorDeath = "major-death"
    case nonCon = "non-con"
    case underage = "underage"

    var ao3Value: AO3ContentWarning {
        switch self {
        case .creatorChoseNotToWarn: return .noArchiveWarnings
        case .noWarnings: return .noWarningsApply
        case .violence: return .graphic
        case .majorDeath: return .majorDeath
        case .nonCon: return .nonCon
        case .underage: return .underage
        }
    }
}

enum CLICategory: String, ExpressibleByArgument, CaseIterable, Sendable {
    case gen
    case fm = "f/m"
    case mm = "m/m"
    case ff = "f/f"
    case multi
    case other

    var ao3Value: AO3RelationshipCategory {
        switch self {
        case .gen: return .gen
        case .fm: return .fxm
        case .mm: return .mxm
        case .ff: return .fxf
        case .multi: return .multi
        case .other: return .other
        }
    }
}

enum CLISortColumn: String, ExpressibleByArgument, CaseIterable, Sendable {
    case bestMatch = "best-match"
    case author
    case title
    case posted
    case updated
    case words
    case hits
    case kudos
    case comments
    case bookmarks

    var ao3Value: AO3WorkSearchFilter.SortColumn {
        switch self {
        case .bestMatch: return .bestMatch
        case .author: return .author
        case .title: return .title
        case .posted: return .datePosted
        case .updated: return .dateUpdated
        case .words: return .wordCount
        case .hits: return .hits
        case .kudos: return .kudos
        case .comments: return .comments
        case .bookmarks: return .bookmarks
        }
    }
}

enum CLISortDirection: String, ExpressibleByArgument, CaseIterable, Sendable {
    case asc
    case desc

    var ao3Value: AO3WorkSearchFilter.SortDirection {
        switch self {
        case .asc: return .ascending
        case .desc: return .descending
        }
    }
}

// MARK: - Reusable Work Filter OptionGroup

struct WorkFilterOptions: ParsableArguments {
    @Option(name: .long, help: "Filter by title.")
    var title: String?

    @Option(name: .long, help: "Filter by creator/author.")
    var creator: String?

    @Option(name: .long, help: "Include fandom (repeatable).")
    var fandom: [String] = []

    @Option(name: .long, help: "Include character (repeatable).")
    var character: [String] = []

    @Option(name: .long, help: "Include relationship (repeatable).")
    var relationship: [String] = []

    @Option(name: .long, help: "Include additional tag (repeatable).")
    var tag: [String] = []

    @Option(name: .long, help: "Exclude tag (repeatable).")
    var excludeTag: [String] = []

    @Option(name: .long, help: "Require content rating.")
    var rating: CLIRating?

    @Option(name: .long, help: "Exclude content rating (repeatable).")
    var excludeRating: [CLIRating] = []

    @Option(name: .long, help: "Include archive warning (repeatable).")
    var warning: [CLIWarning] = []

    @Option(name: .long, help: "Exclude archive warning (repeatable).")
    var excludeWarning: [CLIWarning] = []

    @Option(name: .long, help: "Include relationship category (repeatable).")
    var category: [CLICategory] = []

    @Option(name: .long, help: "Exclude relationship category (repeatable).")
    var excludeCategory: [CLICategory] = []

    @Flag(name: .long, help: "Only include complete works.")
    var complete: Bool = false

    @Flag(name: .long, help: "Only include works in progress.")
    var wip: Bool = false

    @Flag(name: .long, help: "Only include crossovers.")
    var onlyCrossovers: Bool = false

    @Flag(name: .long, help: "Exclude crossovers.")
    var excludeCrossovers: Bool = false

    @Flag(name: .long, help: "Only include single-chapter works.")
    var singleChapter: Bool = false

    @Option(name: .long, help: "Word count filter (e.g. '>10000' or '1000-5000').")
    var words: String?

    @Option(name: .long, help: "Language ID (e.g. 'en').")
    var language: String?

    @Option(name: .long, help: "Sort results by field.")
    var sort: CLISortColumn = .bestMatch

    @Option(name: .long, help: "Sort direction (asc or desc).")
    var direction: CLISortDirection = .desc

    mutating func validate() throws {
        if complete && wip {
            throw ValidationError("Cannot combine --complete and --wip.")
        }
        if onlyCrossovers && excludeCrossovers {
            throw ValidationError("Cannot combine --only-crossovers and --exclude-crossovers.")
        }
    }

    func makeFilter(query: String? = nil) -> AO3WorkSearchFilter {
        var filter = AO3WorkSearchFilter(
            query: query,
            title: title,
            creators: creator,
            fandoms: fandom,
            rating: rating?.ao3Value,
            sortColumn: sort.ao3Value,
            sortDirection: direction.ao3Value
        )

        if complete { filter.complete = true }
        else if wip { filter.complete = false }

        if onlyCrossovers { filter.crossovers = true }
        else if excludeCrossovers { filter.crossovers = false }

        filter.singleChapterOnly = singleChapter
        filter.wordCount = words
        filter.languageID = language

        filter.archiveWarnings = warning.map(\.ao3Value)
        filter.categories = category.map(\.ao3Value)
        filter.characters = character
        filter.relationships = relationship
        filter.additionalTags = tag

        filter.excludedRatings = excludeRating.map(\.ao3Value)
        filter.excludedWarnings = excludeWarning.map(\.ao3Value)
        filter.excludedCategories = excludeCategory.map(\.ao3Value)
        filter.excludedTags = excludeTag

        return filter
    }
}
