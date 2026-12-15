# Setup

How to build DirectMark from source.

## Requirements

- macOS 26 or later
- Xcode 27 or later. The project file uses Xcode's JSON format, which older versions can't open.
- Node 22 (22.12 or later), the version MarkEdit's CI uses (`.github/workflows/build-and-test.yml`)
- Yarn, which Node's Corepack provides

## 1. Node 22

The Node version is pinned in `.nvmrc` at the repo root. Any version manager that reads `.nvmrc` works. From the repo root, for example:

```sh
nvm install && nvm use   # nvm
fnm install && fnm use   # fnm
```

Then check:

```sh
node -v   # should print v22.x
```

Build the editor core only when `node -v` prints v22.

## 2. Yarn

`CoreEditor/package.json` names the Yarn version in its `packageManager` field. Corepack, which ships with Node, installs and runs that version:

```sh
corepack enable
```

## 3. Editor core

```sh
cd CoreEditor && yarn install && yarn build && cd ..
```

Run this once after cloning, and again whenever `CoreEditor/` changes.

## 4. The Mac app

Open `MarkEdit.xcodeproj` in Xcode, choose the **MarkEditMac** scheme and press ⌘R. Or build from the command line:

```sh
xcodebuild build -project MarkEdit.xcodeproj -scheme MarkEditMac -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

If more than one Xcode is installed, point `DEVELOPER_DIR` at Xcode 27 or later in that shell first:

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # use the path of your Xcode 27 or later
```

The app builds as `DirectMark.app` with its own bundle ID, so it runs beside MarkEdit without sharing its settings. The name, bundle ID, icon and signing team are set in `Local.xcconfig`.

## 5. Tests

```sh
xcodebuild test -project MarkEdit.xcodeproj -scheme MarkEditMac -only-testing:MarkEditMacTests -destination 'platform=macOS' \
  CODE_SIGN_IDENTITY="" CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO
```

A few upstream UI tests are flaky in full runs; `docs/STATUS.md` lists them.

To try folder windows, open `docs/sample/Notes` with File › Open Folder… (⌥⇧⌘O).
