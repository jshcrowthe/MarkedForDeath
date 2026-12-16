# Marked for Death

A World of Warcraft addon for the WoW: Forever client. The addon is the `MarkedForDeath/` folder; see
`README.md` for how it works and how it is developed.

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
- Put `[skip ci]` in the message to push an addon change without releasing it.

The rules live in `tools/next_version.sh` and `tools/changelog.sh`.

## Before committing

Run `luajit tests/run.lua` from the repo root. The release is blocked if it fails.

## When the look of the addon changes

Run `tools/render.sh docs/images` and commit the refreshed pictures (a `docs:` commit of their own). They
are drawn without the game from demo data in `tools/render/demo.lua`; a new tab or view gets a `view(...)`
line there. To see a change yourself, run `tools/render.sh` and read the PNGs in `dist/renders`.
