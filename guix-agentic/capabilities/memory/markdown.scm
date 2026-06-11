;;; guix-agentic — generic markdown memory backend (the framework default)
;;;
;;; A <memory-backend> that needs no opinionated store and no custom tool: the
;;; durable layer is a directory of frontmatter markdown notes that the agent
;;; reads and appends with its built-in file tools.  This is what backend-
;;; neutral consumers bind (e.g. the son's `archimedes`); the org/Denote
;;; `pks-memory-backend` lives in the personal consumer channel and is never
;;; imported here.
;;;
;;; The policy fragment + the recall/capture skills carry their content inline
;;; via `plain-file`, so the backend is self-contained — no sidecar .md files.

(define-module (guix-agentic capabilities memory markdown)
  #:use-module (guix gexp)
  #:use-module (guix-agentic packages personas)
  #:use-module (guix-agentic packages skills)
  #:use-module (guix-agentic capabilities memory backend)
  #:export (make-markdown-memory-backend
            markdown-memory-backend))

(define %memory-policy
  (plain-file "memory-policy.md" "\
# Memory navigation policy

You have a three-layer memory.  Read and write by layer; never collapse them.

1. STRUCTURAL (derived) — a regenerable index of the current codebase.  Read it
   for \"what calls X\", \"how is this structured\".  NEVER hand-edit it; it is
   rebuilt from source.
2. EPISODIC (working) — short-lived, per-project notes: what happened, what was
   decided this session, current blockers.  Read it at session start.  Append
   freely and unprompted; low ceremony.
3. DURABLE (semantic) — the long-lived, human-reviewable knowledge store.
   Contribute to it WITHOUT being asked, but only into the capture zone and
   always marked with provenance.  Promotion into the curated core is
   human-confirmed.

Write-authority gradient — freedom DECREASES as durability increases:
- structural: machine-only (regenerate; never hand-edit).
- episodic: append freely, unprompted.
- durable capture zone: write freely, unprompted, but ALWAYS (a) search first
  and append/link rather than duplicate, and (b) stamp provenance
  (source=agent, session id, confidence).
- durable curated core, renames, deletions: PROPOSE; a human confirms.

Capture to the durable store when, and ONLY when: a decision with explicit
rationale is made; an approach is rejected (record why); a pattern crystallises
across touchpoints; a non-obvious constraint or invariant is revealed.  Do NOT
capture routine task completions, commit messages, or trivial edits — git and
episodic memory already hold those.

Use the `memory-recall` skill before reasoning from scratch, and the
`memory-capture` skill at the trigger events above.
"))

(define %recall-skill
  (plain-file "SKILL.md" "\
---
name: memory-recall
description: Recall relevant durable and episodic memory before reasoning from scratch.
---

# memory-recall

At session start, and before any non-trivial decision, consult memory first.

1. Read the most recent episodic notes for this project (the EPISODIC store).
2. Search the durable store ($AGENT_MEMORY_DIR) for notes whose `description`
   frontmatter matches the task; read the matches.
3. Prefer recalled facts over re-deriving them.  If memory and the code
   disagree, trust the code and flag the stale note.
"))

(define %capture-skill
  (plain-file "SKILL.md" "\
---
name: memory-capture
description: Capture a durable, human-reviewable note into the markdown memory store, with dedup and provenance.
---

# memory-capture

Append an atomic note (one claim per file) to the durable store at
$AGENT_MEMORY_DIR.  Trigger only at the events listed in the memory policy.

1. SEARCH first.  Grep the store for the topic.  If a note already covers it,
   APPEND or LINK to that note — do not create a duplicate.
2. Otherwise create `$AGENT_MEMORY_DIR/<slug>.md` with frontmatter:

   ---
   name: <kebab-slug>
   description: <one-line summary, used for recall>
   source: agent
   session: <session id>
   confidence: low | med | high
   ---

   <the claim.  For feedback/decisions add **Why:** and **How to apply:** lines.>
3. Skip the marginal.  A durable store that fills with noise stops being
   reviewable.
"))

(define %memory-policy-fragment
  (make-pi-fragment
   #:name "memory-policy"
   #:kind "append-system"
   #:content %memory-policy
   #:synopsis "Three-layer memory navigation policy (generic)"))

(define %recall-skill-package
  (make-pi-skill
   #:name "memory-recall"
   #:skill-md %recall-skill
   #:synopsis "Recall durable + episodic memory"))

(define %capture-skill-package
  (make-pi-skill
   #:name "memory-capture"
   #:skill-md %capture-skill
   #:synopsis "Capture a durable note (dedup + provenance)"))

(define* (make-markdown-memory-backend
          #:key (dir "/home/rafael/.local/share/agent-memory"))
  "A generic <memory-backend> whose durable store is the markdown directory DIR.
No custom tool: the agent reads/appends notes with its built-in file tools.
DIR is mounted read-write into the L1 sandbox."
  (memory-backend
   (id 'markdown)
   (policy %memory-policy-fragment)
   (skills (list %recall-skill-package %capture-skill-package))
   (tools '())
   (shares (list dir))))

(define markdown-memory-backend (make-markdown-memory-backend))
