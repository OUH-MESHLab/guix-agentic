# 0005. Compose pi extensions as packages on a search path

- **Status:** Accepted
- **Date:** 2026-06-07
- **Deciders:** Rafael Palomar
- **PR:** (initial implementation)

## Context

pi (0.78.1) has an extension system: TypeScript modules that register
LLM-callable tools, intercept tool calls (block/modify), add commands, and
render custom UI. They are **auto-discovered** from
`$PI_CODING_AGENT_DIR/extensions/*.ts` and `.../extensions/*/index.ts`
(verified: `docs/extensions.md`, "Extension Locations").

This is the same injection shape the framework already uses for skills
(ADR-0003): a directory under the synthesized config dir that pi scans. Two
properties make extensions package cleanly:

1. **No `node_modules` needed for self-contained extensions.** Imports
   (`@earendil-works/pi-coding-agent`, `typebox`, `@earendil-works/pi-tui`, and
   node built-ins) are provided by pi's own runtime. An extension that imports
   only these is a single `.ts` file with no install step.
2. Extensions are *content*, like skills/personas — they belong in consumer
   repos, with the framework owning only the composition machinery.

## Decision

Add `make-pi-extension` in `(guix-agentic packages extensions)`, mirroring
`make-pi-skill`: it builds a trivial package installing
`share/pi/extensions/<name>/index.ts` (+ optional `#:extra-data`) and declares
an accumulating `native-search-path` on the **framework-owned** variable
`GUIX_AGENTIC_PI_EXTENSION_PATH` (files `share/pi/extensions`).

`<agent>` gains an `extensions` field. The launcher symlinks each
`$GUIX_AGENTIC_PI_EXTENSION_PATH/*/` into `$PI_CODING_AGENT_DIR/extensions/`
(the dir pi discovers) — a line-for-line clone of the skills symlink loop.
`<agent-backend>` gains `extension-path-env` so the variable name is the
backend's to choose. Extension packages join `agent->manifest-entries`.

## Alternatives considered

### A — ship extensions with vendored `node_modules`
Only needed when an extension has real npm deps; supported via `#:extra-data`
(co-located `package.json` + `node_modules`), but not the default. Most
extensions are self-contained.

### B — a distinct mechanism from skills
Rejected: extensions and skills have identical injection semantics
(search-path → symlink into config dir). Reusing the pattern keeps one mental
model and one launcher loop shape.

## Consequences

- Adding an extension to an agent is one list entry; packaging one is one
  `make-pi-extension` call.
- The "self-contained extension needs no node_modules" fact is encoded in code
  + this ADR, so it survives.
- A pi version that relocates the extensions dir → re-run the smoke test on
  bump (Conformance).

## Conformance

- **Test:** `guix-agentic/tests/test-modules-load.sh` step 2 +
  `tests/smoke-agent.scm` (now carries `smoke-extension`).
- **Asserts:** an extension package's `share/pi/extensions/<name>/index.ts` is
  reachable via `GUIX_AGENTIC_PI_EXTENSION_PATH` and lands as
  `$PI_CODING_AGENT_DIR/extensions/<name>/index.ts` (marker `SMOKE-EXTENSION-MARKER`).

## References

- pi 0.78.1 `docs/extensions.md` (locations, `registerTool`, `tool_call` block,
  image content), `examples/extensions/permission-gate.ts`.
- ADR-0002 (composition), ADR-0003 (backend + skill search path).
