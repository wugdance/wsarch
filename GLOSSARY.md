# Glossary

**Vendored plugin**:
A plugin whose source is tracked in this repo and maintained here; it is
updated by editing the source, never by a plugin manager.
_Avoid_: own plugin, fork.

**Managed plugin**:
A plugin installed and updated by a plugin manager (tpm for tmux, lazy.nvim
for neovim); its source is untracked by this repo.
_Avoid_: external plugin.

## Agent status

**Form**:
An opencode term: a question an agent puts to the user that blocks the turn
until it is answered or cancelled.
_Avoid_: prompt, dialog.

**Permission**:
An opencode term: a request for the user to approve a tool action before it
runs. Distinct from a Form: a Permission gates an action, a Form asks for
judgment.
_Avoid_: confirmation.

**Waiting**:
A tmux-agent-status term: the state of an agent blocked on the user — an
opencode Permission or Form, or another agent's equivalent. The
highest-priority state in the bar and the banner.
_Avoid_: pending, needs-input.
