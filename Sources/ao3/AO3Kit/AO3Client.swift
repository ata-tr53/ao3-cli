//
//  AO3Client.swift
//  ao3-cli
//
//  Created by İsmail Ata Bayraktutan on 1.12.2026.
//

import AO3Kit
import Foundation

extension AO3Client {
    static let cookieStorage: HTTPCookieStorage = .shared

    static let shared: AO3Client = {
        let clientConfig = ClientConfigStore.shared.load()
        let sessionConfig = URLSessionConfiguration.default
        sessionConfig.httpCookieStorage = cookieStorage
        _ = try? SessionStore.shared.restoreCookies(into: cookieStorage)

        return AO3Client(
            session: URLSession(configuration: sessionConfig),
            userAgent: "ao3-cli/\(AO3CLI.configuration.version) AO3Kit/\(AO3Client.version) (Compatible; iOS/macOS)",
            bypassAdultBlock: clientConfig.bypassAdultBlock,
            cache: .init(
                defaultTTL: clientConfig.cacheTTLSeconds,
                storageStrategy: .diskOnly,
                expirationStrategy: .keepUntilReplaced,
                memoryCountLimit: 0,
                diskByteLimit: clientConfig.cacheDiskLimitBytes
            ),
            imageStore: .init(
                storageStrategy: .memoryOnly,
                memoryCountLimit: 0,
                diskByteLimit: 0
            ),
            cullRequestsOnOutage: clientConfig.cullRequestsOnOutage
        )
    }()
}
