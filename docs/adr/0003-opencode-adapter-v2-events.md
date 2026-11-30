# The opencode adapter maps opencode v2's execution and permission events

opencode v2's event bus carries no `session.status` event; an agent turn is
bracketed by `session.execution.started` and `session.execution.succeeded`,
`session.execution.failed`, or `session.execution.interrupted`, and a blocked
permission surfaces as `permission.asked` / `permission.replied`. The adapter
subscribes to exactly those events — a turn starting reports working, a turn
ending reports done, a permission ask reports waiting with the action as its
message, a permission reply reports working. Sub-agent sessions (created with a
`parentID` on `session.created`) are ignored, so a background subagent cannot
flip the pane's state. Events the adapter does not know leave the state
untouched; a failed turn reports done, and a retry's next
`session.execution.started` returns the pane to working.

## Considered Options

- **Subscribing to `session.status`** (the rejected status quo, inherited from
  opencode v1's bus): the event type does not exist in v2, so the subscription
  delivered nothing and the adapter failed silently — the pane never reported.
- **Driving off `session.step.*`**: fires several times per turn, so the state
  would flap between steps for no gain over the execution bracket.
- **Polling `/api/session/active`**: a second channel doing what the event
  stream already pushes, with polling lag the loop already provides.

## Consequences

- The event names are pinned by the adapter test suite against the v2 API
  surface; an opencode rename fails a test instead of failing silently in the
  status bar.
- The mapping is verified against the live server (v2.2.6): working/done land
  end-to-end from a sandboxed session, and sub-agent runs leave the pane's
  state alone. The permission `waiting` path is pinned by the payload tests,
  not by a live prompt.
