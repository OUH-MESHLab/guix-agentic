;;; guix-agentic — Layer 2: episodic working memory (generic, backend-neutral)
;;;
;;; Per-project, ephemeral "what happened / what was decided / where we left
;;; off" notes — the layer pi (and Claude Code) otherwise lack entirely.  It is
;;; deliberately NOT the durable store: high-volume session chatter must not
;;; flood a curated Zettelkasten.
;;;
;;; Mechanism = a small POSIX-sh CLI (`agent-memory`) + two skills, packaged via
;;; the existing factories — pi's "CLI + README skill" surface, no MCP server,
;;; no heavy closure.  Store keyed by the working directory's name under
;;; $AGENT_EPISODIC_DIR (default ~/.local/share/agent-memory/episodic), so any
;;; agent run in the same project shares the same journal.
;;;
;;; `with-episodic` adds the tool + skills and folds the store's rw share onto
;;; the agent's own sandbox (reusing `agent-add-shares`; meet cannot widen it).

(define-module (guix-agentic capabilities memory episodic)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system trivial)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (gnu packages base)               ; coreutils
  #:use-module (guix-agentic packages skills)
  #:use-module (guix-agentic agents core)
  #:use-module (guix-agentic capabilities memory backend)
  #:export (agent-memory
            episodic-recall-skill
            episodic-note-skill
            episodic-skills
            %default-episodic-dir
            with-episodic))

;;; --- the CLI ---------------------------------------------------------------

(define %agent-memory-script
  (plain-file "agent-memory" "\
#!/bin/sh
# agent-memory — per-project episodic working memory (guix-agentic Layer 2).
set -eu

ROOT=\"${AGENT_EPISODIC_DIR:-$HOME/.local/share/agent-memory/episodic}\"

project=\"\"; max=25; tag=\"\"
cmd=\"${1:-recall}\"
[ $# -gt 0 ] && shift
while [ $# -gt 0 ]; do
  case \"$1\" in
    --project) project=\"$2\"; shift 2 ;;
    --max) max=\"$2\"; shift 2 ;;
    --tag) tag=\"$2\"; shift 2 ;;
    --) shift; break ;;
    --*) echo \"agent-memory: unknown flag $1\" >&2; exit 2 ;;
    *) break ;;
  esac
done
[ -n \"$project\" ] || project=\"$(basename \"$PWD\")\"
dir=\"$ROOT/$project\"

case \"$cmd\" in
  recall)
    if [ ! -d \"$dir\" ]; then echo \"(no episodic memory for project: $project)\"; exit 0; fi
    files=\"$(ls -1 \"$dir\"/*.md 2>/dev/null | sort | tail -n \"$max\")\"
    if [ -z \"$files\" ]; then echo \"(no episodic memory for project: $project)\"; exit 0; fi
    echo \"# Episodic memory — $project (most recent, oldest first)\"
    for f in $files; do echo; cat \"$f\"; done
    ;;
  note)
    text=\"$*\"
    if [ -z \"$text\" ]; then echo \"usage: agent-memory note [--tag T] <text>\" >&2; exit 2; fi
    mkdir -p \"$dir\"
    stamp=\"$(date -u +%Y%m%dT%H%M%SZ)\"
    human=\"$(date -u +%Y-%m-%dT%H:%M:%SZ)\"
    slug=\"$(printf '%s' \"${tag:-note}\" | tr '[:upper:] ' '[:lower:]-' | tr -cd 'a-z0-9-')\"
    file=\"$dir/$stamp-$$--$slug.md\"
    if [ -n \"$tag\" ]; then header=\"## $human [$tag]\"; else header=\"## $human\"; fi
    { echo \"$header\"; echo \"$text\"; } > \"$file\"
    echo \"noted: $file\"
    ;;
  list)
    if [ -d \"$dir\" ]; then ls -1 \"$dir\"; else echo \"(none)\"; fi
    ;;
  path)
    echo \"$dir\"
    ;;
  prune)
    if [ -d \"$dir\" ]; then
      ls -1 \"$dir\"/*.md 2>/dev/null | sort | head -n \"-$max\" | while IFS= read -r f; do rm -f \"$f\"; done
      echo \"pruned $project to newest $max\"
    fi
    ;;
  *)
    echo \"usage: agent-memory {recall|note|list|path|prune} [--project P] [--max N] [--tag T] [text]\" >&2
    exit 2
    ;;
esac
"))

(define agent-memory
  (package
    (name "agent-memory")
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
                   (dst (string-append bin "/agent-memory")))
              (mkdir-p bin)
              (copy-file #$%agent-memory-script dst)
              (chmod dst #o755))))))
    (propagated-inputs (list coreutils))
    (synopsis "Per-project episodic working memory for AI agents")
    (description
     "A tiny CLI that records and recalls short, per-project session notes
(what was decided, what was tried, where work was left off) under
$AGENT_EPISODIC_DIR, keyed by the working directory name.  Layer 2 of the
guix-agentic memory model; deliberately separate from any durable store.")
    (home-page "https://github.com/OUH-MESHLab/guix-agentic")
    (license license:gpl3+)))

;;; --- skills ----------------------------------------------------------------

(define %recall-md
  (plain-file "SKILL.md" "\
---
name: episodic-recall
description: Recall what happened in recent sessions on this project before starting work.
---

# episodic-recall

At the START of a session, run:

    agent-memory recall

It prints recent session notes for the current project (keyed by the working
directory's name): what was decided, what was tried, current blockers, where you
left off.  Read them before planning, and prefer recalled context over
re-deriving it.  This is working memory — if it contradicts the code, trust the
code.
"))

(define %note-md
  (plain-file "SKILL.md" "\
---
name: episodic-note
description: Append a short note to this project's episodic session memory.
---

# episodic-note

When something happens worth remembering NEXT session — a decision, a blocker, a
dead end, or simply where you stopped — append a one-liner:

    agent-memory note \"left off mid-refactor of foo.scm; tests green except bar\"
    agent-memory note --tag blocker \"denotecli create rejects an empty --tags\"

Low-ceremony working memory: capture liberally; it is pruned, not curated.  Do
NOT put durable decisions or knowledge here — those belong in the durable memory
(see the memory policy), which is reviewed and kept.
"))

(define episodic-recall-skill
  (make-pi-skill
   #:name "episodic-recall"
   #:skill-md %recall-md
   #:synopsis "Recall recent per-project session memory"))

(define episodic-note-skill
  (make-pi-skill
   #:name "episodic-note"
   #:skill-md %note-md
   #:synopsis "Append a note to per-project session memory"))

(define episodic-skills (list episodic-recall-skill episodic-note-skill))

;;; --- composition -----------------------------------------------------------

(define %default-episodic-dir
  ;; Resolved on the host when the agent is evaluated; the CLI computes the same
  ;; $HOME-relative path at runtime (HOME is /home/<user> inside `guix shell -C`).
  (string-append (or (getenv "HOME") "/root")
                 "/.local/share/agent-memory/episodic"))

(define* (with-episodic a #:key (dir %default-episodic-dir))
  "Return agent A with the episodic layer composed in: the `agent-memory` CLI on
PATH, the recall/note skills, and DIR folded read-write onto A's own sandbox."
  (agent-add-shares
   (agent
    (inherit a)
    (skills (append episodic-skills (agent-skills a)))
    (extra-packages (cons agent-memory (agent-extra-packages a))))
   (list dir)
   '()))
