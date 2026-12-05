import BlockerCore
import CallKit
import Foundation
import SwiftUI

enum RuleStorageKind: Equatable {
    case appGroup
    case localOnly(LocalOnlyReason)
}

@MainActor
final class RuleStore: ObservableObject {
    enum Banner: Equatable {
        case error(String)
        case warning(String)
    }

    @Published private(set) var rules: [BlockRule] = []
    @Published private(set) var build: BlocklistBuild = .evaluate(rules: [])
    @Published private(set) var storageKind: RuleStorageKind = .localOnly(.turnedOffInBuild)
    @Published var banner: Banner?
    @Published private(set) var isReloading = false
    /// True after the last attempt to hand the list to iOS failed, so the UI can offer a retry.
    @Published private(set) var reloadFailed = false
    /// Goes up each time a new number starts being blocked. The home screen answers with feedback.
    @Published private(set) var blockedCount = 0
    /// Set after a newly blocked number shares its first 6–7 digits with another one.
    /// The home screen offers the whole range, then clears it.
    @Published var rangeSuggestion: RangeSuggestion?

    private let previewMode: Bool
    /// Debug demo only: makes saving fail so the error toast can be shown.
    var previewSaveFails = false
    private var directory: URL?

    var usesAppGroup: Bool {
        if case .appGroup = storageKind { return true }
        return false
    }

    var expectedGroupID: String { SharedConfig.appGroupIdentifier }
    var extensionIdentifier: String { SharedConfig.extensionBundleIdentifier }

    /// - Parameters:
    ///   - preview: Keeps everything in memory. Used by previews and the debug demo state.
    ///   - previewRules: Starting list for a preview store.
    ///   - previewReachesSystem: Lets a preview store behave as if iOS could read its list.
    init(preview: Bool = false, previewRules: [BlockRule] = [], previewReachesSystem: Bool = false) {
        previewMode = preview
        if preview {
            storageKind = previewReachesSystem ? .appGroup : .localOnly(.turnedOffInBuild)
            directory = nil
            rules = previewRules
            build = BlocklistBuild.evaluate(rules: previewRules)
            return
        }

        let local = SharedConfig.localDirectory()
        if let container = SharedConfig.appGroupContainer() {
            migrateLocalRulesIfNeeded(into: container, from: local)
            directory = container
            storageKind = .appGroup
        } else if !SharedConfig.isConfigured(SharedConfig.appGroupIdentifier) {
            directory = local
            storageKind = .localOnly(.missingConfiguration)
        } else if SharedConfig.appGroupsBuildEnabled {
            directory = local
            storageKind = .localOnly(.containerUnavailable)
        } else {
            directory = local
            storageKind = .localOnly(.turnedOffInBuild)
        }

        guard let directory else { return }
        do {
            rules = try RuleArchive.loadIfPresent(from: directory.appendingPathComponent(RuleArchive.fileName))
        } catch {
            rules = []
            banner = .error("Không đọc được danh sách đã lưu. \(error.localizedDescription)")
        }
        build = BlocklistBuild.evaluate(rules: rules)
        if usesAppGroup, !build.hardCapExceeded {
            try? writeLists(build, in: directory)
        }
    }

    func upsert(_ rule: BlockRule) {
        // The same numbers must not appear twice, whichever way they were typed.
        guard rules.firstDuplicate(of: rule) == nil else {
            banner = .warning(Vietnamese.alreadyInList)
            return
        }
        var next = rules
        let isNew: Bool
        if let index = next.firstIndex(where: { $0.id == rule.id }) {
            next[index] = rule
            isNew = false
        } else {
            next.insert(rule, at: 0)
            isNew = true
        }
        // Only a newly blocked number earns the stamp, the haptic and the range offer.
        // A warn-only entry still rings, so it is saved quietly.
        let blocksNow = isNew && rule.enabled && rule.action == .block
        let saved = commit(next, reloadAfterSave: true)
        if saved && blocksNow {
            blockedCount += 1
            if rule.kind == .fullNumber {
                rangeSuggestion = RangeSuggestion.suggest(after: rule, in: rules)
            }
        }
    }

    func delete(_ id: UUID) {
        guard let rule = rules.first(where: { $0.id == id }) else { return }
        commit(rules.filter { $0.id != id }, reloadAfterSave: true)
    }

    func setEnabled(_ id: UUID, _ enabled: Bool) {
        guard let index = rules.firstIndex(where: { $0.id == id }) else { return }
        guard rules[index].enabled != enabled else { return }
        var next = rules
        next[index].enabled = enabled
        commit(next, reloadAfterSave: true)
    }

