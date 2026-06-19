# 0008. Project provisioning capability: bare repo + worktrees

- **Status:** Accepted
- **Date:** 2026-06-19
- **Deciders:** Rafael Palomar
- **PR:** (project-provisioning capability)

## Context

When an agent is told to "clone a project and start working", a plain `git clone`
yields a single working tree on a single branch. That is wrong for the
multi-agent case this framework targets: several agents working the same repo
need independent checkouts (so trees don't collide) but should share one object
store (so they don't each re-download the history). Git already solves this with
a bare repository plus `git worktree`; nothing in guix-agentic exposed that
layout, so each consumer would reinvent it ad hoc.

The existing capability modules (`capabilities/structural`,
`capabilities/memory/episodic`) establish the house pattern: a small POSIX-sh CLI
packaged via `trivial-build-system`, paired skills via `make-pi-skill`, and a
`with-<cap>` composer that adds the tool + skills to an `<agent>`. Structural
also established that a cwd-only capability needs no sandbox share (the agent's
sandbox already maps cwd).

## Decision

Add `(guix-agentic capabilities provisioning)` exporting `project-provision-cli`,
`provisioning-skills`, and `with-provisioning`.

- The CLI `project-provision {clone|worktree|remove|list|path}` lays a clone out
  as `<root>/.bare/` (shared object store) + `<root>/.git` (gitdir pointer) + one
  worktree directory per branch/agent. `clone` normalises the bare remote to a
  `refs/remotes/origin/*` fetch layout and adds a primary worktree for the
  default branch; `worktree <name>` adds an isolated checkout on a new branch.
- `with-provisioning` adds the tool + the `provision-project` /
  `provision-worktree` skills, and — like `with-structural` — adds **no** sandbox
  share: provisioning works in cwd; cloning uses the agent's own `network`
  posture, which this capability does not touch.

## Alternatives considered

### Alternative A — leave cloning to plain `git` on PATH

What every agent has today. Rejected: produces a single-tree, single-branch
layout that serialises multi-agent work or forces manual `git worktree`
plumbing per consumer. The framework should ship the multi-agent-ready layout
once.

### Alternative B — a heavier provisioning service (MCP server / daemon)

Rejected: violates the established light "CLI + README skill" surface; adds a
closure and a moving part for what is a thin wrapper over `git worktree`.

## Consequences

- Consumers (e.g. `alpha-agent`) get `with-provisioning` to compose; "clone and
  start working" produces the bare+worktrees layout by default.
- New public `#:export` surface: `project-provision-cli`, `provisioning-skills`,
  `provisioning-clone-skill`, `provisioning-worktree-skill`, `with-provisioning`.
- The CLI assumes `git` ≥ 2.x worktree semantics (propagated as a package input).

## Conformance

- **Test:** manual — `guix shell -e '(@ (guix-agentic capabilities provisioning)
  project-provision-cli)' -- sh -c 'project-provision clone <url> p && cd p &&
  project-provision worktree agent-a && project-provision list'`.
- **Asserts:** `clone` creates `.bare/` + a default-branch worktree; `worktree`
  adds a second isolated checkout on its own branch; `list` shows both.

## References

- ADR-0004 (L1 sandbox as invocation): why cwd-only capabilities add no share.
- `capabilities/structural.scm`, `capabilities/memory/episodic.scm` (the CLI +
  skill + composer pattern this follows).
- alpha-agent ADR-0002 (project onboarding) — the consumer that pairs PKS
  identification with provisioning.
