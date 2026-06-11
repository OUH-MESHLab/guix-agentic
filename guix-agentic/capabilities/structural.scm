;;; guix-agentic — Layer 1: structural code index (generic, backend-neutral)
;;;
;;; A regenerable, per-repo index of code structure — "where is X defined",
;;; "what references X", "what symbols live here".  This is NOT memory: it is a
;;; derived cache, rebuilt from source, living in the working tree
;;; (.structure/).  Because it lives in cwd — which the agent's sandbox already
;;; maps — Layer 1 needs NO out-of-cwd share, unlike Layers 2/3.
;;;
;;; Mechanism = a small POSIX-sh CLI (`structure`) over universal-ctags +
;;; ripgrep — Guix-native, light, no heavy closure.  A richer indexer (graphify:
;;; semantic edges, communities, god-nodes) is the documented upgrade and slots
;;; in by swapping the tool; the skills are written tool-first but the contract
;;; is `structure {reindex|def|refs|symbols}`.

(define-module (guix-agentic capabilities structural)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system trivial)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (gnu packages base)               ; coreutils
  #:use-module (gnu packages code)               ; universal-ctags
  #:use-module (gnu packages gawk)               ; gawk
  #:use-module (gnu packages rust-apps)          ; ripgrep
  #:use-module (gnu packages version-control)    ; git
  #:use-module (guix-agentic packages skills)
  #:use-module (guix-agentic agents core)
  #:export (structure-cli
            structural-query-skill
            structural-reindex-skill
            structural-skills
            with-structural))

;;; --- the CLI ---------------------------------------------------------------

(define %structure-script
  (plain-file "structure" "\
#!/bin/sh
# structure — regenerable per-repo structural index (guix-agentic Layer 1).
# Index lives in the working tree at .structure/ (add it to .gitignore).
set -eu

root=\"$(git rev-parse --show-toplevel 2>/dev/null || echo \"$PWD\")\"
idx=\"$root/.structure\"
tags=\"$idx/tags\"

cmd=\"${1:-symbols}\"; [ $# -gt 0 ] && shift

ensure() { [ -f \"$tags\" ] || { echo \"structure: no index; run: structure reindex\" >&2; exit 3; }; }

case \"$cmd\" in
  reindex)
    mkdir -p \"$idx\"
    ctags -R --fields=+n -f \"$tags\" \"$root\" 2>/dev/null || true
    if [ -f \"$tags\" ]; then echo \"indexed $(grep -cv '^!' \"$tags\") symbols -> $tags\"; else echo \"structure: ctags produced no index\" >&2; exit 1; fi
    ;;
  def)
    ensure
    sym=\"${1:?usage: structure def <symbol>}\"
    awk -v s=\"$sym\" '$1==s {print $1\"\\t\"$2}' \"$tags\" | sort -u
    ;;
  refs)
    sym=\"${1:?usage: structure refs <symbol>}\"
    rg -n --no-heading -w \"$sym\" \"$root\" 2>/dev/null | head -100
    ;;
  symbols)
    ensure
    awk '!/^!/ {print $1}' \"$tags\" | sort -u | head -200
    ;;
  path)
    echo \"$idx\"
    ;;
  *)
    echo \"usage: structure {reindex|def <sym>|refs <sym>|symbols|path}\" >&2
    exit 2
    ;;
esac
"))

(define structure-cli
  (package
    (name "structure-cli")
    (version "0")
    (source #f)
    (build-system trivial-build-system)
    (arguments
     (list
      #:builder
      (with-imported-modules '((guix build utils))
        #~(begin
            (use-modules (guix build utils))
            (let* ((bin (string-append #$output "/bin"))
                   (dst (string-append bin "/structure")))
              (mkdir-p bin)
              (copy-file #$%structure-script dst)
              (chmod dst #o755))))))
    (propagated-inputs (list universal-ctags ripgrep gawk coreutils git))
    (synopsis "Regenerable per-repo structural code index for AI agents")
    (description
     "A tiny CLI over universal-ctags and ripgrep that builds a per-repo symbol
index under .structure/ and answers def / refs / symbols queries.  Layer 1 of
the guix-agentic memory model: a derived, regenerable cache, not durable memory.")
    (home-page "https://github.com/OUH-MESHLab/guix-agentic")
    (license license:gpl3+)))

;;; --- skills ----------------------------------------------------------------

(define %query-md
  (plain-file "SKILL.md" "\
---
name: structural-query
description: Query the codebase's structural index instead of grepping blindly.
---

# structural-query

Before reading the whole tree, ask the structural index:

    structure def <symbol>     # where a function/class/type is DEFINED (file + line)
    structure refs <symbol>    # where it is referenced
    structure symbols          # the symbols defined in this repo

The index is a derived cache (`.structure/`).  If a query returns nothing or
looks stale, run `structure reindex` first.  Trust the source over the index
when they disagree.
"))

(define %reindex-md
  (plain-file "SKILL.md" "\
---
name: structural-reindex
description: Rebuild the per-repo structural index from source.
---

# structural-reindex

Build (or refresh) the structural index for the current repo:

    structure reindex

Do this at the start of work in an unfamiliar repo, and after large changes.
The index is regenerable and disposable — it lives in `.structure/` in the
working tree (add it to `.gitignore`); never hand-edit it.
"))

(define structural-query-skill
  (make-pi-skill
   #:name "structural-query"
   #:skill-md %query-md
   #:synopsis "Query the structural code index (def/refs/symbols)"))

(define structural-reindex-skill
  (make-pi-skill
   #:name "structural-reindex"
   #:skill-md %reindex-md
   #:synopsis "Rebuild the per-repo structural index"))

(define structural-skills
  (list structural-query-skill structural-reindex-skill))

;;; --- composition -----------------------------------------------------------

(define* (with-structural a #:key (tool structure-cli))
  "Return agent A with the structural layer composed in: the TOOL on PATH and
the query/reindex skills.  No sandbox share is added — the index lives in cwd,
which the agent's sandbox already maps (the defining property of a derived,
in-tree Layer-1 cache)."
  (agent
   (inherit a)
   (skills (append structural-skills (agent-skills a)))
   (extra-packages (cons tool (agent-extra-packages a)))))
