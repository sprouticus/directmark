# Setup

## Node.js

The editor core (`CoreEditor/`) builds with Node 22, the same major version MarkEdit's CI uses (`.github/workflows/build-and-test.yml`). The version is pinned in `.nvmrc` at the repo root.

This Mac uses **nvm** to pick the Node version. From the repo root:

```sh
nvm install   # first time only; installs Node 22 if it's missing
nvm use       # switches this terminal to Node 22
node -v       # should print v22.x
```

nvm doesn't switch on its own when you `cd` into the repo, and that's on purpose. Other projects in `~/Development` pin their own Node versions (meep-meep uses 24.22.2, trellis uses 26.1.0), so leave `~/.zshrc` and both managers' defaults as they are, and don't add auto-switching.

**Rule:** before any `yarn install` or `yarn build` in `CoreEditor/`, run `nvm use` from the repo root in the same terminal, and check that `node -v` prints v22. If it doesn't, don't build.

Then build the editor core:

```sh
nvm use && node -v   # must print v22.x
cd CoreEditor && yarn install && yarn build && cd ..
```

### Note on fnm

fnm is also installed and set up in `~/.zshrc`. It reads `.nvmrc` too and switches on `cd`, and Node 22 is installed in it so it doesn't print an error. But nvm loads after fnm, so nvm's Node comes first on the PATH and is the one that actually runs. Inside `CoreEditor/`, fnm reads the `engines` field in `package.json` (`>=22.12.0`) and reports a newer Node, but after `nvm use` the build still runs on Node 22. Check with `node -v` if in doubt.
