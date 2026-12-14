# Progress

Claude Code updates this file at the end of each session: tick finished items, note anything left open, and add a line to the log.

## Milestones

- [ ] **1. Fork and build** — own bundle ID and name, update check off, app runs beside real MarkEdit _(built and tested; waiting for the owner to try it)_
- [ ] **2. Read-only sidebar** — Open Folder, sidebar tree, files open in normal windows
- [ ] **3. Edit in one window** — document swap, save before switching, ⌘[ / ⌘] history
- [ ] **4. Find and manage files** — filter, ⌘P Quick Open, folder watching, right-click menu
- [ ] **5. Polish** — restoration, sidebar width, theme-colored chrome, Edit / Split / Preview

## Open issues

- **Some menu items still say "MarkEdit".** The app is named DirectMark everywhere macOS shows it: its file (`DirectMark.app`), Finder, Dock, app switcher and the bold app menu title. Items such as "About MarkEdit", "Hide MarkEdit" and "Quit MarkEdit" are fixed text in `Main.storyboard` and its translations. Changing them means editing upstream files. Owner to decide.
- **Flaky upstream UI tests.** In full runs of MarkEditMacTests, `ExtensionToolbarTests.testAppearanceOverridesAndRegisteredDefaults`, `ContextMenuTests.testContextMenuAPIHighlightsRequestedItem` and `ContextMenuTests.testContextMenuAwaitsJavaScriptItemState` sometimes fail. Each passes on its own, and the unchanged upstream code fails the same way. Rerun before treating a failure as real.
- **`Local.xcconfig` isn't in git.** Upstream's `.gitignore` excludes it, so the bundle ID and name live only on this Mac. A fresh clone builds as `app.cyan.markedit-dev` / `MarkEdit.app` until it's copied in again. It sets `PRODUCT_BUNDLE_IDENTIFIER = com.sprouticus.directmark` and `APP_PRODUCT_NAME = DirectMark`.

## Log

| Date | Milestone | What changed |
| --- | --- | --- |
| 2026-12-13 | — | Spec, design and handoff package written. |
| 2026-12-13 | 1 | Display name "MarkEdit Folders" from `Local.xcconfig` (bundle ID `com.sprouticus.markedit-folders`, version 0.1.0). App update checks turned off in `AppUpdater.swift`, including Check for Updates…. App builds with Xcode 27.2; MarkEditMacTests pass apart from the flaky tests above. |
| 2026-12-13 | 1 | Renamed the app to DirectMark (`com.sprouticus.directmark`). The Dock had kept showing "MarkEdit" because macOS ignores an unlocalized `CFBundleDisplayName` and uses the file name, which was still `MarkEdit.app`. `APP_PRODUCT_NAME` in `Local.xcconfig` now names the app, display name and executable; the Swift module stays `MarkEdit`. Repo now lives at `~/Development/directmark`. |
