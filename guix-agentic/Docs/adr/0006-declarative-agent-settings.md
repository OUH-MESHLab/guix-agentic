# 0006. Compose pi `settings.json` declaratively via an agent `settings` field

- **Status:** Accepted
- **Date:** 2026-06-07
- **Deciders:** Rafael Palomar
- **PR:** (model-selection work)

## Context

An agent needs to pin model/provider policy: which provider and model run by
default, the thinking level, and which models the `/model` menu may offer
(`enabledModels`). pi reads all of this from `settings.json` in
`PI_CODING_AGENT_DIR` (verified: `docs/settings.md`, `settings-manager.js`
`globalSettingsPath = join(agentDir, "settings.json")`). A project-local
`.pi/settings.json` overrides it.

The framework already synthesizes `PI_CODING_AGENT_DIR`, so settings are just
one more composed file — but there was no field for them, so model policy could
only be passed as launch flags (not declarative, not reproducible).

## Decision

Add a `settings` field to `<agent>` (default `#f`) holding a **file-like** (a
`local-file`/`plain-file` containing JSON). The launcher copies it to
`$PI_CODING_AGENT_DIR/settings.json` (mirroring the SYSTEM.md singleton copy).
`#f` ⇒ no settings file written; pi falls back to its own defaults.

The field is a raw file, not a Scheme→JSON serializer: the consumer ships an
explicit, reviewable `settings.json`. This keeps the framework dumb (copy a
file) and avoids depending on a JSON library in the launcher builder.

## Alternatives considered

### A — a `make-pi-settings` helper taking a Scheme alist
Nicer ergonomics, but needs a JSON serializer in the build environment and hides
the literal config. Can be layered on later as a convenience that *produces* the
file-like this field accepts; not needed for the contract.

### B — pass `--provider`/`--model` at launch only
Rejected as the default mechanism: not declarative, not reproducible, and a
10-year-old's launcher should need no flags. Launch flags still override the
baked file (pi precedence), so this remains available.

## Consequences

- Model/provider/thinking/`enabledModels` policy is declarative and lives with
  the agent definition.
- A project-local `.pi/settings.json` in the learner's repo still overrides the
  baked file (pi precedence) — acceptable, same dynamic as the persona
  (ADR-0001 of archimedes).
- The settings file is a singleton (like SYSTEM.md), not a unioning search path.

## Conformance

- **Test:** `guix-agentic/tests/test-modules-load.sh` step 2 +
  `tests/smoke-agent.scm` (now carries a `settings` plain-file).
- **Asserts:** the agent's `settings` file lands verbatim at
  `$PI_CODING_AGENT_DIR/settings.json` (marker `SMOKE-SETTINGS-MARKER`).

## References

- pi 0.78.1 `docs/settings.md`, `docs/providers.md`, `dist/core/settings-manager.js`.
- ADR-0002 (composition). archimedes ADR-0006 (a concrete model policy).
