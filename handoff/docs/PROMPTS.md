# Prompts for Claude Code

Paste one prompt per milestone. Each asks for a plan first, so you can check it before any code is written. Try the app yourself before moving on.

## Milestone 1 — Fork and build

> Read CLAUDE.md and handoff/docs/SPEC.md. We're on milestone 1. Check that Local.xcconfig gives the app its own bundle ID, and change the app's display name to "MarkEdit Folders" so it's easy to tell apart from real MarkEdit. Then turn off the automatic update check in MarkEditMac/Sources/Updater so the fork never offers to install upstream MarkEdit; keep the change small and marked with `// FOLDERS:`. Build the app, run the existing MarkEditMac tests, and tell me how to launch it. Update handoff/docs/PROGRESS.md.

## Milestone 2 — Read-only sidebar

> Milestone 2. Read the spec sections "User experience", "Folder window" and "Scanning the folder", and look at handoff/design/mockup.html. Propose a file-by-file plan for: File › Open Folder… (⌥⇧⌘O), a FolderWindowController with a sidebar tree of the folder's markdown files (.md, .markdown, .mdown; folders first; hide dot-folders and node_modules), and single-click opening each file in a normal MarkEdit window for now. Include unit tests for the scanner. Wait for my OK before writing code.

## Milestone 3 — Edit in one window

> Milestone 3, the riskiest one. Read the spec's "Switching files" section and the risks table. First, explain in plain terms how you'll move one editor between documents, what in MarkEdit assumes one document per window, and how you'll stop text from being lost. Then propose the plan, including back and forward history (⌘[ and ⌘]) and a test that switches files 50 times while editing. If the document swap looks too fragile once you've read the code, recommend the window-tabs fallback instead and tell me why. Wait for my OK.

## Milestone 4 — Find and manage files

> Milestone 4. Plan the sidebar filter field, ⌘P Quick Open (reuse MarkEdit's QuickSearch if it fits), folder watching with FSEvents (rescans grouped over 0.5 s), and the sidebar right-click menu: New File, New Folder, Rename, Reveal in Finder, Move to Trash. Renaming the open file must keep it open. Wait for my OK.

## Milestone 5 — Polish

> Milestone 5. Read handoff/design/README.md and themes.json. Plan: window restoration (folder, expanded folders, open file), a remembered sidebar width, sidebar, toolbar and status bar colors worked out from the active theme's colorPattern in light and dark mode (text at 4.5:1 contrast or better for every theme), and the Edit / Split / Preview switch using MarkEdit's preview extension. Wait for my OK.

## Useful any time

- **Resume:** "Read CLAUDE.md and handoff/docs/PROGRESS.md and tell me where we are and what's next."
- **Something broke:** "Here's what I did and what happened: … Find the cause before changing anything, and explain it to me."
- **Upstream update:** "I've rebased on a new MarkEdit release. Build, run the tests, and check every `// FOLDERS:` change still makes sense."
