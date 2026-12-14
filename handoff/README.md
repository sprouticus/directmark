# MarkEdit Folders — handoff package

MarkEdit Folders is a personal fork of [MarkEdit](https://github.com/MarkEdit-app/MarkEdit), the native Mac markdown editor. It adds a sidebar that opens a whole folder of markdown files in one window, an idea borrowed from [markview](https://github.com/vicmpen/markview). This package holds everything a Claude Code session needs to build it.

## Start here

1. Follow **SETUP.md** to install the tools, fork the repo and get a clean build running. Plan on about an hour, most of it downloading Xcode.
2. Copy this package into your fork as described at the end of SETUP.md, so Claude Code finds `CLAUDE.md` automatically.
3. Open Claude Code in the fork and paste the milestone 1 prompt from `docs/PROMPTS.md`.

## What's inside

| File | What it is | Who it's for |
| --- | --- | --- |
| `SETUP.md` | Install, fork, build and first-run steps | You |
| `CLAUDE.md` | Standing instructions for Claude Code: context, rules, build commands, milestones | Claude Code (goes at the repo root) |
| `docs/SPEC.md` | The product and technical spec, with all decisions made so far | Both |
| `docs/PROMPTS.md` | A ready-to-paste prompt for each milestone | You |
| `docs/PROGRESS.md` | A milestone checklist Claude Code keeps up to date | Both |
| `design/mockup.html` | Clickable mockup. Open it in any browser. | Both |
| `design/README.md` | What the mockup shows and how its colors are worked out | Both |
| `design/themes.json` | MarkEdit's 16 theme palettes, light and dark | Claude Code |
| `design/canvas-source/` | Source files of the Claude design canvas the mockup came from | Reference only |
| `Local.xcconfig.example` | Your own app name and bundle ID, so the fork doesn't clash with real MarkEdit | You, during setup |

## Decisions already made

- One folder per window. Opening another folder opens another window.
- A single click in the sidebar opens a file. The previous file saves first.
- ⌘[ and ⌘] go back and forward through recently opened files.
- The sidebar shows markdown files only: .md, .markdown and .mdown.
- Light and dark mode, with all of MarkEdit's color themes. The sidebar and toolbar follow the theme too.

## Living versions

The spec and the design also live in Claude, where they can still be edited:

- Spec: https://claude.ai/artifact/7tKJJ8f1XEsbdiDrkji9Fr
- Design canvas: https://claude.ai/artifact/NU5xq5HqkfCwREz6c9J3AV

The files in this package are a snapshot from December 13, 2026. If you change the spec in Claude later, export it as Markdown and replace `docs/SPEC.md`.
