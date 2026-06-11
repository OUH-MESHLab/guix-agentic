# 0004. Express L1 confinement as a `<sandbox>` rendered to `guix shell -C`

- **Status:** Accepted
- **Date:** 2026-06-07
- **Deciders:** Rafael Palomar
- **PR:** (initial implementation)

## Context

L1 is OS-level, intent-blind confinement (kernel-enforced; peer to NVIDIA
NemoClaw's OpenShell). Guix already ships exactly this: `guix shell -C` builds a
container with a minimal, explicit filesystem and network view. Confinement is a
property of *how a process is invoked*, not an additive package — you cannot
"install" less access.

Verified inversion: `guix shell -C` has **no network by default**; `-N`
*enables* it. So `'none` must render no flag and `'open` must render `-N`.

A wrinkle: a `-C` container only sees the store closures of the packages it is
given. The day-one backend (`pi`) comes from the user's profile, not from a
package in the agent's manifest, so naively it is absent inside the container.

## Decision

Define `<sandbox>` in `(guix-agentic guardrails sandbox)` as plain data
(network, expose, share, no-cwd?, cwd, user, preserve, extra-flags).
`sandbox->guix-shell-args` renders it to `guix shell -C …` flags (pure,
unit-tested). Composition is **meet** (`sandbox-meet`): network lattice
`none ⊏ allowlist ⊏ open`, RO `expose` unions, RW `share` intersects, `no-cwd?`
ORs — most-restrictive-wins.

The launcher applies it by **re-execing the backend inside `guix shell -C`**
(the outer wrapper builds the container; the backend never self-sandboxes). To
make the backend runnable inside, the launcher exposes the resolved binary's
store closure (`guix gc --requisites`) and reuses the launcher's own profile via
`-p "$GUIX_ENVIRONMENT"` so the agent's tools/skills are on `PATH`. The private
`PI_CODING_AGENT_DIR` is bind-mounted `--share` and carried in via `--preserve`.

`sandbox = #f` on an agent disables the container (used by the in-repo
composition smoke test).

## Alternatives considered

### Alternative A — bubblewrap / a bespoke namespace wrapper

Reimplements what `guix shell -C` already does and diverges from the Guix-native
posture. Rejected.

### Alternative B — make the sandbox an additive package on the manifest

Category error: confinement removes access; a package adds it. Rejected
(this ADR's title).

### Alternative C — let pi self-sandbox

pi has no such capability and it would be intent-aware, not kernel-enforced.

## Consequences

- The same `<sandbox>` data both renders flags and composes by meet.
- Full enforcement works **today** without a from-source pi, via closure
  exposure; when pi becomes a manifest package (follow-up #1), `-p` covers it
  and the closure-expose path becomes a no-op.
- TLS to a cloud API inside `-C` needs the CA bundle — handled by
  `--preserve='^SSL_CERT'` and the exposed closure; revisit per backend.
- Allowlist networking is not enforced at L1 (renders as `-N`); that is L2's job
  (follow-up #2/#3).

## Conformance

- **Test:** `guix-agentic/tests/test-modules-load.sh` (steps 1 and 3) +
  `tests/smoke-sandbox.scm`.
- **Asserts:** `'none`⇒no `-N`, `'open`⇒`-N`, meet picks most-restrictive; and a
  container can write its rw `--share` (persisted to host) but **cannot** read a
  host file outside it or write the store.

## References

- ADR-0002 (composition), ADR-0003 (backend). `PLAN.md` §L1.
- `guix shell -C/-N/--share/--expose/--preserve/-p` semantics.
