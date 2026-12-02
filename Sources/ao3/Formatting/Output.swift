//
//  Output.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
import Foundation

struct Output: Sendable {
    enum Style: String, Sendable {
        case reset = "\u{001B}[0m"
        case bold = "\u{001B}[1m"
        case dim = "\u{001B}[2m"
        case italic = "\u{001B}[3m"
        case underline = "\u{001B}[4m"
        case strikethrough = "\u{001B}[9m"
        case red = "\u{001B}[31m"
        case green = "\u{001B}[32m"
        case yellow = "\u{001B}[33m"
        case cyan = "\u{001B}[36m"
    }

    let format: OutputFormat
    let isVerbose: Bool
    let useStdoutColor: Bool
    let useStderrColor: Bool

    init(options: GlobalOptions) {
        self.format = options.format
        self.isVerbose = options.verbose

        let env = ProcessInfo.processInfo.environment
        let colorDisabled = options.noColor
            || env["NO_COLOR"] != nil
            || env["TERM"] == "dumb"

        self.useStdoutColor = !colorDisabled && isatty(STDOUT_FILENO) != 0
        self.useStderrColor = !colorDisabled && isatty(STDERR_FILENO) != 0
    }

    // MARK: - Styling

    /// Wraps text in ANSI escape codes only when color is active for stdout.
    func style(_ text: String, with styles: Style...) -> String {
        apply(styles, to: text, enabled: useStdoutColor)
    }

    /// Wraps text in ANSI escape codes only when color is active for stderr.
    func styleStderr(_ text: String, with styles: Style...) -> String {
        apply(styles, to: text, enabled: useStderrColor)
    }

    private func apply(_ styles: [Style], to text: String, enabled: Bool) -> String {
        guard enabled, !styles.isEmpty else { return text }
        let prefix = styles.map(\.rawValue).joined()
        return "\(prefix)\(text)\(Style.reset.rawValue)"
    }

    // MARK: - stdout (Primary Data)

    /// Writes primary human-readable output to stdout.
    func print(_ text: String = "") {
        write("\(text)\n", to: .standardOutput)
    }

    /// Renders an HTML fragment to ANSI-styled text (respecting TTY and --no-color).
    func renderHTML(_ html: String) -> String {
        HTMLRenderer(output: self).render(html)
    }

    /// Renders an HTML fragment and writes it to stdout.
    func printHTML(_ html: String) {
        print(renderHTML(html))
    }

    /// Encodes any Encodable value as formatted JSON to stdout.
    func printJSON<T: Encodable>(_ value: T) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601

        let data = try encoder.encode(value)
        FileHandle.standardOutput.write(data)
        write("\n", to: .standardOutput)
    }

    // MARK: - stderr (Diagnostics, Warnings & Errors)

    /// Writes diagnostic output to stderr only when --verbose is enabled.
    func log(_ message: String) {
        guard isVerbose else { return }
        let prefix = styleStderr("[debug]", with: .dim)
        write("\(prefix) \(message)\n", to: .standardError)
    }

    /// Writes non-fatal warnings (e.g., rate-limit backoffs) to stderr.
    func warn(_ message: String) {
        let prefix = styleStderr("warning:", with: .yellow, .bold)
        write("\(prefix) \(message)\n", to: .standardError)
    }

    /// Writes formatted error messages to stderr.
    func error(_ message: String) {
        let prefix = styleStderr("error:", with: .red, .bold)
        write("\(prefix) \(message)\n", to: .standardError)
    }

    /// Updates a single in-place status line on stderr when connected to an interactive terminal.
    func progress(_ message: String) {
        guard isatty(STDERR_FILENO) != 0 else { return }
        let styled = styleStderr(message, with: .dim)
        write("\r\u{001B}[2K\(styled)", to: .standardError)
    }

    /// Clears the in-place progress line on stderr before printing final stdout results.
    func clearProgress() {
        guard isatty(STDERR_FILENO) != 0 else { return }
        write("\r\u{001B}[2K", to: .standardError)
    }

    private func write(_ string: String, to handle: FileHandle) {
        handle.write(Data(string.utf8))
    }
}
