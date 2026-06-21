;;; guix-agentic — Layer 1 (codegraph backend): code knowledge graph
;;;
;;; A richer structural layer than the ctags-based `structure` CLI: a
;;; tree-sitter + SQLite code knowledge graph (symbols, call chains, imports,
;;; change-impact), queried over a fast local CLI.  Like the generic structural
;;; layer it is a DERIVED, regenerable cache that lives in the working tree
;;; (.codegraph/) — so, again, NO out-of-cwd sandbox share is needed; the index
;;; sits in cwd, which the agent's sandbox already maps.
;;;
;;; The codegraph TOOL itself is packaged in a separate channel
;;; (guix-codegraph).  `with-codegraph` takes the tool as an ARGUMENT rather
;;; than importing it, so this framework module carries no dependency on that
;;; channel — the consumer (e.g. alpha-agent) supplies the package:
;;;     (with-codegraph base-agent codegraph)
;;; This mirrors `with-memory`, which takes its backend as data.

(define-module (guix-agentic capabilities codegraph)
  #:use-module (guix gexp)
  #:use-module (guix-agentic packages skills)
  #:use-module (guix-agentic agents core)
  #:export (codegraph-navigate-skill
            codegraph-index-skill
            codegraph-skills
            with-codegraph))

;;; --- skills ----------------------------------------------------------------

(define %navigate-md
  (plain-file "SKILL.md" "\
---
name: codegraph-navigate
description: Query the code knowledge graph instead of grepping the tree blindly.
---

# codegraph-navigate

Before reading files blind, ask the graph (append --json for machine output):

    codegraph query <text>        # find symbols by name / text
    codegraph node <name>         # a symbol's source + caller/callee trail
    codegraph callers <symbol>    # who calls it
    codegraph callees <symbol>    # what it calls
    codegraph explore <query...>  # relevant symbols' source + call paths, one shot
    codegraph impact <symbol>     # what changing it would affect
    codegraph files               # project file structure from the index

The graph is a derived cache in `.codegraph/`.  If a query is empty or looks
stale, run `codegraph sync` (or `codegraph init` if there is no index yet).
Trust the source over the index when they disagree.
"))

(define %index-md
  (plain-file "SKILL.md" "\
---
name: codegraph-index
description: Build or refresh the code knowledge graph for the current repo.
---

# codegraph-index

    codegraph init     # first time in a repo: build the index
    codegraph sync     # refresh after changes
    codegraph status   # index statistics

The index lives in `.codegraph/` (a local SQLite database; add it to
`.gitignore`).  It is regenerable and disposable — never hand-edit it.  Run
`codegraph init` at the start of work in an unfamiliar repo.
"))

(define codegraph-navigate-skill
  (make-pi-skill
   #:name "codegraph-navigate"
   #:skill-md %navigate-md
   #:synopsis "Query the code knowledge graph (query/node/callers/callees/explore)"))

(define codegraph-index-skill
  (make-pi-skill
   #:name "codegraph-index"
   #:skill-md %index-md
   #:synopsis "Build/refresh the code knowledge graph for a repo"))

(define codegraph-skills
  (list codegraph-navigate-skill codegraph-index-skill))

;;; --- composition -----------------------------------------------------------

(define (with-codegraph a tool)
  "Return agent A with the codegraph structural layer composed in: TOOL (the
codegraph package, supplied by the consumer channel) on PATH plus the
navigate/index skills.  Like `with-structural', adds NO sandbox share — the
.codegraph/ index lives in cwd, which the agent's sandbox already maps.  TOOL is
passed in (not defaulted) so guix-agentic needs no dependency on the
guix-codegraph channel."
  (agent
   (inherit a)
   (skills (append codegraph-skills (agent-skills a)))
   (extra-packages (cons tool (agent-extra-packages a)))))
