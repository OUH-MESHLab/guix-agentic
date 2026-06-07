# guix-agentic — agent instructions

This is a **Guix channel** providing a framework for composable, sandboxed AI agents.
It is the *library*; concrete agents live in separate consumer repos.

## Conventions
- Module naming: `(guix-agentic <subdir> NAME)` mapping to `guix-agentic/<subdir>/NAME.scm`
  (the inner `guix-agentic/` is the module root declared by `(directory "guix-agentic")`).
- `define-record-type*` in the house style (see entelequia `lib/records.scm`).
- This repo's `#:export` lists are a public API — consumer repos depend on them. Treat changes
  as contract changes; document them in an ADR.

## Decisions are ADRs
No separate architecture docs. Record decisions under `guix-agentic/Docs/adr/` following the
ivs-infrastructure convention (Status / Date / Deciders / Context / Decision / Alternatives /
Consequences / Conformance / References; `NNNN-kebab.md`; append-only, supersede don't edit).

## Guix on this host
Missing tools → `guix shell <pkg> -- <cmd>`. Build/test with
`guix build -L . <pkg>` and `guix shell -L . ...`. Pin channels via `channels-lock.scm`.

## Current design
See `PLAN.md` at the repo root.
