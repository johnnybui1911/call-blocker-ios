---
title: "Phase 1: Core logic"
status: todo
---

# Phase 1: Core logic

## Overview

Pure, tested logic in `BlockerCore` for the three data features, in new files.

## Requirements

- [ ] `RangeSuggestion.suggest(after:in:)`: new enabled single number + an enabled single number of the same length sharing ≥6 national digits → prefix of 6 digits (7 when they share ≥7), its count and span. No offer when an enabled rule already covers the number, the range already exists, or the list would pass the 2,000,000 cap.
- [ ] `ListImport`: decode `[BlockRule]` JSON (the existing backup format, unchanged), cap rows, re-validate every row from its pattern, classify new / already in list / repeated in file / invalid, merge the chosen rows with fresh ids.
- [ ] `RuleLookup.check(_:in:)`: complete number → blocked by which rules, paused (only disabled rules cover it) or not blocked; a partial query that a prefix rule covers → whole range blocked; filter rows by digits or note.

## Implementation Steps

1. Add `RangeSuggestion.swift`, `ListImport.swift`, `RuleLookup.swift`.
2. Add tests next to the existing ones.

## Todo

- [ ] Sources
- [ ] Tests (`ak host gate -- swift test`)

## Success Criteria

All BlockerCore tests pass.
