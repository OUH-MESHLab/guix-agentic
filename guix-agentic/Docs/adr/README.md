# Architecture Decision Records

`guix-agentic` records decisions as ADRs — there are no separate architecture
docs; the Scheme is the architecture (mirrors the ivs-infrastructure
convention).

## Lifecycle

- Files are `NNNN-kebab-title.md`, numbered monotonically from `0000-template.md`.
- ADRs are **append-only**: never edit an Accepted decision's substance.
  To change one, write a new ADR that **supersedes** it and flip the old one's
  status to *Superseded by NNNN*.
- Default status is **Accepted**. Use *Proposed* only for an RFC opened without
  commitment.
- Every ADR carries a **Conformance** section pinning its invariant to a test
  (here, usually something under `guix-agentic/tests/`).

## Why this matters here

This repo's `#:export` lists are a **public API** — a separate consumer repo
(`archimedes`, and others later) depends on them. Changes to the exported
surface are contract changes and must be recorded as ADRs.

## Index

- [0002 — Agent composition record](0002-agent-composition-record.md)
- [0003 — Agent backend indirection](0003-agent-backend-indirection.md)
- [0004 — L1 sandbox as invocation, not package](0004-l1-sandbox-as-invocation-not-package.md)
- [0005 — pi extensions as packages on a search path](0005-pi-extensions-as-packages.md)
- [0006 — Declarative agent settings.json](0006-declarative-agent-settings.md)
- [0010 — pi from its npm bundle on Guix's node](0010-pi-from-npm-bundle.md)

(0001 — pi first-class from-source — is reserved for follow-up #1.)
