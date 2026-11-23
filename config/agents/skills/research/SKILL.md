---
name: research
description: Investigate a question against high-trust primary sources and capture the findings as a Markdown file in the repo. Use when the user wants a topic researched, docs or API facts gathered, or reading legwork delegated to a background agent.
---

# Research

Spin up a **subagent** to do the research, so you keep working while it
reads. Start it with a fresh context window.

Its job:

1. Investigate the question against **primary sources** (official docs, source
   code, specs, first-party APIs), not a secondary write-up. Follow
   every claim back to the source that owns it.
2. Write the findings to a single Markdown file, citing each claim's source.
3. Save the file at the repo directory with a meaningful name:
   `./.scratch/research/<research-slug>.md`. If there is no 
   `./.scratch` directory, put the result at
   `~/tmp/research/<research-slug>.md`.
