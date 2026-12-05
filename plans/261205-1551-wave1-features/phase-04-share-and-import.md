---
title: "Phase 4: Share and import"
status: todo
---

# Phase 4: Share and import

## Overview

The export file becomes `AntiCall-danh-sach.anticall` (same JSON content). Info.plist declares an exported UTI conforming to `public.json`, a document type for it (Owner) and for `public.json` (Alternate), and `LSSupportsOpeningDocumentsInPlace = NO`. `onOpenURL` and the in-app file picker both lead to `ImportPreviewSheet`: each row has a checkbox (new rows on, duplicates and invalid rows off and locked), a live total, and a merge button disabled past the cap. No success toast.

## Todo

- [ ] Info.plist + UTType
- [ ] ImportPreviewSheet + store merge
- [ ] Debug `-importFile <path>` to exercise the open-URL path on the Simulator

## Success Criteria

Simulator: opening a file shows the preview, deselecting a row leaves it out of the merge. Not verifiable on Simulator: AirDrop and Zalo hand-off (real iPhone).
