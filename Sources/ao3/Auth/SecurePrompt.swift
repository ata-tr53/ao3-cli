//
//  SecurePrompt.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import Darwin
import Foundation

extension Output {
    /// Prompts for a password on stderr with terminal echo disabled.
    func readPassword(prompt: String = "Password: ") -> String? {
        FileHandle.standardError.write(Data(prompt.utf8))

        var oldState = termios()
        guard tcgetattr(STDIN_FILENO, &oldState) == 0 else {
            return nil
        }

        var newState = oldState
        newState.c_lflag &= ~tcflag_t(ECHO)
        tcsetattr(STDIN_FILENO, TCSANOW, &newState)

        defer {
            tcsetattr(STDIN_FILENO, TCSANOW, &oldState)
            FileHandle.standardError.write(Data("\n".utf8))
        }

        return readLine(strippingNewline: true)
    }

    /// Asks a yes/no confirmation question on stderr (defaults to No for safety).
    func confirm(_ prompt: String) -> Bool {
        guard isatty(STDIN_FILENO) != 0 else { return false }
        let line = "\(prompt) \(styleStderr("[y/N]: ", with: .dim))"
        FileHandle.standardError.write(Data(line.utf8))

        guard let answer = readLine(strippingNewline: true)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased() else {
            return false
        }
        return answer == "y" || answer == "yes"
    }

    /// Reads all remaining UTF-8 text from stdin (used for Unix `-` input flags like `--notes -`).
    func readStdinText() throws -> String {
        let data = try FileHandle.standardInput.readToEnd() ?? Data()
        return String(decoding: data, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
