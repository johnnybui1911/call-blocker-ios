---
title: "Phase 3: Range suggestion"
status: todo
---

# Phase 3: Range suggestion

## Overview

After a new number is blocked, `RuleStore` asks `RangeSuggestion`; the home screen shows an alert "Chặn cả dải 090 123…?" with the count and span once the Chặn số sheet has closed. One tap adds the range. The two single numbers stay in the list (no data or note is lost; the merged blocklist removes the overlap).

## Todo

- [ ] Store hook + alert
- [ ] Demo state `suggest-range`

## Success Criteria

Simulator screenshot shows the alert with 10,000 for mobile; accepting adds a range row.
