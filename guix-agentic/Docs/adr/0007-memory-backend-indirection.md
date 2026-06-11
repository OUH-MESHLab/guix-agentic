# 0007. Indirect durable memory through a `<memory-backend>` record

- **Status:** Accepted
- **Date:** 2026-06-11
- **Deciders:** Rafael Palomar
- **PR:** (memory-backend branch)

## Context

`pi` ships with no memory — sessions are logged as transcripts but never
recalled. We want a **three-layer** memory (structural / episodic / durable)
that composes like the rest of an `<agent>` (ADR-0002): packaged fragments,
skills, and tools accumulated through one `guix shell`.

The durable layer is the hard one. The user's durable store is PKS — a Denote /
org-mode Zettelkasten — chosen *precisely because* it is human-readable,
-reviewable, and -contributable. That opinionation must not leak into this
framework channel (which holds no agent-specific content), and a second consumer
(the son's `archimedes`) must get durable memory **without** PKS at all.

A composition constraint shapes the design: `sandbox-meet` (ADR-0004)
**intersects** read-write `share` mounts — most-restrictive-wins. Durable memory
lives *outside* the agent's cwd, so its rw mounts can never be contributed
through meet; meet only ever removes shares.

## Decision

Define `<memory-backend>` in `(guix-agentic capabilities memory backend)` with:
`id`, `policy` (an append-system fragment), `skills`, `extensions`, `tools`
(CLIs on PATH), `shares` (rw dirs the store needs in L1), and `exposes` (ro).

`with-memory` folds a backend into an agent: policy prepended to
`append-system`; skills/extensions/tools unioned; and `shares`/`exposes`
**unioned onto the agent's own `<sandbox>`** via functional update — *not*
through `sandbox-meet`. Enabling memory therefore relaxes L1 confinement, by
design and visibly at the call site.

The framework ships one generic instance, `markdown-memory-backend` (a directory
of frontmatter notes, no custom tool, no opinions) in
`(guix-agentic capabilities memory markdown)`. The opinionated
`pks-memory-backend` (denotecli / Denote / org) lives in the **alpha-agent
consumer channel** and is never imported here. Same interface; the son's agent
binds markdown, the user's binds PKS.

Episodic memory stays a separate ephemeral store (per-project), not the durable
backend — folding high-volume session chatter into the durable store would flood
it and destroy its reviewability.

## Alternatives considered

### Alternative A — hardwire PKS as the durable layer

Rejected: it imports org-mode/denotecli into a framework that is meant to hold no
agent-specific content, and it denies the son's agent a durable layer.

### Alternative B — contribute memory's rw shares via `sandbox-meet`

Rejected: meet intersects rw shares and can never widen them. The shares must be
added to the agent's own sandbox; `with-memory` does exactly that.

### Alternative C — generic markdown store + a "promote to PKS" sync step

Rejected by the user: it creates two sources of truth and a sync gap — the very
duplication PKS's "promote, don't duplicate" rule exists to prevent. PKS is
chosen *because* it is human-contributable, so the user's agent writes Denote
directly through `pks-memory-backend`; markdown is only the generic/default
backend for agents that have no PKS.

## Consequences

- Swapping or adding a durable store is a record + `with-memory` binding, not a
  rewrite. Backend-neutrality matches ADR-0003's agent-backend indirection.
- Org-mode/Denote opinionation is quarantined in the consumer channel; the
  framework stays content-free.
- `with-memory` is the single, auditable place where L1 confinement is widened
  for memory access — the relaxation is explicit, not a hidden side effect.
- Episodic-vs-durable separation is policy, encoded in the fragment; the
  backend only owns the durable layer.

## Conformance

- **Test:** `guix-agentic/tests/test-modules-load.sh` (module-load step).
- **Asserts:** `(guix-agentic capabilities memory backend)` and `… markdown`
  load; and `with-memory` applied to a sandboxed agent yields a sandbox whose
  `share` list contains the backend's durable dir (proving the meet-bypass
  widening).

## References

- ADR-0002 (agent composition), ADR-0003 (agent-backend indirection),
  ADR-0004 (sandbox as invocation; rw-share intersection).
- `PLAN.md`; design discussion 2026-06-11 (three-layer memory, PKS as bound
  backend, markdown as default).
