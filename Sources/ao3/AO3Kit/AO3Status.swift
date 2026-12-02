//
//  AO3Status.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit

extension AO3OperationalStatus {
    
    var display: (text: String, style: Output.Style) {
        switch self {
        case .operational: return ("Operational", .green)
        case .degradedPerformance: return ("Degraded Performance", .yellow)
        case .underMaintenance: return ("Under Maintenance", .cyan)
        case .notOperational: return ("Not Operational", .red)
        case .unknown: return ("Unknown", .dim)
        }
    }
    
}
