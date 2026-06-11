# NNNN. <Short imperative title>

- **Status:** Accepted <!-- Proposed (RFC) | Accepted | Superseded by NNNN | Deprecated -->
- **Date:** YYYY-MM-DD
- **Deciders:** <names>
- **PR:** <this PR's number, if any>

## Context

What is the problem? What forces are in play? What constraints (pi config
contract, Guix channel API, sandbox semantics, cross-repo public API) bound the
solution space? Cite specifics — a pi source file/line, a Guix symbol, a
verified behaviour.

## Decision

What did we decide? Be precise — name the module, record field, search-path
variable, or guix-shell flag affected. State it as a present-tense imperative.

## Alternatives considered

### Alternative A — <name>

What it would have looked like; why rejected (be specific about the failure
mode).

## Consequences

What becomes easier / harder? What follow-up work (other ADRs, the public
`#:export` contract, consumer repos) does this imply?

## Conformance

The invariant this ADR encodes, pinned to a concrete test:

- **Test:** `guix-agentic/tests/<name>` (or a documented manual command).
- **Asserts:** one-line summary of what it checks.

## References

- Related ADRs (*Supersedes NNNN*, *Depends on NNNN*).
- pi source / Guix commits / PKS notes that informed this decision.
