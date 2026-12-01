# Decision audit

Measure context loss across a multi-session flow (design → spec → tickets →
per-ticket implement → review → architecture review). The unit is the
**decision**, never the token: raw session logs are dominated by tool output,
and byte ratios between a design session and its record set say nothing about
what mattered.

## Loss classes

- **D1 — dead decision**: a decision made in an upstream session with no home
  in any downstream artifact (ADR, glossary, spec, ticket). It survives only
  in conversation and is invisible to every later session.
- **D2 — silent default**: a question the upstream agent posed to the user and
  the user never answered before the next stage began; the next stage encoded
  a default the user never confirmed. Grilling's bar is "nothing left silently
  assumed" — this is exactly that, one stage later.
- **D3 — downstream contradiction**: a review finding or follow-up session
  that violates a decision the implementer had in context. Each is a proven
  loss with a rework cost attached (the fix commit, ticket, or session that
  repaired it).

## Procedure

1. Identify the flow's sessions in the harness session store. Schema notes
   live in the platform's sandbox doc (`config/agents/sandbox.md`,
   "Session logs") — re-verify them there rather than re-deriving.

2. From the design session, enumerate the decisions: the design tree's closed
   branches, the agent's "stated, not asked" consequences, and any proposal
   the user agreed to. This list is the denominator.

3. For each decision, search the record set — ADRs, glossary, spec, tickets —
   for a home. A decision with no home is **D1**.

4. List every question the design session's agent posed to the user that got
   no user reply before the next stage's invocation (`@to-spec`, `@to-tickets`,
   `@implement`). Each is **D2**.

5. Grep the review sessions' findings for violations of decisions the
   implement session had access to (spec decisions, glossary entries, ADRs).
   Each is **D3**; pair it with its rework cost.

Report: the denominator, D1/D2/D3 counts, and each D2/D3 event with its
session id and cost. A flow whose D1 and D2 counts are zero and whose D3
events are all caught by review is healthy: the record set, not memory, is
carrying the context.
