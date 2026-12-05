---
title: "wave2-warn-only"
description: "AntiCall wave 2: per-entry Chặn / Chỉ cảnh báo using Call Directory identification labels"
status: in-review
priority: P1
effort: "M"
tags: [ios, blockercore, wave2]
created: 2026-12-06
---

# Wave 2: "Chỉ cảnh báo" (warn-only) per entry

Source: competitor-research report 1, rank 6 ("Chế độ chỉ cảnh báo cho từng quy tắc"). Owner decision 2026-12-05: wave 2 holds only rank 6; the trusted list (rank 5), Recents (rank 7) and the optional pack (rank 8) move to wave 3.

Base: `johnnybui1911/wave1-features` at `4b7d4d2` (draft PR #5). The PR stacks on it.

## Outcome

Each entry (single number or range) is either **Chặn** (silent block, unchanged) or **Chỉ cảnh báo**: the phone rings and iOS shows the user's note as the caller label. This is the safety net for range blocking until the trusted list ships.

## Platform mechanism

`CXCallDirectoryExtensionContext.addIdentificationEntry(withNextSequentialPhoneNumber:label:)`. Same extension and same Settings switch as blocking; identification entries must be ascending and unique, separately from blocking entries.

## Decisions

- Label = the entry's note (as the report says), cleaned to one line, 60 characters. Empty note → neutral "Cảnh báo (AntiCall)", never "lừa đảo".
- Block beats warn on overlap. Overlapping warn entries: narrowest wins, then list order.
- Hard and soft caps count blocked + warned numbers together.
- Old `rules.json` and shared list files without `action` load as Chặn. `blocklist.bin` v1 unchanged; warn ranges go to a new `warnlist.bin` (ranges + labels).
- Range offer: only blocked numbers trigger or are counted; the alert gains "Chỉ cảnh báo cả dải".
- No success toast, no new screens, no new app source files (no `project.pbxproj` change).

## Constraints / non-goals

No server, no account. Vietnamese copy. Hợp nhất design, error-only toasts, icon buttons, no theme toggle in header. Not building trusted list, Recents action, preset labels.

## Phases

| # | Phase | Status |
|---|-------|--------|
| 1 | [Core, extension, app, docs](./phase-01-core-extension-app.md) | Done, app not compile-verified |

## Acceptance

- [x] Old lists without `action` load as Chặn (fixture test).
- [x] Block beats warn; narrow warn beats wide warn; disabled entries ignored; cap covers both (tests).
- [x] Shared files keep the action; lookup says "Chỉ cảnh báo" rather than "Đang bị chặn"; range offer ignores warned numbers (tests).
- [x] Empty note gets the neutral fallback label (test).
- [x] BlockerCore tests pass.
- [ ] App and extension compile in Xcode (owner, after reboot).
- [ ] On a real iPhone: label shows for a warned number not in Contacts; blocked numbers still silent.
