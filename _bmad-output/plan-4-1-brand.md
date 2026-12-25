---
title: 'Brand'
type: feature
ticket: '4-1-brand'
created: '2026-12-23'
status: built
route: full
route_source: auto
review: ''
context: ['{project-root}/docs/stories/4-1-brand.md', '{project-root}/.specify/memory/constitution.md']
warnings: []
deferred: []
---

## Intent

**Problem:** Icons and colours made by hand drift apart.

**Approach:** One drawing and one colour table in Swift; a script draws every image from them.

## Code Map

- `Brand/Logo.swift`, `Brand/Palette.swift`
- `scripts/brand-assets.mjs`

## Tasks & Acceptance

- [x] The logo is one set of vector shapes in `scripts/brand-assets.mjs`; every icon and mark is made from it.
- [x] The app icon has light, dark and tinted versions.
- [x] Colours are ink navy, marigold and cream, with light and dark versions. Text on every background has a contrast of at least 4.5 to 1, checked by a test.
- [x] Headwords use the system serif; everything else uses the system font. Both follow the text size setting.
- [x] The gap motif, a missing piece that gets filled, appears in the logo, in questions and in progress.
- [x] `docs/brand.md` says how to use all of it.

## Verification

`BrandTests` for contrast, `brand-assets.mjs --check`.
