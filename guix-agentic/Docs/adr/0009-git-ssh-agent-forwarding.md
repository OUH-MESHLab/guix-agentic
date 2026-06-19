# 0009. SSH-agent forwarding into the L1 sandbox (git over SSH)

- **Status:** Accepted
- **Date:** 2026-06-19
- **Deciders:** Rafael Palomar
- **PR:** (git-ssh capability)

## Context

A sandboxed agent (`guix shell -C`) has no git credentials: the container
carries in neither `$SSH_AUTH_SOCK` nor an `ssh` client, so cloning or pushing a
PRIVATE repository fails. The provisioning capability (ADR-0008) lets an agent
lay out a clone, but only for repos it can actually reach — public, or via some
credential. Trusted personal agents whose job is working on the user's own repos
need to authenticate as the user.

Two facts shape the mechanism: the SSH-agent socket path is only known at
*runtime* (e.g. a gpg-agent ssh socket under `$XDG_RUNTIME_DIR`), so it cannot be
a static `<sandbox>` share; and the launcher is the one component that runs at
invocation time.

## Decision

Add a boolean `forward-ssh-agent?` field to `<agent>` (default `#f`). When set
and the agent is sandboxed, the generated launcher emits, at runtime:

- `--share=$SSH_AUTH_SOCK --preserve=^SSH_AUTH_SOCK$` (only if the socket exists),
- `--expose=$HOME/.ssh/known_hosts` (read-only, if present) so host-key
  verification passes.

The `(guix-agentic capabilities git-ssh)` capability `with-git-ssh` flips the
flag and adds `openssh` (the `ssh` client) to the agent's profile so git can use
it inside the container.

## Alternatives considered

### Alternative A — static `<sandbox>` share of the socket path

Rejected: the agent socket path is runtime/host-specific (gpg-agent under
`/run/user/<uid>/…`); baking it into the launcher is fragile and non-portable.

### Alternative B — inject a token via HTTPS credential helper

Rejected as the default: handling the user's token into the container is more
exposure than forwarding an agent socket, and does not cover push-as-the-user
across hosts the way the existing agent keys do.

## Consequences

- A `forward-ssh-agent?` agent can act as the user against any host the forwarded
  agent's keys reach — a real confinement relaxation. Document it at each use
  site; reserve for trusted agents.
- New public surface: the `<agent>` field/accessor `forward-ssh-agent?` and
  `with-git-ssh`.
- `openssh` joins the profile of any agent that opts in.

## Conformance

- **Test:** manual — build a `(forward-ssh-agent? #t)` agent's launcher and grep
  for the runtime `SSH_FWD` block + `--share=${SSH_AUTH_SOCK}`.
- **Asserts:** the sandboxed exec line includes `$SSH_FWD`; the block is absent
  when the flag is `#f`.

## References

- ADR-0004 (sandbox as invocation), ADR-0008 (provisioning — the capability this
  unblocks for private repos).
- alpha-agent ADR-0003 (the trusted consumer that enables it).
