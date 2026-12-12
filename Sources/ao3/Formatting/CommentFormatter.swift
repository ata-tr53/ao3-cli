//
//  CommentFormatter.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 12.12.2026.
//

import AO3Kit
import Foundation

extension Output {
    /// Renders an `AO3CommentThread` tree with indentation, author/date metadata, and optional parent context.
    func printCommentThread(_ thread: AO3CommentThread, depth: Int = 0) {
        let indent = depth == 0 ? "" : String(repeating: "  ", count: depth - 1) + style("│ ", with: .dim)
        let comment = thread.rootComment
        let author = comment.user?.displayName ?? "Anonymous"
        let date = comment.postDate.formatted(date: .abbreviated, time: .shortened)

        if comment.isDeleted {
            print("\(indent)\(style("[\(comment.id)] (deleted comment)", with: .dim))")
        } else {
            let parentBadge = comment.parent.map { " \(style("[\(Self.describeParent($0))]", with: .dim))" } ?? ""
            print("\(indent)\(style("[\(comment.id)]", with: .dim)) \(style(author, with: .cyan, .bold))  \(style(date, with: .dim))\(parentBadge)")
            let body = renderHTML(comment.contentHTML)
            for line in body.split(separator: "\n", omittingEmptySubsequences: false) {
                print("\(indent)  \(line)")
            }
        }

        if let replies = thread.replies {
            for reply in replies {
                printCommentThread(reply, depth: depth + 1)
            }
        }
    }

    private static func describeParent(_ parent: AO3CommentParent) -> String {
        switch parent {
        case .chapter(let link):
            return link.name.isEmpty ? "Chapter \(link.index)" : link.name
        case .work(let id, let title):
            return title.isEmpty ? "Work #\(id)" : title
        case .adminPost(let id, let title):
            return title.isEmpty ? "Admin Post #\(id)" : title
        case .tag(let name):
            return "Tag: \(name)"
        }
    }
}
