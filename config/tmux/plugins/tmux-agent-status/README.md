# tmux-agent-status

[![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![tmux >= 3.2](https://img.shields.io/badge/tmux-%E2%89%A5%203.2-1bb91f.svg)](#requirements)

**The anti-dashboard for AI coding agents in tmux.** No sidebar, no live feed of prompts and tool
calls, no desktop notifications, no daemon. For Claude Code, Codex, opencode and pi: nothing is
shown while an agent works. When one needs you — blocked on a permission, or just finished — you
get a small marker in the bar, plus a searchable popup to jump straight to it. **It lives entirely
inside tmux.**

This copy is a **vendored plugin**: its source is tracked in the dotfiles repo
(`config/tmux/plugins/tmux-agent-status/`) and maintained there by `wugdance`.
It descends from the now-unmaintained upstream `gs/tmux-agent-status`
([ADR 0001](../../../../docs/adr/0001-vendor-tmux-agent-status.md)); the
`wugdance/tmux-agent-status` name marks ownership and is not a GitHub
repository. Unlike the **managed plugins** in the same tmux config (installed
and updated by tpm), it is updated by editing its source — never by a plugin
manager.

<p align="center">
  <img src="docs/img/demo.gif" alt="tmux-agent-status demo: the bar stays silent while agents work, codex finishing shows a quiet checkmark, claude blocking on a permission prompt shows a warning marker, prefix+a opens a searchable popup across every session, and enter jumps straight to the blocked pane" width="900">
</p>

## What you see

Three states, and only two of them ever show up. Working is deliberately invisible.

| state | meaning | bar / window marker | banner (optional) |
|---|---|---|---|
| working | agent busy | `●N` / nothing (window marker) | never |
| waiting | blocked on a permission or a question | `⚠N` / `⚠` | yes, unless you're already looking at it |
| done | finished, you haven't looked yet | `✓N` / `✓` | never |

### 1. Silent until something needs you

The bar at three moments: five agents working (a quiet `●5`), `codex` finishing (`●4 ✓1`), and
`claude` blocking on a permission prompt in another session (`⚠` joins the counts). The `✓` clears
the moment you focus that pane, with nothing to dismiss.

![The three bar states](docs/img/states.png)

### 2. When an agent needs you

The `⚠` stays in the bar until you deal with it. If you want a nudge as well, turn on the banner
(`set -g @agent-status-banner on`): the next render pass shows on every attached client's status line
which agent is blocked and where. It never shows if you're already looking at that pane, and never
twice within 10 seconds for the same one.

![The banner on the status line](docs/img/banner.png)

### 3. `prefix a` (or `prefix A`): search and jump

A popup lists every agent in every session: needs-you first, then done, then working, then agents
that haven't reported yet (`○`, found by process name).

![Agent picker](docs/img/picker.png)

Type to filter by agent, session or window. Enter jumps.

The popup is the list and nothing else — there is deliberately no pane-content preview; the list is
a snapshot taken at open, so reopen it for fresh data.

![Agent picker filtered to "web"](docs/img/picker-search.png)

### 4. Land right on the prompt

Enter switches session, window and pane.

![After the jump: the permission prompt](docs/img/jumped.png)

Answer it and the warning clears itself. The finished agent's `✓` waits for you.

![Resolved: only the finished check mark is left](docs/img/resolved.png)

## Requirements

| need | why | notes |
|---|---|---|
| **tmux ≥ 3.2** | `display-popup`, array hooks | required |
| **bash ≥ 4.2** | associative arrays | required. macOS ships 3.2: `brew install bash` |
| **git** | the dotfiles repo and tpm | to install |
| **procps** (`ps`) | knows when an agent has really exited | required in practice; without it the plugin falls back to the foreground command name, which is less reliable for wrapper scripts |
| **coreutils, sed, awk, util-linux** (`readlink -f`, `sort`, `flock`) | ordinary plumbing | present on any normal Linux; `flock` is optional |
| **fzf** | the searchable popup | optional. Without it `prefix a` opens a plain numbered tmux menu |
| **jq** | `install.sh` editing your agents' JSON configs | needed to run `install.sh`; the hooks themselves work without it |

Debian/Ubuntu: `sudo apt install tmux git jq fzf` (the rest is normally preinstalled).
Arch: `sudo pacman -S tmux git jq fzf`.

Linux is what it's developed and tested on. Nothing here is desktop-specific, so macOS should work with a
newer bash, but it is untested. The pi and opencode adapters run inside those agents' own
runtimes (Node), so they need nothing extra.

## Install

There is nothing to fetch: the plugin is vendored in the dotfiles repo, and
`~/.config/tmux` is a symlink into that repo, so the directory tpm sees
(`~/.config/tmux/plugins/tmux-agent-status`) **is** the repo copy — exactly one
physical install. On a fresh machine, the dotfiles bootstrap (`boot/modules/tmux.sh`)
sets up tmux and tpm, and the plugin is already in place.

`tmux.conf` loads it through its `@plugin` declaration, like any other plugin:

```tmux
set -g @plugin 'wugdance/tmux-agent-status'
```

tpm runs the plugin's activation script through that line, but tpm's update
(`prefix + U`) deliberately does not apply to this plugin: the vendored copy
carries no git metadata of its own, and an update would clobber local changes.
To change it, edit its
source in the repo ([ADR 0001](../../../../docs/adr/0001-vendor-tmux-agent-status.md)).

The plugin prepends `#{@agent_summary}` to `status-right` and appends a marker to the window formats.
Set `@agent-status-modify-status off` / `@agent-status-modify-window-format off` to place
`#{@agent_summary}` / `#{@agent_mark}` yourself.

Then connect the agents, from the plugin's directory in the repo
(`config/tmux/plugins/tmux-agent-status/`; each
step is optional, idempotent and reversible with `--uninstall`):

```sh
./install.sh all            # or: claude | codex | opencode | pi
```

| agent | how it reports | notes |
|---|---|---|
| Claude Code | hooks in `~/.claude/settings.json` (existing hooks are kept) | working / waiting / done |
| Codex | hooks in `~/.codex/hooks.json` | approve the new hooks once with `/hooks` |
| opencode | v2 plugin symlinked into `~/.config/opencode/plugins/` | sub-agent sessions are ignored; see [The opencode adapter](#the-opencode-adapter) |
| pi | extension symlinked into `~/.pi/agent/extensions/` | working / done only (pi has no permission prompts) |

Two environment knobs redirect where the installer puts things: `AGENT_STATUS_BINDIR` for the
`agent-status` binary, and `OPENCODE_PLUGIN_DIR` for the opencode plugins directory — set the
latter when your opencode config root is not the default `~/.config/opencode/`. Uninstall only
touches the directory the knob points at when it runs, so uninstall with the same value you
installed with. The opencode and pi links resolve the adapter's real path before linking, so an
agent that sees the config through a symlink or an overlay view still reaches the repo's files.
The resolution uses `readlink -f`; where it is unavailable (BSD, macOS) the installer falls back
to linking the given path.

Verified so far: **pi** (live), **Claude Code** (live: a real `claude -p` run goes working → done → cleared;
the permission `waiting` path is covered by payload-shape tests, not a live prompt), **opencode**
(live under opencode v2: the adapter loads as a v2 promise plugin and drives working / waiting /
done — verified end-to-end from a sandboxed session, records reaching the state dir the renderer
reads; the permission `waiting` path is covered by payload-shape tests, not a live prompt; see
[The opencode adapter](#the-opencode-adapter) and
[ADR 0003](../../../../docs/adr/0003-opencode-adapter-v2-events.md)). The **Codex** adapter is written against
its documented events but **not yet run live**: please report what you see.

### The opencode adapter

The adapter is an opencode **v2 promise plugin**: a dependency-free module whose default export is
`{ id, setup }`. `setup` subscribes to the event bus (`session.created`, `session.execution.started`
/ `succeeded` / `failed` / `interrupted`, `permission.asked`, `permission.replied`) and maps events
onto the plugin's states: an execution starting → working, one ending → done, a permission ask →
waiting with the action as its message, a permission reply → back to working
([ADR 0003](../../../../docs/adr/0003-opencode-adapter-v2-events.md)). Sub-agent sessions (created with a
`parentID`) are ignored, so background subagents cannot flip your pane's state. A failed turn reports
done; a retry's next execution start returns the pane to working. The adapter spawns the `bin/agent-status` that sits next to its own module,
so nothing has to be installed onto PATH (sandboxed agents included); set `AGENT_STATUS_BIN` to point
somewhere else.

**How status lands in the right pane:** each opencode TUI spawns its own server process in the pane
where it was launched, and that server inherits the pane's `TMUX_PANE`. The adapter gates on that
variable, so with several opencode instances in different panes every event is attributed to its own
pane with no mapping machinery.

**Known limitation:** a second TUI attached to an existing instance shares that instance's server,
which lives in the originating pane — its status reports there, not into the attached TUI's pane.

Agents that were already running when you installed keep running without reporting: restart them
(in pi, `/reload`). They still appear in the list as `○` because they are found by process name.
Detection looks at each process's name, and also at the basename of a path passed as the
first argument, so launchers that `exec` a runtime (`bun /…/.bin/pi`, `node …/codex`) are
found too. A bare word in the arguments (`grep pi`) is not matched.

## Keys

| key | action |
|---|---|
| `prefix a` / `prefix A` | searchable agent list, enter jumps (`Esc` closes); a plain menu if fzf isn't installed |
| `@agent-status-key-next` (unbound by default) | one key: jump to the oldest agent that needs you |

## Banner (optional, off by default)

A short message on the status line when a render pass finds an agent **waiting** on a pane you are not
looking at (not when it finishes). The reporter never touches tmux, so a record written by a sandboxed
agent still raises the banner on the next render pass — within one loop interval, 10 seconds by
default (`interval`), with no tmux event required. It is the only "notification" the plugin has, and
it stays inside tmux: nothing is sent to your desktop, so it also works over SSH and on machines with no
notification daemon.

- Skipped when you're looking at that pane; a waiting episode banners once no matter how many render
  passes see it, and a new episode within `debounce` seconds of the last banner stays quiet.
- Enable: `set -g @agent-status-banner on`. Length: `@agent-status-banner-ms` (default 5000).

## Options

`set -g @agent-status-<name> <value>`

| option | default | |
|---|---|---|
| `key-pick` | `a A` | keys for the popup; `""` to skip |
| `key-next` | none | key for jump-to-oldest-waiting |
| `agents` | `pi claude codex opencode` | process names listed before they report |
| `banner` | `off` | status-line banner when a render pass finds an agent waiting |
| `banner-ms` | `5000` | how long the banner stays |
| `debounce` | `10` | min seconds between banners per pane |
| `interval` | `10` | seconds between background render passes (re-sourcing replaces the running loop) |
| `icon-waiting` / `icon-done` / `icon-working` | `⚠` / `✓` / `●` | bar and window markers |
| `color-waiting` / `color-done` / `color-working` | `yellow` / `green` / `cyan` | |
| `popup-width` / `popup-height` | `60%` / `60%` | size of the fzf popup |
| `modify-status` / `modify-window-format` | `on` | let the plugin edit `status-right` / window formats |

## How it works

Agents push their state through hooks: `agent-status set working|waiting|done`. The state is one small
file per pane in `/tmp/agent-status-$UID/` (override with `AGENT_STATUS_DIR`). The default is a fixed
path that never derives from the caller's environment, so a reporter running inside a sandbox and the
renderer outside resolve the same directory. A render pass recomputes two tmux options, `@agent_summary`
and `@agent_mark`. The entry point starts one background renderer that runs a pass every
`@agent-status-interval` seconds (default 10): bar and banner stay fresh with no tmux events, and a
pass that finds nothing changed touches no tmux state. tmux events still trigger an extra instant pass,
and re-sourcing the config replaces the running loop instead of stacking a second one.

- Records of closed panes, or panes with no process left except a shell, are dropped at render time
  (decided from the pane's process tree, so wrappers like `sh -c "agent; …"` are fine). A render pass
  that cannot reach tmux drops nothing — a broken connection never erases live records.
- A `done` on the pane you are currently watching is discarded at render time, so the bar never shows
  ✓ for what you already see.
- `set` only writes the record: an agent reporter that cannot reach tmux (a sandboxed agent) still
  records its state. When tmux is reachable, `set` additionally triggers a render pass so the bar
  updates instantly.
- Everything is a silent no-op outside tmux, and hooks never fail or slow the agent.

```
agent-status set <working|waiting|done> [--agent NAME] [--msg TEXT]
agent-status clear | seen [PANE] | refresh | list
agent-status pick [CLIENT]                 # the fzf popup
agent-status jump next [CLIENT] [PANE]     # oldest agent that needs you
agent-status jump pane PANE [CLIENT]       # used by the fzf-less menu
agent-status open | menu [CLIENT]          # what the key runs / the plain tmux menu
```

## Privacy and safety

Everything is local: no network, no telemetry. State is a few bytes per pane in `/tmp/agent-status-$UID`,
mode 700, owned by your account — the plugin never trusts (or writes into) a directory someone else
created. Agent-supplied
text (messages, names) is stripped of control characters and `#` is escaped before it reaches tmux.
`install.sh` edits `~/.claude/settings.json` and `~/.codex/hooks.json` (backed up next to them as
`*.bak.tmux-agent-status`) and only ever adds or removes its own entries.

## Development

```sh
tests/run.sh          # runs against a private tmux server
shellcheck -x -S warning bin/agent-status adapters/hook.sh agent-status.tmux install.sh
```

The adapter contract is pinned by a node test (`tests/`), so a future opencode
API change fails a test instead of failing silently in the status bar.

## License

[MIT](LICENSE). Copy it, change it, sell it — just keep the copyright notice.
