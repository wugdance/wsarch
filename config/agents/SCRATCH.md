# .scratch

`.scratch/` at a repo root is agent-owned working space: input to and output
from agent skills, never project source. It is disposable — delete it between
engagements with no loss the record set doesn't already carry — and the repo
ignores it (`.gitignore`: `.scratch/`; add the line if missing).

One top-level directory per artifact family:

- **`features/<feature-slug>/`** — the record set for one feature, slug in
  lowercase-kebab:
  - `spec.md` — the spec, written by `to-spec`
  - `tickets/<NN>-<slug>.md` — one file per ticket, written by `to-tickets`
- **`architecture-review/`** — review reports, one self-contained
  `<timestamp>.html` per run, written by `improve-codebase-architecture`

A new artifact family gets a new top-level directory. Feature-scoped
artifacts always live under `features/`, never at the root.
