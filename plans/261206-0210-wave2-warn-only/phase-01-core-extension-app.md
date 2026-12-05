---
phase: 1
title: Core, extension, app, docs
status: done
---

## Files

- `BlockerCore/Sources/BlockerCore/BlockRule.swift`: `RuleAction` (`block` / `warn`), tolerant decoding, `RuleFactory.make(action:)`.
- `BlockerCore/Sources/BlockerCore/BlocklistBuild.swift`: block / warn split, `WarnSegment`, `warnedCount`, `totalCount`, `warnEntries(fallbackLabel:)`.
- `BlockerCore/Sources/BlockerCore/NumberRange.swift`: `subtract`.
- `BlockerCore/Sources/BlockerCore/WarnlistFile.swift` (new, package target, no pbxproj change): `WarnEntry`, `WarnLabel`, file format.
- `BlockerCore/Sources/BlockerCore/ListImport.swift`, `RangeSuggestion.swift`, `RuleLookup.swift`: wave-1 features aware of warn entries.
- `ios/Extension/CallDirectoryHandler.swift`: identification entries, incremental removal of both kinds, the two files read independently.
- `ios/App/RuleStore.swift`, `BlockNumberSheet.swift`, `HomeView.swift`, `LookupCard.swift`, `ImportPreviewSheet.swift`, `Feedback.swift`, `Vietnamese.swift`, `ChanCuocGoiApp.swift` (demo sample).
- Tests: `BlockerCore/Tests/BlockerCoreTests/WarnOnlyTests.swift` (new).
- Docs: `README.md`, `plans/td.md`.

## Validation

`ak host gate -- swift test --package-path BlockerCore`. No xcodebuild and no Simulator by owner instruction (machine overloaded); app and extension are reviewed by reading only.

## Risk / rollback

Revert the PR. An older app ignores `warnlist.bin` and the extra `action` key, so warn entries would become blocks after a downgrade.
