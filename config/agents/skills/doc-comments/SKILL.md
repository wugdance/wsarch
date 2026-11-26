---
name: doc-comments
description: Write, edit, or review doc comments — interface documentation attached to code (docstring, JSDoc, rustdoc, javadoc) — in any language. Use when writing or trimming doc comments, reviewing them, or moving contract text between a doc comment, an ADR, and the glossary.
---

# Doc comments

A doc comment is the language's mechanism for **interface documentation read
at the point of use**: the docstring, JSDoc block, rustdoc `///`, javadoc —
whatever surfaces in hover tooltips, `help()`, IDE popups, and generated
reference while someone decides whether and how to call the thing right now.
Every sentence must earn its place against that moment of reading.

The underlying principle: the interface is a stable contract a client uses
without reading the module's code. A doc comment describes what is invisible
from the code; it sits at a higher level than the implementation, and a
comment that restates the code is written at the wrong level.

## The rule

**Interface, not implementation.** Enough information to write a call to the
function without reading the function's code: calling syntax and semantics,
never implementation detail unless the caller needs it.

A doc comment contains, and only this:

1. **Purpose** — a one-line summary in command form ("Do this", "Return
   that"), not a description.
2. **The caller's contract** — what the signature cannot say: error cases
   with their concrete types, side effects, mutation guarantees, ordering,
   restrictions on when it can be called.
3. **Non-obvious why at the boundary** — only what would surprise a caller;
   long rationale becomes a link ("see ADR 0001"). The doc comment links; it
   does not restate.

Per object type: modules — purpose plus the exported names with one-line
summaries; classes — behavior plus the public surface.

## What does not belong

- **Signature reiteration** — types and parameter names are introspectable;
  the signature and the type system carry them.
- **No-new-information prose** — a doc comment that adds nothing beyond the
  name, signature, and types should not exist.
- **Rules restated from elsewhere** — a bullet list duplicating the enforcing
  code, a sibling doc comment, an ADR, or a test (see one home).
- **Design history and plans** — extraction narratives, migration stories,
  rejected alternatives: decision records belong in ADRs
  ([ADR-FORMAT.md](../domain-modeling/ADR-FORMAT.md)), vocabulary in
  GLOSSARY.md.
- **Metadata** — license and author info.

## One home

Every fact has exactly one authoritative home; every other mention is a
link. Signatures live in code, behavioral contracts in doc comments,
tricky-why in body comments, design decisions in ADRs. When two objects
document the same thing — a method and its standalone-function equivalent —
the detailed documentation lives once and the twin refers to it. A duplicate
is not redundancy, it is staleness debt: a comment that contradicts its code
is worse than none. Before deleting content, confirm its home covers it;
after moving it, leave a pointer only where callers of the old location need
one.

## Two artifacts

Doc comments serve the caller; body comments serve the reader of the
implementation. The zero-comment rule binds body comments — internal
documentation included: when an internal helper's contract would surprise a
maintainer, write it as a doc comment, not a body comment. A public interface
with no doc comment is a missing contract, not restraint: every public
module, class, and function carries one.

## Reviewing

Hunt the two failure modes: the **spec-in-doc-comment** (rule lists
duplicating the enforcing code or an ADR — feels rigorous, rots silently)
and the **design-doc-in-doc-comment** (history no one hovering at the point
of use needs). Also check: every guarantee matches actual code behavior, the
summary line is command form, and concrete error types are named where the
contract lives.
