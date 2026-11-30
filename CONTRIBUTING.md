# Contributing to Skyhop

Thanks for helping! This guide covers setup, the workflow, and the rules that keep the
codebase consistent.

## Setup

```sh
brew install --cask godot        # Godot 4.7 (see .godot-version)
brew install pipx && pipx ensurepath
tools/bootstrap.sh               # GUT, Kenney assets, gdtoolkit, export templates
make run                         # play
```

`tools/bootstrap.sh` is idempotent: re-run it any time. Use `--only gut,assets` or
`--skip templates` to pick steps.

## Workflow

1. Branch from `main` (`feat/shell-combo`, `fix/coyote-time`).
2. Make the change. Add or update GUT tests in `tests/unit/` for any pure logic.
3. Run `make check` (gdformat, gdlint, GUT). `make fmt` fixes formatting.
4. Open a PR using the template. CI must be green; test results are posted to the PR.

Optional: `pre-commit install && pre-commit install --hook-type commit-msg` runs the same
checks plus a commit message check before each commit.

## Commit messages: Conventional Commits

We use [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/) so the
changelog and release notes stay readable:

```
<type>(<optional scope>): <summary in the imperative>

feat(player): add apex hang while jump is held
fix(save): migrate v0 "unlocked" count to unlocked_levels
docs: explain the ArtRegistry fallback
```

Types: `feat`, `fix`, `perf`, `refactor`, `test`, `docs`, `style`, `build`, `ci`,
`chore`. Breaking changes add `!` (`feat!:`) and a `BREAKING CHANGE:` footer.

## Code rules (short version; see CLAUDE.md and docs/architecture.md)

- **Static typing everywhere.** `untyped_declaration` and `unsafe_*` warnings are errors.
- Tabs, lines of 100 characters or fewer, gdlint naming (snake_case functions,
  PascalCase classes, past-tense signals).
- Systems talk through the `Events` signal bus and autoload APIs. Public APIs, signals,
  groups, layers and scene paths are documented in `docs/CONTRACTS.md`; update it in the
  same PR when you change them.
- Build child nodes in code; keep `.tscn` files minimal.
- All art and audio goes through `ArtRegistry` and `AudioService`.
- Original IP only. Do not add names, characters, music or level layouts from existing
  commercial games. New assets must be CC0 (or compatible) and listed in
  `assets/LICENSES.md`.

## Releasing

1. Move "Unreleased" entries in `CHANGELOG.md` under a new version heading.
2. Bump `config/version` in `project.godot` and the macOS preset version.
3. Tag: `git tag v0.2.0 && git push --tags`. The Release workflow exports every platform
   and attaches the builds to a GitHub Release.