    /// Adds the rows the user kept from a received list. Returns false when nothing was saved.
    @discardableResult
    func merge(_ next: [BlockRule]) -> Bool {
        commit(next, reloadAfterSave: true)
    }

    func exportFileURL() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(ListFile.exportFileName)
        try RuleArchive.save(rules, to: url)
        return url
    }

    func reloadFromUser() {
        reload(quietPersonalTeamFailure: false)
    }

    @discardableResult
    private func commit(_ next: [BlockRule], reloadAfterSave: Bool) -> Bool {
        let nextBuild = BlocklistBuild.evaluate(rules: next)
        if nextBuild.hardCapExceeded {
            banner = .error(Vietnamese.hardCapMessage(count: nextBuild.totalCount))
            return false
        }
        if previewMode && previewSaveFails {
            banner = .error("Không lưu được. Bộ nhớ của máy đang đầy hoặc không ghi được.")
            return false
        }
        if previewMode {
            rules = next
            build = nextBuild
            banner = nil
            return true
        }
        do {
            try persist(next, publishBlocklist: usesAppGroup)
        } catch {
            banner = .error("Không lưu được. \(error.localizedDescription)")
            return false
        }
        rules = next
        build = nextBuild
        guard reloadAfterSave else {
            banner = nil
            return true
        }
        if usesAppGroup {
            reload(quietPersonalTeamFailure: false)
        } else {
            reload(quietPersonalTeamFailure: true)
        }
        return true
    }

    private func persist(_ next: [BlockRule], publishBlocklist: Bool) throws {
        guard let directory else {
            throw StoreError.missingDirectory
        }
        let rulesURL = directory.appendingPathComponent(RuleArchive.fileName)
        try RuleArchive.save(next, to: rulesURL)
        loosenProtection(rulesURL)
        if publishBlocklist {
            try writeLists(BlocklistBuild.evaluate(rules: next), in: directory)
        }
    }

    /// Writes both files the extension reads. The warn list is written even when it is
    /// empty, so removing the last warn-only entry also removes its label from iOS.
    private func writeLists(_ build: BlocklistBuild, in directory: URL) throws {
        let blocklistURL = directory.appendingPathComponent(BlocklistFile.fileName)
        try BlocklistFile.write(ranges: build.ranges, to: blocklistURL)
        loosenProtection(blocklistURL)
        let warnlistURL = directory.appendingPathComponent(WarnlistFile.fileName)
        try WarnlistFile.write(build.warnEntries(fallbackLabel: Vietnamese.fallbackWarnLabel), to: warnlistURL)
        loosenProtection(warnlistURL)
    }

    private func loosenProtection(_ url: URL) {
        // The extension must be able to read the list after a reboot, before
        // the first unlock. Device encryption still covers the phone when it is off.
        try? FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.none],
            ofItemAtPath: url.path
        )
    }

    private func reload(quietPersonalTeamFailure: Bool) {
        let identifier = SharedConfig.extensionBundleIdentifier
        guard SharedConfig.isConfigured(identifier) else {
            banner = .error("Bản cài này thiếu cấu hình chặn cuộc gọi.")
            return
        }
        isReloading = true
        CXCallDirectoryManager.sharedInstance.reloadExtension(withIdentifier: identifier) { error in
            Task { @MainActor in
                self.isReloading = false
                self.reloadFailed = error != nil && self.usesAppGroup
                if let error {
                    if quietPersonalTeamFailure || !self.usesAppGroup {
                        self.banner = .warning(Vietnamese.localOnlySaved)
                    } else {
                        self.banner = .error(Vietnamese.reloadMessage(for: error))
                    }
                } else {
                    self.banner = nil
                }
            }
        }
    }

    private func migrateLocalRulesIfNeeded(into container: URL, from local: URL) {
        let destination = container.appendingPathComponent(RuleArchive.fileName)
        let source = local.appendingPathComponent(RuleArchive.fileName)
        let fileManager = FileManager.default
        guard !fileManager.fileExists(atPath: destination.path),
              fileManager.fileExists(atPath: source.path) else {
            return
        }
        do {
            try fileManager.createDirectory(at: container, withIntermediateDirectories: true)
            try fileManager.copyItem(at: source, to: destination)
        } catch {
            banner = .warning("Chưa chuyển được danh sách cũ sang bản cài mới. \(error.localizedDescription)")
        }
    }
}

private enum StoreError: LocalizedError {
    case missingDirectory

    var errorDescription: String? {
        "Không có chỗ lưu danh sách chặn."
    }
}
