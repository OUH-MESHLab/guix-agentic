# 0002. Compose agents as an `<agent>` record rendered to a launcher package

- **Status:** Accepted
- **Date:** 2026-06-07
- **Deciders:** Rafael Palomar
- **PR:** (initial implementation)

## Context

An AI coding agent's identity is a bundle of loosely-coupled parts: a base
backend, a persona/system prompt, project-context files, skills, extra tools,
and a confinement posture. We want these to be **declarative, composable Guix
data** rather than ad-hoc dotfiles, and we want one command to launch the
composed result.

pi (0.78.1, verified from source) reads its config from a single directory
(`PI_CODING_AGENT_DIR`, default `~/.pi/agent`): `SYSTEM.md` (replaces the system
prompt), `APPEND_SYSTEM.md` (appends), `AGENTS.md` (context), and `skills/*/SKILL.md`.
That directory is the integration seam.

The repository root is the Guile module root: `(guix-agentic <sub> NAME)` maps
to `guix-agentic/<sub>/NAME.scm`. So `.guix-channel` declares `(directory ".")`
and `-L <repo>` (local dev) resolves identically to channel consumption.

## Decision

Model an agent as a single `define-record-type*` `<agent>` (name, backend,
system, append-system, agents-md, skills, extra-packages, sandbox, egress) in
`(guix-agentic agents core)`. Two pure builders turn it into Guix artifacts:

- `agent->package` emits `bin/<name>` — a generated POSIX-sh **launcher** that,
  at runtime, mktemp's a private `PI_CODING_AGENT_DIR`, copies the baked persona
  fragment store paths into `SYSTEM.md`/`APPEND_SYSTEM.md`/`AGENTS.md`, symlinks
  discovered skills into `skills/`, then execs the backend (optionally inside an
  L1 container, see ADR-0004).
- `agent->manifest-entries` returns the package list for `packages->manifest`
  (launcher + skills + extra tools).

Persona is **baked at build time** (store paths in the script); skills are
resolved **at runtime** from the profile search path so the same launcher works
across skill-set changes without a rebuild.

The exported surface (`agent`, `<agent>` accessors, `agent->package`,
`agent->manifest-entries`) is a public contract for consumer repos.

## Alternatives considered

### Alternative A — write the config dir as a build-time package

Bake a complete `PI_CODING_AGENT_DIR` as a store directory and point pi at it.
Rejected: the store is read-only, but pi writes sessions/state into its config
dir; and skills could not then be composed per-invocation from the profile.

### Alternative B — a launcher gexp/program-file instead of generated sh

Cleaner Scheme, but the runtime needs `mktemp`/`ln`/`cat` plumbing and must be
trivially auditable by the user; a plain generated shell script is the smallest
legible artifact and avoids pulling Guile into the runtime closure.

## Consequences

- One declarative record composes to both a runnable binary and a manifest.
- The `#:export` list is now load-bearing across repos (ADR discipline applies).
- Persona changes require a rebuild; skill changes do not.
- pi version drift could move the config-dir contract — pinned by Conformance.

## Conformance

- **Test:** `guix-agentic/tests/test-modules-load.sh` (step 2) builds
  `tests/smoke-agent.scm` and runs the launcher with a `bash` stub backend.
- **Asserts:** the synthesized `$PI_CODING_AGENT_DIR` contains
  `APPEND_SYSTEM.md` with the persona marker and a `skills/<name>` symlink.

## References

- pi 0.78.1 `dist/core/resource-loader.js`, `dist/config.js` (config contract).
- ADR-0003 (backend indirection), ADR-0004 (L1 sandbox).
- `PLAN.md` §"Verified against pi 0.78.1 source".
