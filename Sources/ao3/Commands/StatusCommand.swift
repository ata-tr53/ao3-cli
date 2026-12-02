//
//  StatusCommand.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import ArgumentParser
import AO3Kit
import Foundation

struct StatusCommand: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "status",
        abstract: "Check current AO3 server status."
    )

    @OptionGroup var global: GlobalOptions
    
    @Flag(name: [.short, .long], help: "Ignore the cached data.")
    var refresh: Bool = false
    
    @Flag(name: [.short, .long], help: "Present the latest Incident if present.")
    var latestIncident: Bool = false

    mutating func run() async throws {
        let out = Output(options: global)
        out.log("Initializing AO3 status check...")
        
        do {
            let status: AO3SystemStatus = try await AO3Client.shared.status.currentStatus(forceRefresh: refresh)
            
            switch global.format {
            case .json:
                try out.printJSON(status)
            case .text:
                let badge = out.style(status: status)
                out.print("AO3 Status: \(badge)")
                if self.latestIncident {
                    out.print()
                    out.latestIncident(incident: status.latestIncident, status: status.status)
                }
            }
        } catch {
            out.error(error.localizedDescription)
            out.log(String(describing: error))
            throw ExitCode.failure
        }
    }
}

fileprivate extension Output {
    /// Output.style for AO3SystemStatus
    func style(status: AO3SystemStatus) -> String {
        return self.style(status.status.display.text, with: status.status.display.style, .bold)
    }
    
    func latestIncident(incident: AO3Incident?, status: AO3OperationalStatus) {
        guard let incident else {
            self.print("No Incidents Found")
            return
        }
        
        let title = self.style(incident.title, with: status.display.style, .bold)
        self.print("\(title)")
        
        let date = self.style(incident.date.formatted(date: .abbreviated, time: .shortened), with: .dim)
        self.print(date)
        
        self.print()
        
        self.printHTML(incident.content)
    }
}
