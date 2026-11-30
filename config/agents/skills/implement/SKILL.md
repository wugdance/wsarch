---
name: implement
description: "Implement a piece of work based on a spec or set of tickets."
disable-model-invocation: true
---

Implement the work described by the user in the spec or tickets.

If the user passes a ticket reference, fetch it from the ticket directory 
`./.scratch/<feature-slug>/tickets` and state its title before starting. If
the reference is ambiguous, ask.

Call the Skill tool with "tdd" where possible, at pre-agreed seams.

Run typechecking regularly, single test files regularly, and the full test 
suite once at the end.

Once done, call the Skill tool with "code-review" to review the work.

When the work passes review, update its ticket file: tick the acceptance
criteria that now hold and set **Status** to `done`. The next ticket's
blockers read from that.

Commit your work to the current branch.
