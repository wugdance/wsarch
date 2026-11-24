# Sandbox environment

Facts about the sandbox opencode runs in, injected by the platform. This file
is a cache: re-verify any statement that behaves differently from what it says
(last verified 2026-11-24).

## Writable paths

- The repo working tree and `/tmp` are writable.
- `$HOME` and paths under it (including the opencode launch temp dirs) are
  read-only.

## Required env overrides

- `PRE_COMMIT_HOME=<writable dir>` — pre-commit's store is read-only; commit
  hooks fail without this on the command that runs the hook.
- `UV_CACHE_DIR=<writable dir>` — the uv cache is read-only; `uv run` and ruff
  format may fail without it.

## Identity, secrets, tests

- Vault secrets become available after the user runs Vault themselves and the
  credentials are cached. Until then, e2e/smoke tests fail at collection — run
  `tests/unit` only.

## Network

- `websearch` is blocked by configuration policy; use `webfetch`.

## Non-default tool locations

- opencode config and data live under `~/.o3-cli/o3_plugin_agent/opencode-v2/`,
  not the standard XDG paths (`~/.config/opencode`, `~/.local/share/opencode`
  hold stale data).

## Git hygiene

- The platform injects dotfiles into the repo root (`.bashrc`, `.gitconfig`,
  `.env`, `secrets/`, `opencode.json*`, …). They are not project files. Add
  them to `.git/info/exclude` (local-only, never committed) so `git status` and
  `git add -A` stay clean.
