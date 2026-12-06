//
//  UserAvatar.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Foundation

// MARK: - ao3 user avatar

extension UserCommand {
    struct Avatar: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "avatar",
            abstract: "Download a user's profile avatar image."
        )

        @OptionGroup var global: GlobalOptions

        @Argument(help: "AO3 username or profile URL.")
        var user: UserTarget

        @Option(name: [.short, .long], help: "Destination file path, directory, or '-' to write raw bytes to stdout.")
        var output: String?

        @Flag(name: .long, help: "Overwrite the destination file if it already exists.")
        var force: Bool = false

        @Flag(name: [.short, .long], help: "Ignore cached profile/image data.")
        var refresh: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)
            let strategy: AO3CacheFallbackStrategy = refresh ? .bypassCache : .useCache

            do {
                out.log("Fetching profile for \(user.username)...")
                let profile = try await AO3Client.shared.users.profile(
                    for: user.username,
                    fallbackStrategy: strategy
                ).value

                out.log("Downloading avatar image...")
                let data = try await AO3Client.shared.images.iconData(
                    for: profile,
                    fallbackStrategy: strategy
                )

                if output == "-" {
                    FileHandle.standardOutput.write(data)
                    return
                }

                let ext = {
                    let raw = profile.profilePicture.url?.pathExtension.lowercased() ?? ""
                    return raw.isEmpty ? "png" : raw
                }()
                let safeUser = user.username
                    .replacingOccurrences(of: "/", with: "_")
                    .replacingOccurrences(of: ":", with: "_")
                let defaultFilename = "\(safeUser)-avatar.\(ext)"

                let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
                let destinationURL: URL
                if let output, !output.isEmpty {
                    let expanded = (output as NSString).expandingTildeInPath
                    let target = URL(fileURLWithPath: expanded, relativeTo: cwd).standardizedFileURL
                    var isDir: ObjCBool = false
                    if FileManager.default.fileExists(atPath: target.path, isDirectory: &isDir), isDir.boolValue {
                        destinationURL = target.appendingPathComponent(defaultFilename)
                    } else {
                        destinationURL = target
                    }
                } else {
                    destinationURL = cwd.appendingPathComponent(defaultFilename)
                }

                if FileManager.default.fileExists(atPath: destinationURL.path), !force {
                    out.error("File already exists at \(destinationURL.path). Pass --force to overwrite.")
                    throw ExitCode.failure
                }

                let parentDir = destinationURL.deletingLastPathComponent()
                try FileManager.default.createDirectory(at: parentDir, withIntermediateDirectories: true)
                try data.write(to: destinationURL, options: .atomic)

                switch global.format {
                case .json:
                    struct Payload: Encodable {
                        let username: String
                        let bytes: Int
                        let path: String
                    }
                    try out.printJSON(Payload(username: user.username, bytes: data.count, path: destinationURL.path))
                case .text:
                    let size = ByteCountFormatter.string(fromByteCount: Int64(data.count), countStyle: .file)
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
    }
}
