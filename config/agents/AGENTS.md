# Global Agent Rules

## Resources

Sandbox constraints (writable paths, env overrides, blocked websearch,
non-default opencode locations): see [sandbox.md](sandbox.md) next to this
file.

## Scratch directory

Reading or writing anything in a repo's `.scratch/` (specs, tickets, review
reports): see [SCRATCH.md](SCRATCH.md) next to this file.

## ADRs

Writing or reviewing an ADR: follow
[ADR-FORMAT.md](skills/domain-modeling/ADR-FORMAT.md) — a timeless decision,
the opening limited to the decision itself.

## General Principles

1. Simple is better than complex.
2. Explicit is better than implicit.
3. Investment over patching.
4. Robustness over fragility.

## Code Principles

1. Write zero comments on added lines. Comments that describe what the code
   does — add noise, consume tokens, and risk becoming stale or misleading.
