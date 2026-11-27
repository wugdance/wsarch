# Vendor tmux-agent-status into the dotfiles repo

tmux-agent-status is a vendored plugin: its source is tracked in this repo and
the live install is a symlink into the repo, so there is exactly one copy. The
`wugdance/tmux-agent-status` name in `tmux.conf` marks ownership, not a GitHub
repository. tpm still loads the plugin (the `@plugin` line runs its activation
script) but must never update it — the vendored plugin is updated by editing
its source.

## Considered Options

- **tpm clone of upstream** (the rejected status quo): two divergent copies on
  one machine, updates hostage to an unmaintained upstream.
- **GitHub fork under `wugdance/`**: keeps fresh-machine tpm installs working,
  at the price of remote-management overhead for a plugin whose fixes are local
  anyway.
- **Git submodule**: pins an external repo into the dotfiles without dissolving
  the two-copy problem.
- **Local-only nested repo**: the same two copies, minus a remote.

## Consequences

- tpm's update keybind cannot update this plugin; it is skipped deliberately.
- Upstream history remains on `github.com/gs/tmux-agent-status`; history from
  the vendoring point on belongs to the dotfiles repo.
