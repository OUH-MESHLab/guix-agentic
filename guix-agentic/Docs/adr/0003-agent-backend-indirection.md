# 0003. Indirect the coding-agent CLI through an `<agent-backend>` record

- **Status:** Accepted
- **Date:** 2026-06-07
- **Deciders:** Rafael Palomar
- **PR:** (initial implementation)

## Context

`pi` is the only backend today, but the design anticipates `hermes`,
`openclaw`, and `claude-code`. The composition layer (ADR-0002) must not bake in
pi's specific env-var names or binary.

A **critical, source-verified finding** shapes this record: pi 0.78.1 has **no
skill environment variable**. It discovers skills only from
`$PI_CODING_AGENT_DIR/skills/*/SKILL.md`, `./.pi/skills/`, or repeatable
`--skill` flags (`dist/core/skills.js`). The plan's original `PI_SKILL_PATH`
assumption was wrong.

## Decision

Define `<agent-backend>` in `(guix-agentic agents backends)` with: `id`,
`launcher` (`#f` ⇒ exec `command` from `PATH`; a package swaps in a from-source
binary), `command`, `config-dir-env`, and `skill-path-env`.

`pi-backend` sets `config-dir-env = "PI_CODING_AGENT_DIR"` (real, verified) and
`skill-path-env = "GUIX_AGENTIC_PI_SKILL_PATH"` — a **framework-owned**
accumulating search-path variable that pi never sees. Skill packages declare it
as a `native-search-path`; the launcher reads it and **symlinks** each skill
into the synthesized `$PI_CODING_AGENT_DIR/skills/`, which *is* the directory pi
discovers. (`--skill` is retained only as a documented regression fallback.)

`launcher = #f` for day-one: exec the pi already in the user's guix-home
profile. From-source pi (follow-up #1) swaps in via one field change.

## Alternatives considered

### Alternative A — pass skills via repeated `--skill` flags

Works, but loses profile-union composition (multiple skill packages merging via
one search path) and backend-neutrality. Kept only as fallback.

### Alternative B — name the search-path var `PI_SKILL_PATH`

Rejected: it would masquerade as a pi-native variable that does not exist,
misleading future readers. The framework-owned name makes the indirection
honest.

## Consequences

- Swapping/adding a backend is a record change, not a rewrite.
- The "pi has no skill env var" constraint is now encoded in code + this ADR, so
  it survives beyond the plan.
- A pi minor-version bump could relocate the skills dir → re-run the smoke test
  on bump (Conformance).

## Conformance

- **Test:** `guix-agentic/tests/test-modules-load.sh` (step 2).
- **Asserts:** a skill package's `share/pi/skills/<name>` is reachable via
  `GUIX_AGENTIC_PI_SKILL_PATH` and lands as `$PI_CODING_AGENT_DIR/skills/<name>`.

## References

- pi 0.78.1 `dist/core/skills.js` (skill discovery), `dist/cli/args.js` (`--skill`).
- ADR-0002. `PLAN.md` Decision #6.
