# Marked for Death

A World of Warcraft addon for the WoW: Forever client. The addon is the `MarkedForDeath/` folder; see
`README.md` for how it works and how it is developed.

## Every change goes through a pull request

- Work on a branch, never on `main`. Push the branch and open a pull request into `main`; nothing is pushed
  or merged to `main` directly, and a pull request is merged only when the user says so.
- Each pull request gets its pictures on its **Artifacts tab** (GitHub pull request artifacts, published by
  `.github/workflows/pr-artifacts.yml` with `gh pr-artifact`): "Windows compared" and "Control-flow charts
  compared" show every window and chart that changed side by side, as a swipe, as an onion skin and in redline;
  "Windows" and "Control-flow charts" are the same as plain pictures. Each push saves a new version. For GitHub's
  own image diff (2-up, swipe, onion skin, difference), the run also commits the pictures before and after to the
  branch `pictures/pr-<number>` (deleted when the pull request closes); the comment and every artifact link to
  that commit's page, and each picture to its own place on it. A comment says what changed and links the tab;
  the run's `pr-pictures` download holds everything as a zip. Point the user at the Artifacts tab.
- Merge with a merge commit or by rebasing, not by squashing: each commit's prefix sets the version and
  its changelog line (below), and a squash would leave one.

### Stacks

A change that builds on one still open goes on top of it as a GitHub stack (`gh stack`, the `github/gh-stack`
extension), not into the same pull request. Each layer is its own pull request against the one below, so its
comment and pictures show only that layer's changes, and each layer can be reviewed and merged on its own.

- `gh stack init <bottom> <next> ...` adopts existing branches (bottom first); `gh stack add <branch>` starts a
  new layer on top of the current one. `gh stack submit --auto --open` pushes and opens or links the pull
  requests; `gh stack link <pr> <pr> ...` stacks pull requests that already exist.
- After changing a lower layer, `gh stack rebase` then `gh stack push` carries it up through the layers above.
- Merge from the bottom up, and only as far up as the user says: `gh stack merge <pr> --merge` merges every
  layer up to that pull request in one go (never `--squash`). Layers left open are moved onto `main` by GitHub,
  and their pictures are drawn again against `main`.

## Control-flow charts

`docs/flows.md` charts how the parts of the addon work together (Mermaid; the names, timings and message codes
in it are the code's). When a change alters one of those flows, update its chart in the same pull request, so
the pull request's pictures show the change. `tools/flows.sh` draws them to `dist/flows` to check.

## Commit messages decide the release version

Every push to `main` that changes a file under `MarkedForDeath/` is released automatically to CurseForge
and GitHub (`.github/workflows/release.yml`). The version number and the public changelog are worked out
from the commit messages, so write every commit as a [Conventional Commit](https://www.conventionalcommits.org):

| Prefix | Use it when | Release |
| --- | --- | --- |
| `fix:` | a bug is fixed; nothing new for the player | patch |
| `perf:`, `refactor:` | the addon changes but behaves the same | patch |
| `feat:` | the player gets something new; old behaviour and saved data still work | minor |
| `feat!:` (any type with `!`), or a `BREAKING CHANGE:` line in the body | a command, setting or saved data stops working as before | major (minor before 1.0.0) |
| `docs:`, `test:`, `ci:`, `chore:`, `build:`, `style:` | nothing in the addon's behaviour changes | left out of the changelog |

- Judge the prefix by what the player sees, not by how much code changed.
- The subject after the prefix goes into the changelog players read: say what changed for them, in plain
  words ("fix: the alert no longer fires for dead players"), not what was edited.
- Only commits that change a file under `MarkedForDeath/` count towards the version and appear in the
  CurseForge changelog; the GitHub release notes list every commit. Keep addon changes and repository
  changes (tools, workflow, README) in separate commits so each lands in the right place.
- One kind of change per commit. A commit that adds a feature and fixes a bug is two commits.
- A commit with no prefix counts as a patch, which under-reports a feature. Do not leave it off.
- Do not edit `## Version:` in the `.toc` or create `v*` tags; the pipeline does both. The one exception is a
  version the user asks for by name (such as 1.0.0), which is set in the `.toc`.
- Put `[skip ci]` in the merge commit's message (the last commit pushed to `main`) to merge an addon change
  without releasing it; GitHub reads it only there, and it skips the tests too.

The rules live in `tools/next_version.sh` and `tools/changelog.sh`.

## Before committing

Run `luajit tests/run.lua` from the repo root. The release is blocked if it fails.

## Pictures of the addon are part of every commit

`docs/images` holds a picture of every window, drawn without the game from demo data
(`tools/render.sh`, demo in `tools/render/demo.lua`). They must match the code in every commit:

- Turn the hook on once per clone: `git config core.hooksPath .githooks`. It redraws `docs/images` and adds
  them to each commit, so the pictures travel with the change that caused them.
- Without the hook, run `tools/render.sh docs/images` and `git add docs/images` before every commit. The
  release fails when the pictures are stale.
- A new tab or view gets a `view(...)` line in `tools/render/demo.lua` and, if it is worth showing, a line in the
  Screenshots section of `README.md`.
- To look at a change yourself, run `tools/render.sh` and read the PNGs in `dist/renders`.

Each release attaches the same views as PNGs to the GitHub release.
