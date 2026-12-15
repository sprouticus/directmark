# Status

Where DirectMark stands. Keep this current when you finish something, find an issue or defer an idea.

## Milestones

All five milestones in the spec's Build plan are done.

1. **Fork and build.** Own name (DirectMark), bundle ID and icon from `Local.xcconfig`; runs beside MarkEdit; update checks turned off.
2. **Read-only sidebar.** File › Open Folder… (⌥⇧⌘O) opens a folder window with a sidebar tree of the folder's markdown files.
3. **Edit in one window.** Files open in place, each with its own editor; the file being left is saved first; Go › Back and Forward (⌃⌘[ / ⌃⌘]).
4. **Find and manage files.** Filter field (⌥⌘J), ⌘P Quick Open, folder watching, right-click New File, New Folder, Rename, Reveal in Finder and Move to Trash.
5. **Polish.** Window restoration, remembered sidebar width, chrome colors from the active theme, MarkEdit's toolbar in folder windows, status bar, view modes from the Markdown View Modes extension.

## Open issues

- **Last 2 seconds before quitting.** A folder window records its cursor, scroll position and view mode every 2 seconds while in front, and on each switch and when it loses focus. A change made just before ⌘Q may come back one step behind.
- **Flaky upstream UI tests.** In full runs of MarkEditMacTests, `ExtensionToolbarTests.testAppearanceOverridesAndRegisteredDefaults`, `ContextMenuTests.testContextMenuAPIHighlightsRequestedItem` and `ContextMenuTests.testContextMenuAwaitsJavaScriptItemState` sometimes fail. Each passes on its own, and unchanged upstream code fails the same way. Rerun before treating a failure as real. One upstream Keychain test skips when the build isn't signed.
- **Shortcuts need a manual check.** Print is ⌥⌘P, Strikethrough ⇧⌘X, Quick Open ⌘P, Show Sidebar ⌃⌘S and Filter Files ⌥⌘J. Tests show the editor leaves these keys to the menu and no two menu items share them, but a real key press can't be tested from the command line. After changing menus or key handling, try each with the cursor in the editor.
- **Sidebar looks are checked by snapshot tests only.** The sidebar is an `NSOutlineView`; clicks, ↑/↓ and Return pass the switching tests, including 50 rapid switches. Its colors are checked with view snapshots taken in tests, so look at it in the app after changing it.
- **The folder itself renamed or deleted** while its window is open: the sidebar shows "Can't Open Folder" with the system's message; files on screen stay open so nothing is lost. Following the folder is deferred (below).
- **Arrowing onto a file that's open in its own window** brings that window forward, which takes focus out of the sidebar. That follows the "edited in one place" decision; revisit if it gets in the way.
- **Sidebar rows use the system size.** Row height follows System Settings › Appearance › Sidebar icon size, rather than the mockup's fixed 30 pt.
- **MarkEdit's own icon is still compiled.** `AppIcon.icon` is left untouched for easy merges but unused; `Local.xcconfig` picks `DirectMarkIcon`.

## Known traps

Behavior that looks like a bug but isn't one to fix.

- **Changing "Quit always keeps windows" takes effect from the next launch.** The first quit after changing it still uses the old value, because macOS reads the preference when the app starts. Single-file windows behave the same (upstream MarkEdit and macOS). Recorded in the spec's restoration decision.
- **Stopping the app from Xcode isn't quitting.** macOS restores windows after Stop, or ⌘R while DirectMark is running, whatever the setting says. Quit with ⌘Q inside DirectMark when checking restoration.

## Deferred

Agreed ideas, not scheduled yet. Also in the spec's Deferred section.

- **Follow a renamed or moved folder window.** Keep the window open on the folder's new location instead of showing "Can't Open Folder".
- **Bundle the Markdown View Modes extension** (MIT, keep its notice). For now it's installed from Extensions › Manage Extensions….
- **Preview colors follow the theme.** The extension's preview uses its own GitHub-style colors.
