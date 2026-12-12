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
    static let cacheEncryptionKeychainService = "ao3-cli"
    static let cacheEncryptionKeychainAccount = "cache-encryption-key"

    static let shared: AO3Client = {
        let clientConfig = ClientConfigStore.shared.load()
        let sessionConfig = URLSessionConfiguration.default
        sessionConfig.httpCookieStorage = cookieStorage
        _ = try? SessionStore.shared.restoreCookies(into: cookieStorage)

        let cacheEncryption: AO3CacheEncryptionConfig
        if clientConfig.encryptCache {
            cacheEncryption = (try? .cryptoKit(
                keychainAccount: cacheEncryptionKeychainAccount,
                keychainService: cacheEncryptionKeychainService,
                obfuscateFileNames: true
            )) ?? .none
        } else {
            cacheEncryption = .none
        }

        return AO3Client(
            session: URLSession(configuration: sessionConfig),
            userAgent: AO3UserAgent(
                appName: "ao3-cli",
                appVersion: AO3CLI.configuration.version,
                contact: "https://github.com/ata-tr53/ao3-cli"
            ),
            host: clientConfig.host.ao3Value,
            bypassAdultBlock: clientConfig.bypassAdultBlock,
            cache: .init(
                defaultTTL: clientConfig.cacheTTLSeconds,
                storageStrategy: .diskOnly(clientConfig.cachePolicy.ao3Value),
                expirationStrategy: .keepUntilReplaced,
                memoryCountLimit: 0,
                diskByteLimit: clientConfig.cacheDiskLimitBytes,
                encryption: cacheEncryption
            ),
            imageStore: .init(
                storageStrategy: .memoryOnly,
                memoryCountLimit: 0,
                diskByteLimit: 0
            ),
            cullRequestsOnOutage: clientConfig.cullRequestsOnOutage,
            restrictImagesToAO3Hosts: clientConfig.restrictImagesToAO3Hosts,
            maxImageBytes: clientConfig.maxImageBytes
        )
    }()
}
