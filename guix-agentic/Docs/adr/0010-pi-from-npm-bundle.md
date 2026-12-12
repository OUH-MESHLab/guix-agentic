# 0010. Package pi from its npm bundle on Guix's node

- **Status:** Accepted
- **Date:** 2026-12-12
- **Deciders:** Rafael Palomar
- **PR:** (this branch, `pkg/pi-bundle`)

## Context

Every consumer took pi from guix-openclaw as
`node-earendil-works-pi-coding-agent-0.78.1`: one package out of 944
generated `node-build-system` definitions.  That channel rebinds
`node-build-system` to a vendored node **22.14.0**, because npm 11 (bundled
with Guix's node 24) exits 1 with no message when running `npm --install-links`
against `file:///gnu/store` dependencies.  Three costs followed:

- No build farm builds a personal channel, and the vendored node pins its
  source but not its inputs, so each Guix bump rebuilds node 22.14 from source
  (~1–1.75 h) on every machine that runs an agent.
- pi declares `"engines": {"node": ">=22.19.0"}` and ran below its own minimum.
- The pin fell far behind: 0.78.1 against upstream 1.10.0 (2026-12-11).

Since 1.x the npm tarball ships `dist/bundle/cli.js` with every JS dependency
inlined.  Read from the bundle, not assumed:

- Bundle mode is hard-wired (`isBundledNode=!0`).  In it, the jiti extension
  loader runs with `virtualModules` and `tryNative:false`, and its
  `VIRTUAL_MODULES` table serves `@earendil-works/pi-coding-agent`, `pi-tui`,
  `pi-ai` (with `/compat`, `/models`, `/oauth`), `pi-agent-core`, `typebox`
  (with `/compile` and `/value`), `@sinclair/typebox`, and the `@mariozechner/*`
  aliases.  So ADR-0005's "an extension needs no node_modules" still holds.
- The only imports left outside node's built-ins are
  `@silvia-odwyer/photon-node` (image resizing, loaded lazily), `quickjs-wasi`
  (code mode) and optional `@aws-sdk` signers.  The first two are WebAssembly,
  have no dependencies and no install scripts.
- `PI_PACKAGE_DIR` is documented as "Override package directory (for Nix/Guix
  store paths)".  `PI_SKIP_VERSION_CHECK` turns off the update check.

Verified: `node dist/bundle/cli.js --version` prints `1.10.0` on Guix's
substituted node 24 with no `node_modules` present.

## Decision

Add `(guix-agentic packages pi)` exporting **`pi-coding-agent`**, built with
`copy-build-system`:

- The `@earendil-works/pi-coding-agent` tarball goes to
  `lib/node_modules/@earendil-works/pi-coding-agent/`.  The `photon-node` and
  `quickjs-wasi` tarballs go into its `node_modules/`.
- `bin/pi` is a bash launcher.  It sets `PI_PACKAGE_DIR` (to the store path)
  and `PI_SKIP_VERSION_CHECK=1`, each overridable, then `exec`s Guix's `node`
  on `dist/bundle/cli.js`.

The backend contract does not change: `pi-backend` still runs `pi` from
`PATH`, and consumers replace the package they add to the profile.

## Alternatives considered

### A — stay on guix-openclaw's from-source graph

This keeps building every JS dependency from source, but at the cost of the
node 22.14 rebuild on every Guix bump, a pi running below its engines floor,
and 944 definitions regenerated for every pi bump.  Rejected: nobody reviews
the "from source" part (it is generated), and it is what kept pi stuck.

### B — fix `node-build-system` for npm 11, move the graph to node 24

Copy local `file:` dependencies to a writable place before `npm install`.  That
work belongs upstream in Guix and is still worth doing, but pi no longer needs
it: the bundle has already flattened the graph.

### C — reserved ADR-0001, "pi first-class from source"

Building pi's monorepo (esbuild bundling over the full dependency tree) would
recreate alternative A's graph for an artefact upstream already publishes.
This ADR takes the opposite direction; 0001 stays reserved but unlikely.

## Consequences

- A pi bump changes one version and three hashes, with nothing to compile.
- Agents no longer depend on guix-openclaw for pi.  The one remaining reason a
  consumer needs it is alpha-agent `mcp.scm`, which bundles the MCP SDK and zod
  from guix-openclaw.  pi 1.10 depends on `@earendil-works/pi-mcp`; check
  whether that replaces `mcp.scm` before dropping the channel.
- 0.78.1 → 1.10.0 is a major jump.  Before switching an agent, check its
  extensions, `models-config` (`models.json`) and settings against 1.10 —
  alpha first, then the household agents.
- Trade-off: the JS is upstream's minified bundle, not something we built.  The
  same holds for the claude-code and opencode packages consumers already use.

## Conformance

- **Test (manual):**
  `guix build -L . -e '(@ (guix-agentic packages pi) pi-coding-agent)'`,
  then `$out/bin/pi --version` and `guix gc -R $out | grep -E 'node-[0-9]'`.
- **Asserts:** pi reports its package version, and the only node in its closure
  is Guix's own `node` (no vendored node).

## References

- ADR-0003 (backend indirection: pi from `PATH`), ADR-0005 (extensions need no
  node_modules — still true through the bundle's virtual modules).
- guix-openclaw `packages/node-22.scm` and `node-openclaw-deps.scm` (the npm 11
  workaround this replaces for pi).
