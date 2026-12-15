# DirectMark

DirectMark is a fork of [MarkEdit](https://github.com/MarkEdit-app/MarkEdit), a native macOS markdown editor (AppKit + Swift, with a CodeMirror 6 editor in a WKWebView). It adds folder windows: a sidebar listing every markdown file in a folder, and single-click editing of each file in the same window.

## Read first

- `docs/SPEC.md`: what DirectMark does, the technical design, and the decisions and risks behind it. This is the source of truth. When a change settles a new question, add it to the spec's Decisions table.
- `docs/STATUS.md`: what's built, open issues, known traps and deferred work. Keep it current when you finish something, find an issue or defer an idea.
- `docs/design/mockup.html` and `docs/design/README.md`: the target look, including how sidebar colors come from each theme.
- `docs/design/themes.json`: MarkEdit's theme palettes, copied from `MarkEditMac/Sources/Main/AppTheme.swift`.
- `docs/design/icon/`: the app icon's layers and colors.
- `docs/sample/Notes/`: a small folder of sample notes for trying folder windows.
- `SETUP.md`: tools and first build.

## Rules

1. **Keep upstream merges easy.** Put new code in new files prefixed `Folder` (such as `FolderWindowController.swift`, `FolderSession.swift`, `FolderSidebarViewController.swift`), in `MarkEditMac/Sources/Folder/`. When a core file must change, keep the change small and mark it with `// FOLDERS:` so it's easy to find in a rebase.
2. **Leave CoreEditor alone** (the TypeScript editor) unless there's no other way to do something. If a change needs it, say why.
3. **Keep one `EditorDocument` per file.** Saving, autosave, versions and revert must keep working through MarkEdit's existing `NSDocument` code.
4. **Never lose text.** Any change to file switching gets tested with rapid switches while typing.
5. **Single-file windows keep working** exactly as in MarkEdit.
6. **Match the platform.** Standard macOS sidebar, toolbar and menus; respect light and dark mode and every MarkEdit theme.
7. **Unit-test logic that doesn't need UI:** folder scanning, filtering, the file tree model, back and forward history, and the like.
8. **Follow SwiftLint** (`.swiftlint.yml`).

A change is done when the app builds and the existing tests pass.

## Build and test

The project file is Xcode's JSON format (`MarkEdit.xcodeproj/project.xcproj`), which needs Xcode 27 or later. If more than one Xcode is installed, point `DEVELOPER_DIR` at Xcode 27 or later in every shell that runs `xcodebuild`:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # use the path of your Xcode 27 or later
```

Edit `project.xcproj` as JSON when adding targets or files outside the folder references; never create a `project.pbxproj`.

The editor core builds with Node 22, pinned in `.nvmrc` (matching upstream CI), and Yarn from Corepack. Before any `yarn install` or `yarn build` in `CoreEditor/`, switch to Node 22 with your version manager and check that `node -v` prints v22. See `SETUP.md`.

```sh
# Editor core (only needed once, or if CoreEditor/ changes)
node -v   # must print v22.x
cd CoreEditor && yarn install && yarn build && cd ..

# Mac app
xcodebuild build -project MarkEdit.xcodeproj -scheme MarkEditMac -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO

# Mac app tests
xcodebuild test -project MarkEdit.xcodeproj -scheme MarkEditMac -only-testing:MarkEditMacTests -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

A few upstream UI tests are flaky in full runs; `docs/STATUS.md` lists them. Rerun before treating one of those failures as real.

## Where things are

| Part | File |
| --- | --- |
| Folder windows (DirectMark) | `MarkEditMac/Sources/Folder/`, tests in `MarkEditMac/Tests/Folder*Tests.swift` |
| Document (one per file) | `MarkEditMac/Sources/Editor/Models/EditorDocument.swift`: `makeWindowControllers()`, autosave in place |
| Window | `MarkEditMac/Sources/Editor/EditorWindowController.swift` (Main storyboard) |
| Editor view controller | `MarkEditMac/Sources/Editor/Controllers/EditorViewController.swift`: `representedObject`, `resetEditor()` |
| Warm editor pool | `MarkEditMac/Sources/Editor/Models/EditorPreloader.swift` |
| Opening files | `MarkEditMac/Sources/Main/AppDocumentController.swift`, `Application/AppDelegate+Document.swift` |
| Folder access bookmarks | `MarkEditMac/Sources/Main/BookmarkStore.swift`, `Application/AppDelegate+FileSystem.swift` |
| Command palette | `Application/AppDelegate+QuickSearch.swift` and the QuickSearch modules |
| Themes | `MarkEditMac/Sources/Main/AppTheme.swift` (`colorPattern` per theme) |
| Update checker | `MarkEditMac/Sources/Updater/AppUpdater.swift` (points at upstream releases; turned off in DirectMark) |
| Sandbox | `MarkEditMac/Info.entitlements`: includes read-write for the whole home folder |
| Build settings | `Build.xcconfig`, plus `Local.xcconfig` (DirectMark's name, bundle ID, icon and signing) |
