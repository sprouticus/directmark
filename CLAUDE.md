# DirectMark

This repo is a personal fork of MarkEdit, a native macOS markdown editor (AppKit + Swift, with a CodeMirror 6 editor in a WKWebView). The fork adds folder windows: a sidebar listing every markdown file in a folder, and single-click editing of each file in the same window.

The owner is a product manager, not a full-time Mac developer. Explain trade-offs in plain terms, and ask before any decision the spec doesn't settle.

## Read first

- `handoff/docs/SPEC.md` — what to build, the technical design, decisions and risks. The source of truth.
- `handoff/docs/PROGRESS.md` — where the work stands. Update it at the end of each session.
- `handoff/design/mockup.html` and `handoff/design/README.md` — the target look, including how sidebar colors come from each theme.
- `handoff/design/themes.json` — MarkEdit's theme palettes, copied from `MarkEditMac/Sources/Main/AppTheme.swift`.

## Ground rules

1. **Work one milestone at a time** (listed below and in the spec). Before writing code for a milestone, propose a file-by-file plan and wait for approval.
2. **Keep upstream merges easy.** Put new code in new files prefixed `Folder` (such as `FolderWindowController.swift`, `FolderSession.swift`, `FolderSidebarView.swift`), in `MarkEditMac/Sources/Folder/`. When a core file must change, keep the change small and mark it with `// FOLDERS:` so it's easy to find in a rebase.
3. **Don't change CoreEditor** (the TypeScript editor) unless a milestone can't be done any other way. Say so first.
4. **Keep one `EditorDocument` per file.** Saving, autosave, versions and revert must keep working through MarkEdit's existing `NSDocument` code.
5. **Never lose text.** Any change to file switching gets tested with rapid switches while typing.
6. **Single-file windows keep working** exactly as in MarkEdit.
7. **Match the platform.** Standard macOS sidebar, toolbar and menus; respect light and dark mode and every MarkEdit theme.
8. Commit at the end of each working step with a clear message, on the `folders` branch. Don't push or open PRs unless asked.
9. Commit messages never mention Claude.

## Build and test

The project file is Xcode's JSON format (`MarkEdit.xcodeproj/project.xcproj`), which needs Xcode 27 or later. The owner keeps an older Xcode for another project, so in every shell that runs `xcodebuild`, first point at Xcode 27:

```sh
export DEVELOPER_DIR=/Applications/Xcode-27.2.0.app/Contents/Developer   # adjust if the app name differs
```

Edit `project.xcproj` as JSON when adding targets or files outside the folder references; never create a `project.pbxproj`.

The editor core builds with Node 22, pinned in `.nvmrc` (matching upstream CI). This Mac has both nvm and fnm, and nvm's default Node (v24) wins on the PATH. Before any `yarn install` or `yarn build` in `CoreEditor/`, run `nvm use` from the repo root in that same shell and check that `node -v` prints v22. If it doesn't, stop and don't build. Don't change `~/.zshrc`, either manager's default, or add auto-switching: other projects in `~/Development` pin their own Node versions. See `SETUP.md`.

```sh
# Editor core (only needed once, or if CoreEditor/ changes)
nvm use && node -v   # must print v22.x
cd CoreEditor && yarn install && yarn build && cd ..

# Mac app
xcodebuild build -project MarkEdit.xcodeproj -scheme MarkEditMac -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

# Mac app tests
xcodebuild test -project MarkEdit.xcodeproj -scheme MarkEditMac -only-testing:MarkEditMacTests -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

The repo uses SwiftLint (`.swiftlint.yml`); follow its rules. A milestone isn't done until the app builds, existing tests pass, and the owner has tried it.

Add unit tests for logic that doesn't need UI: folder scanning, filtering, the file tree model, back and forward history.

## Where things are in MarkEdit

| Part | File |
| --- | --- |
| Document (one per file) | `MarkEditMac/Sources/Editor/Models/EditorDocument.swift` — `makeWindowControllers()`, autosave in place |
| Window | `MarkEditMac/Sources/Editor/EditorWindowController.swift` (Main storyboard) |
| Editor view controller | `MarkEditMac/Sources/Editor/Controllers/EditorViewController.swift` — `representedObject`, `resetEditor()` |
| Warm editor pool | `MarkEditMac/Sources/Editor/Models/EditorPreloader.swift` |
| Opening files | `MarkEditMac/Sources/Main/AppDocumentController.swift`, `Application/AppDelegate+Document.swift` |
| Folder access bookmarks | `MarkEditMac/Sources/Main/BookmarkStore.swift`, `Application/AppDelegate+FileSystem.swift` |
| Command palette | `Application/AppDelegate+QuickSearch.swift` and the QuickSearch modules |
| Themes | `MarkEditMac/Sources/Main/AppTheme.swift` (`colorPattern` per theme) |
| Update checker | `MarkEditMac/Sources/Updater/AppUpdater.swift` (points at upstream releases) |
| Sandbox | `MarkEditMac/Info.entitlements` — includes read-write for the whole home folder |
| Build settings | `Build.xcconfig`, plus the owner's `Local.xcconfig` |

## Milestones

1. **Fork and build.** Own bundle ID and app name (from `Local.xcconfig`), app runs beside real MarkEdit. Turn off the automatic update check, which would install upstream MarkEdit over the fork.
2. **Read-only sidebar.** File › Open Folder… (⌥⇧⌘O), folder window with a sidebar tree; clicking a file opens it in a normal MarkEdit window.
3. **Edit in one window.** Swap documents inside the folder window (spec: Switching files). Save before switching. ⌘[ and ⌘] back and forward.
4. **Find and manage files.** Filter field, ⌘P Quick Open, folder watching, right-click menu (New File, New Folder, Rename, Reveal in Finder, Move to Trash).
5. **Polish.** Window restoration, remembered sidebar width, sidebar and toolbar colors from the active theme, Edit / Split / Preview.

Done criteria for each are in the spec's Build plan.
