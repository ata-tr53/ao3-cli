//
//  AuthCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import ArgumentParser
import Darwin
import Foundation

struct AuthCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "auth",
        abstract: "Manage AO3 authentication and session state.",
        subcommands: [
            Login.self,
            Logout.self,
            Status.self,
        ],
        defaultSubcommand: Status.self
    )
}

// MARK: - ao3 auth login

extension AuthCommand {
    struct Login: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "login",
            abstract: "Log in to AO3 and save your session securely in macOS Keychain."
        )

        @OptionGroup var global: GlobalOptions

        @Option(name: [.short, .long], help: "AO3 username or email.")
        var username: String?

        @Flag(name: .long, help: "Read password from stdin instead of an interactive prompt.")
        var passwordStdin: Bool = false

        @Flag(name: .long, help: "Do not request a persistent 'Remember Me' session.")
        var noRemember: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)

            let resolvedUsername = try resolveUsername(out: out)
            let resolvedPassword = try resolvePassword(out: out)

            out.log("Authenticating as \(resolvedUsername)...")

            do {
                try await AO3Client.shared.account.login(
                    username: resolvedUsername,
                    password: resolvedPassword,
                    rememberMe: !noRemember
                )
                try SessionStore.shared.saveCookies(from: AO3Client.cookieStorage)
                out.log("Saved session cookies to macOS Keychain.")

                switch global.format {
                case .json:
                    struct LoginPayload: Encodable {
                        let loggedIn: Bool
                        let username: String
                    }
                    try out.printJSON(LoginPayload(loggedIn: true, username: resolvedUsername))
                case .text:
                    let badge = out.style("Logged in", with: .green, .bold)
                    out.print("\(badge) as \(out.style(resolvedUsername, with: .bold))")
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }

        private func resolveUsername(out: Output) throws -> String {
            if let username, !username.isEmpty {
                return username
            }
            guard isatty(STDIN_FILENO) != 0 else {
                out.error("Missing username. Pass --username <name> when stdin is not interactive.")
                throw ExitCode.validationFailure
            }
            FileHandle.standardError.write(Data("Username: ".utf8))
            guard let entered = readLine(strippingNewline: true)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !entered.isEmpty else {
                out.error("Username cannot be empty.")
                throw ExitCode.validationFailure
            }
            return entered
        }

        private func resolvePassword(out: Output) throws -> String {
            let entered: String?
            if passwordStdin {
                entered = readLine(strippingNewline: true)
            } else if isatty(STDIN_FILENO) != 0 {
                entered = out.readPassword(prompt: "Password: ")
            } else {
                out.error("Cannot prompt for password without a terminal. Pass --password-stdin to pipe it.")
                throw ExitCode.validationFailure
            }

            guard let password = entered, !password.isEmpty else {
                out.error("Password cannot be empty.")
                throw ExitCode.validationFailure
            }
            return password
        }
    }
}

// MARK: - ao3 auth logout

extension AuthCommand {
    struct Logout: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "logout",
            abstract: "Log out of AO3 and remove saved session cookies."
        )

        @OptionGroup var global: GlobalOptions

        @Flag(name: .long, help: "Clear local Keychain cookies without contacting AO3.")
        var local: Bool = false

        mutating func run() async throws {
            let out = Output(options: global)

            do {
                if local {
                    out.log("Clearing local session only...")
                    AO3Client.shared.account.logout()
                } else {
                    out.log("Logging out from AO3 server...")
                    try await AO3Client.shared.account.logoutFromServer()
                }
                try SessionStore.shared.clearCookies()
                out.log("Removed session cookies from macOS Keychain.")

                switch global.format {
                case .json:
                    struct LogoutPayload: Encodable {
                        let loggedOut: Bool
                        let localOnly: Bool
                    }
                    try out.printJSON(LogoutPayload(loggedOut: true, localOnly: local))
                case .text:
                    let badge = out.style("Logged out", with: .green, .bold)
                    out.print(badge)
                }
            } catch {
                out.error(error.localizedDescription)
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}

// MARK: - ao3 auth status

extension AuthCommand {
    struct Status: AsyncParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "status",
            abstract: "Show current AO3 authentication status."
        )

        @OptionGroup var global: GlobalOptions

        mutating func run() async throws {
            let out = Output(options: global)
            let hasSession = AO3Client.shared.account.isLoggedIn

            guard hasSession else {
                switch global.format {
                case .json:
                    struct StatusPayload: Encodable {
                        let loggedIn: Bool
                        let username: String?
                    }
                    try out.printJSON(StatusPayload(loggedIn: false, username: nil))
                case .text:
                    let badge = out.style("Not logged in", with: .dim)
                    out.print("Auth Status: \(badge)")
                }
                return
            }

            do {
                out.log("Verifying active AO3 session...")
                let username = try await AO3Client.shared.account.refreshSession()

                guard let username else {
                    try? SessionStore.shared.clearCookies()
                    switch global.format {
                    case .json:
                        struct StatusPayload: Encodable {
                            let loggedIn: Bool
                            let username: String?
                        }
                        try out.printJSON(StatusPayload(loggedIn: false, username: nil))
                    case .text:
                        let badge = out.style("Session expired", with: .yellow, .bold)
                        out.print("Auth Status: \(badge) (cleared stale local cookies)")
                    }
                    return
                }

                let user = try? await AO3Client.shared.account.userLink().value
                let displayedName = user?.displayedName ?? username

                switch global.format {
                case .json:
                    struct StatusPayload: Encodable {
                        let loggedIn: Bool
                        let username: String
                        let displayedName: String
                    }
                    try out.printJSON(
                        StatusPayload(
                            loggedIn: true,
                            username: username,
                            displayedName: displayedName
                        )
                    )
                case .text:
                    let badge = out.style("Logged in", with: .green, .bold)
                    out.print("Auth Status: \(badge) as \(out.style(displayedName, with: .bold))")
                }
            } catch {
                out.warn("Saved session cookies exist, but AO3 did not confirm an active login.")
                out.log(String(describing: error))
                throw ExitCode.failure
            }
        }
    }
}
