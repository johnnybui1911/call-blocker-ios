---
title: "wave1-features"
description: "AntiCall wave 1: auto-shown enable guide, range suggestion, share/import list file, quick lookup"
status: in-progress
priority: P1
effort: "4-7d"
tags: [ios, blockercore, wave1]
created: 2026-12-05
---

# wave1-features

## Overview

Ranks 1–4 of the competitor-research report `261128-1830-report-1-features-learn-and-priority.html`, approved by the owner on 05/12. Everything stays on the device: no server, no account. Vietnamese copy. Matches the Hợp nhất design and the owner UI rules: only error toasts, icon buttons rather than text buttons, no theme toggle in the header.

Base: `8823198` (head of PR #3 `johnnybui1911/p1-new-app-icon`, identical tree to `origin/main`). The local `p1-new-app-icon` ref was stale (7a774c0) and the remote branch was deleted after merge, so the PR targets `main`. Wave 2 (warn-only mode) builds on the same base in another branch.

## Goals

| # | Goal | Priority |
|---|------|----------|
| 1 | First launch opens the existing enable guide by itself; its last step invites pasting the number that just called | P1 |
| 2 | Adding a second number that shares the first 6–7 digits with a blocked number offers "Chặn cả dải này?" with the exact count, one tap | P1 |
| 3 | Send the list as a file through the share sheet; opening a received file shows a preview where each row can be deselected before merging | P1 |
| 4 | One field answers "is this number blocked, and by which rule" and filters the list | P1 |

## Non-goals

Slide onboarding (#61), warn-only mode (wave 2), trusted list, block-from-Recents, any AntiCall-authored number pack or sample file.

## Phases

| # | Phase | Status |
|---|-------|--------|
| 1 | [Phase 1: Core logic](./phase-01-start.md) | Pending |
| 2 | [Phase 2: First-launch guide](./phase-02-first-launch-guide.md) | Pending |
| 3 | [Phase 3: Range suggestion](./phase-03-range-suggestion.md) | Pending |
| 4 | [Phase 4: Share and import](./phase-04-share-and-import.md) | Pending |
| 5 | [Phase 5: Quick lookup](./phase-05-quick-lookup.md) | Pending |
| 6 | [Phase 6: Verify and PR](./phase-06-verify-and-pr.md) | Pending |

## Success Criteria

- [ ] `swift test` in `BlockerCore` passes, with new tests for suggestion, import plan and lookup
- [ ] Simulator build succeeds; each feature is shown in a Simulator screenshot through a debug demo state
- [ ] PR open against `main`, checks green, report lists what was and was not verified (AirDrop/Zalo hand-off needs a real iPhone)

## Likely merge conflicts with wave 2

`ios/App/HomeView.swift`, `ios/App/RuleStore.swift`, `ios/App/ChanCuocGoiApp.swift` (demo states), `ios/App/Vietnamese.swift`, `ios/App/Info.plist`, `ChanCuocGoi.xcodeproj/project.pbxproj`. New logic lives in new files to keep these edits small.

<!-- slug: wave1-features -->
