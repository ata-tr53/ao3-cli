// The Swift Programming Language
// https://docs.swift.org/swift-book

import ArgumentParser

@main
struct AO3CLI: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "ao3",
        abstract: "Command-line interface for Archive of Our Own powered by AO3Kit.",
        version: "0.2.0",
        subcommands: [
            StatusCommand.self,
            AuthCommand.self,
            ClientCommand.self,
            InspectCommand.self,
            WorkCommand.self,
            CommentCommand.self,
            SearchCommand.self,
            UserCommand.self,
            TagCommand.self,
            SeriesCommand.self,
            CollectionCommand.self,
            AccountCommand.self,
            BookmarkCommand.self,
            SkinCommand.self,
            NewsCommand.self,
            BrowseCommand.self,
        ]
    )
}
