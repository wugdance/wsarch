# Sandbox environment

Facts about the sandbox opencode runs in, injected by the platform. This file
is a cache: re-verify any statement that behaves differently from what it says
(last verified 2026-11-24).

## Writable paths

The file tools and the shell disagree; verify which one you are using:

- **File tools (write/edit)** are not path-sandboxed: they write anywhere the
  user account owns files . The shell cannot even delete files the tools
  created there.
- **The shell** allowlist: the repo working tree, `/tmp`, `/dev/shm`,
  `~/.config`, `~/.ssh`, `~/.o3-cli/o3_plugin_agent` (its `opencode-v2` subtree
  is read-only). Everything else under `$HOME` fails with "Read-only file
  system", including other repos and the buf cache (see Blocked commands).
- Inside the repo, platform-injected files are read-only overlays: `.env`,
  `secrets/`, `.gitconfig`, `.bashrc`, `opencode.json*`, `.git/config`,
  `.git/hooks`, and friends.

## Blocked commands

- `nuke generate` fails in the sandbox: its buf cache writes under the
  read-only `$HOME` and its own recovery advice (reinstall mimir-cli) does not
  fix it.
- AF_UNIX `socket()` is blocked with EPERM for every process (verified with
  python, perl and node, 2026-11-30), so tmux cannot start: any test suite
  driving a private tmux server (e.g. tmux-agent-status `tests/run.sh`) fails
  at `tmux new-session -d` with "error connecting ... (Operation not
  permitted)". The suite must be run outside the sandbox.

## Identity, secrets, tests

- Vault is blocked at the network level: `vault status` fails with "host is not
  on the allow list"; user-side Vault login does not lift it. e2e tests fail at
  collection. `tests/smoke` also fails at collection and poisons the rest of
  the invocation: every test after it errors. Run `tests/unit` alone, and run
  smoke only in its own invocation.

## Network

- `websearch` is blocked by configuration policy; use `webfetch`.
- When a test suite fails on network, name the blocked host and command to the
  user instead of retrying.
- Command-level exclusions, where they exist, match the whole command: run git
  and test commands as single commands without `&&` and pipes.

## Non-default tool locations

- opencode config and data live under `~/.o3-cli/o3_plugin_agent/opencode-v2/`,
  not the standard XDG paths.

## Session logs

For retros and session archaeology, the live data is
`~/.o3-cli/o3_plugin_agent/opencode-v2/data/opencode/opencode.db` (verified
2026-11-26). Schema notes that cost several tool calls to re-derive:

- Sessions are in `session_v2`; `time_created` is milliseconds since epoch.
- Messages are in `session_message` (`session_id`, `seq`, `data` JSON): user
  messages carry top-level `text`; assistant messages carry `content[]` with
  `type` of `text`, `reasoning`, or `tool`.
- Parts (tool calls) are in `session_part`.

## Git hygiene

- The platform injects dotfiles into the repo root (`.bashrc`, `.gitconfig`,
  `.env`, `secrets/`, `opencode.json*`, …). They are not project files. Add
  them to `.git/info/exclude` (local-only, never committed) so `git status` and
  `git add -A` stay clean.
- In a git worktree outside the launch directory, `git add` is blocked (its
  index lives in the main repo's `.git`); commit with `git commit -am` or
  `git commit -- <paths>`, and push as a separate command.
