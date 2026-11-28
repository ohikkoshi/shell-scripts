# AGENTS.md

## This repo

5 standalone Bash scripts: 3 fzf-based shell functions (`fzf-cd.sh`, `fzf-git-log.sh`, `fzf-git-switch.sh`) and 2 standalone utilities (`download.sh`, `dedup_zsh_history.sh`). No build system, tests, CI, or config files exist.

Scripts are MIT-licensed (see `LICENSE`; MIT link also in README) and bilingual (Japanese comments in the `.sh` files; mixed English headings / Japanese bullets in the README). Preserve the existing language mix when editing — don't translate.

## Lint & format

No config files; use defaults. All 5 scripts currently pass both (verified):

- Lint: `shellcheck *.sh`
- Format check: `shfmt -d *.sh` (empty diff = pass); apply with `shfmt -w *.sh`.
- Indentation is tabs (shfmt default — do not pass `-i`).
- shellcheck passes because the 3 fzf scripts include `# shellcheck disable=SC2016,SC2155` on line 2; keep them.

## Usage model (easy to get wrong)

- The 3 `fzf-*.sh` scripts are **sourced** into shell config (`.bashrc`/`.zshrc`), not executed. `download.sh` and `dedup_zsh_history.sh` are the only standalone executables.
- **File name ≠ function name.** Sourcing defines these functions, which is how users invoke them:
  - `fzf-cd.sh` → `cd` (it **overrides the shell builtin** `cd`; with args it delegates to `builtin cd`, with no args it opens the fzf picker). Preserve this dual behavior on any edit.
  - `fzf-git-log.sh` → `fzf_git_log`, `fzf-git-switch.sh` → `fzf_git_switch`.
- `download.sh -u "…{NUM}…" -s … -e …` (run `-h` for options). Its curl `--user-agent` is hardcoded as `download_increment.sh` (its old name) — cosmetic mismatch, not a second file / second feature.
- `dedup_zsh_history.sh` is **dry-run by default** (lists duplicates, changes nothing). Only `--apply` rewrites the history file (target: `${HISTFILE:-$HOME/.zsh_history}`, override with `-f <path>`) after writing a timestamped `.bak.*` backup. Never run `--apply` on a real history file without user approval.

## Dependencies (external binaries, none checked at startup except `curl`)

- fzf scripts: `fzf`, `delta` (git-log only), `eza` (cd only), `fd` (cd only), `ripgrep` (`rg`, git-switch only), plus GNU `sed` (cd / git-switch) / `realpath`; `awk` extracts remote-branch names in `fzf-git-switch.sh` and draws the commit graph in `fzf-git-log.sh`.
- `download.sh`: `curl` (only dependency it verifies via `command -v`), plus `bc` (float compare for the delay) and `realpath`.
- `dedup_zsh_history.sh`: plain `awk` (it sets `LC_ALL=C` itself).
- **macOS caveat**: scripts lean on GNU coreutils shadowing the BSD ones — install `coreutils`/`gnu-sed` on macOS. Concrete break points: `fzf-cd.sh` preview calls `realpath -s` (has an inline `|| echo` fallback) and `download.sh` calls bare `realpath` under `set -e` (no fallback); `fzf-git-switch.sh` strips ANSI with `sed 's/\x1b\[[0-9;]*m//g'` (the `\x1b` hex escape has no BSD equivalent, the one genuinely GNU-only `sed` usage).

## Editing gotchas

- `fzf-git-log.sh` opens the before/after diff in an external editor via `EDITOR_CMD`; the active value is `nvim -d`, with a commented-out VS Code alternative (`# local EDITOR_CMD=(code --wait --diff)`) directly above it. Edit that one line to swap the diff viewer.
- `fzf-git-log.sh` draws its own commit graph with an embedded awk program (`GRAPH_AWK`, heredoc) instead of `git log --graph`: fixed lane per branch, 5 lane colors, `●` commit / `○` merge, 2 lines per commit. Box-drawing cells are held as **numeric codes** and mapped to glyphs only at render time — BSD awk (macOS `awk version 20200816`) compares these glyphs as equal under UTF-8 locales, so don't switch back to string comparison. Glyphs must be in the terminal font (`◉` rendered via a fallback font and shifted).
- `fzf-git-log.sh` feeds fzf `<full hash>\t<graph + text>` lines (message lines have an empty hash) and uses `--delimiter=$'\t' --with-nth=2..`; Enter/preview check `[ -n {1} ]`, and the selected hash is taken with `cut -f1`. Enter emits `print($FZF_POS)+accept` and fzf runs with `--print-query`, so the output is 3 lines (query / cursor pos / selected line); these restore the query and cursor (`result-final:pos(...)+unbind(result-final)`) when returning from the file picker.
- `download.sh` uses `set -euo pipefail` and **deletes any file whose download did not return HTTP 200** (`rm -f "$SAVE_PATH"`).
- `fzf-git-switch.sh` deliberately maps a selected **tag** to a `feature/<tag>` branch (creates it if missing, switches if it exists). Don't "simplify" this tag branch — it's intentional.
- `fzf-git-switch.sh` has commented-out remote-tag support (the `# support for remote tags` block, `remote_tags=$(...)`); it is intentionally disabled, not a bug to "fix."
- `dedup_zsh_history.sh` joins multi-line commands (trailing `\`) into one record, keys on the command body after stripping the `: <ts>:<dur>;` prefix, and keeps the **last** (newest) occurrence. It rewrites the file in place (`cat "$TMP_OUT" > "$HIST"`); the user needs `exec zsh` (or a new terminal) for changes to take effect.
