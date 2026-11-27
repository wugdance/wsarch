# Renderer owns all tmux-dependent policy

Agents run in a sandbox that cannot reach tmux. The plugin therefore splits in
two: the reporter (the agent adapter, via `set`) only writes a state record to
`/tmp/agent-status-$UID`; the renderer (`scan`/`refresh`, always unsandboxed)
owns every tmux-dependent decision — dead-pane GC, focus rules, banners, the
bar, window markers. A background loop drives the renderer; reporters only
write records (an unsandboxed reporter's `set` may still trigger a render
pass opportunistically; a sandboxed one cannot reach tmux at all).

## Considered Options

- **Reporter drives tmux directly** (the rejected status quo): broke silently,
  and its refresh dropped every record, whenever the caller could not reach
  tmux.
- **Spool/ingest split**: reporters drop raw files; the renderer ingests them.
  Two record formats for no gain.

## Consequences

- The state dir default never derives from the caller's environment, or the two
  sides disagree. `/tmp` is writable from the sandbox.
- Bar and banner freshness is bounded by 10s; popup lists are snapshots taken
  at open.
