# guix-agentic

A declarative Guix channel for **composable, sandboxed AI agents**.

`guix-agentic` is a *framework* channel: it provides the Scheme primitives to compose an
AI coding agent — its persona, project context, and skills — together with two guardrail
layers, and launch the result through a single `guix shell` command.

- **L1 — sandbox**: OS-level confinement via `guix shell -C` (kernel-enforced, intent-blind).
- **L2 — egress secret redaction**: redaction rules expressed as Scheme data, compiled into a
  filter behind a TLS-intercepting proxy (scaffold first, kernel-enforced topology as follow-up).

`pi` ([@earendil-works/pi-coding-agent](https://github.com/earendil-works/pi)) is the
first-class backend; the design anticipates `hermes`, `openclaw`, and `claude-code`.

This repository contains **no agent-specific content** — concrete agents live in their own
consumer repos that depend on this channel (e.g. the `archimedes` teaching agent).

## Status

Bootstrapping. The current design lives in [`PLAN.md`](./PLAN.md). The repository is
**ADR-based** — architectural decisions are recorded under `guix-agentic/Docs/adr/`; the
Scheme is the architecture.

## Layout (target)

```
guix-agentic/
  packages/    pi, skills factory (make-pi-skill), persona factory (make-pi-fragment)
  agents/      <agent>, <agent-backend>, builders, pi-backend
  guardrails/  <sandbox> (L1); redaction rules + generated filter (L2)
  Docs/adr/    architecture decision records
  tests/       module-load + smoke-agent self-validation
```

## Consuming it

A consumer repo declares this channel as a dependency in its `.guix-channel`, then composes an
agent and launches it:

```
guix shell -L . -L /path/to/guix-agentic -m manifests/<agent>.scm -- <agent>
```
