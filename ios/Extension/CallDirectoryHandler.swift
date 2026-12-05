import CallKit
import Foundation
import os
import BlockerCore

final class CallDirectoryHandler: CXCallDirectoryProvider {
    private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "call-directory", category: "blocking")

    override func beginRequest(with context: CXCallDirectoryExtensionContext) {
        context.delegate = self
        do {
            try provideNumbers(to: context)
            context.completeRequest()
        } catch {
            log.error("Call directory failed: \(error.localizedDescription, privacy: .public)")
            context.cancelRequest(withError: error)
        }
    }

    private func provideNumbers(to context: CXCallDirectoryExtensionContext) throws {
        if context.isIncremental {
            // Both lists are rebuilt in full each time, so start clean.
            context.removeAllBlockingEntries()
            context.removeAllIdentificationEntries()
        }

        guard let container = sharedContainer() else { return }

        // Two independent lists: a missing or empty one must not stop the other.
        try provideBlocking(from: container.appendingPathComponent(BlocklistFile.fileName), to: context)
        try provideWarnings(from: container.appendingPathComponent(WarnlistFile.fileName), to: context)
    }

    /// No App Group means this process cannot see the host app's rules.
    /// Publishing empty lists is the safe fallback: nothing is blocked or labelled,
    /// and the host app explains why.
    private func sharedContainer() -> URL? {
        guard SharedConfig.appGroupsBuildEnabled else {
            log.info("App Groups disabled at build time. Publishing empty lists.")
            return nil
        }
        guard SharedConfig.isConfigured(SharedConfig.appGroupIdentifier) else {
            log.error("App Group identifier is missing from Info.plist.")
            return nil
        }
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: SharedConfig.appGroupIdentifier
        ) else {
            log.error("App Group container is unavailable. Publishing empty lists.")
            return nil
        }
        return container
    }

    private func provideBlocking(from url: URL, to context: CXCallDirectoryExtensionContext) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            log.info("No blocklist file yet.")
            return
        }
        var batch: [CXCallDirectoryPhoneNumber] = []
        batch.reserveCapacity(Self.batchSize)
        try BlocklistFile.forEachNumber(at: url) { number in
            batch.append(number)
            if batch.count == Self.batchSize {
                flush(&batch, to: context)
            }
        }
        if !batch.isEmpty {
            flush(&batch, to: context)
        }
    }

    /// Warn-only numbers: the phone still rings and iOS shows the label.
    /// Ascending order is required separately from the blocking list; the app
    /// writes the two lists disjoint, so no number is both blocked and labelled.
    private func provideWarnings(from url: URL, to context: CXCallDirectoryExtensionContext) throws {
        guard FileManager.default.fileExists(atPath: url.path) else {
            log.info("No warn list file yet.")
            return
        }
        var batch: [(CXCallDirectoryPhoneNumber, String)] = []
        batch.reserveCapacity(Self.batchSize)
        try WarnlistFile.forEachNumber(at: url) { number, label in
            batch.append((number, label))
            if batch.count == Self.batchSize {
                flushLabels(&batch, to: context)
            }
        }
        if !batch.isEmpty {
            flushLabels(&batch, to: context)
        }
    }

    private static let batchSize = 2_000

    private func flush(_ batch: inout [CXCallDirectoryPhoneNumber], to context: CXCallDirectoryExtensionContext) {
        let numbers = batch
        batch.removeAll(keepingCapacity: true)
        autoreleasepool {
            for number in numbers {
                context.addBlockingEntry(withNextSequentialPhoneNumber: number)
            }
        }
    }

    private func flushLabels(_ batch: inout [(CXCallDirectoryPhoneNumber, String)], to context: CXCallDirectoryExtensionContext) {
        let entries = batch
        batch.removeAll(keepingCapacity: true)
        autoreleasepool {
            for (number, label) in entries {
                context.addIdentificationEntry(withNextSequentialPhoneNumber: number, label: label)
            }
        }
    }
}

extension CallDirectoryHandler: CXCallDirectoryExtensionContextDelegate {
    func requestFailed(for extensionContext: CXCallDirectoryExtensionContext, withError error: Error) {
        log.error("requestFailed: \(error.localizedDescription, privacy: .public)")
    }
}
