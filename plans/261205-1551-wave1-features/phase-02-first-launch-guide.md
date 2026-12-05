---
title: "Phase 2: First-launch guide"
status: todo
---

# Phase 2: First-launch guide

## Overview

Reuse `SetupSheet`. Auto-open it on launch while the guide is not done, the list is empty and iOS does not report the switch on. Done = the switch is seen on, or the user adds a number. This avoids reopening for an owner who updates with rules, and avoids a loop on local-only builds that can never reach "Đã bật".

## Requirements

- [ ] Last card of the guide (only while the list is empty): "Dán số vừa gọi làm phiền bạn" with the system Paste button and a keypad icon; it closes the guide and opens the Chặn số sheet prefilled.
- [ ] Demo states `first-run` (empty, off) and `first-run-on` (empty, on) for Simulator screenshots.

## Implementation Steps

1. `SetupSheet` gets an `onBlockNumber` closure and the invite card.
2. `HomeView` decides at launch after the status refresh; `@AppStorage` flag.

## Todo

- [ ] Code
- [ ] Simulator check of the sheet swap from guide to Chặn số

## Success Criteria

Fresh install opens the guide once; after enabling or adding a number it never reopens by itself.
