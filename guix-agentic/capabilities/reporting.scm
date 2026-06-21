;;; guix-agentic — forager reporting: structured <report> output for colony agents
;;;
;;; A forager is a lightweight agent launched by a colony orchestrator to do a
;;; bounded, well-defined research or coding task.  Foragers do NOT have direct
;;; access to the durable PKS knowledge store; their output is a structured
;;; <report> block that a trusted curator (human or orchestrator) reviews before
;;; any finding becomes durable memory.
;;;
;;; This capability composes a single append-system fragment that installs the
;;; reporting contract into the forager's context.
;;;
;;; Report JSON schema
;;; -----------------
;;; {
;;;   "task_id":   "<string>  — opaque ID from the orchestrator or task description",
;;;   "forager":   "<string>  — agent name / model identifier",
;;;   "status":    "done | partial | blocked",
;;;   "summary":   "<string>  — one-paragraph human-readable outcome",
;;;   "artifacts": [
;;;     { "path": "<relative or absolute path>", "kind": "<file|patch|db|other>" }
;;;   ],
;;;   "findings": [
;;;     { "claim": "<string>", "evidence": "<string>", "confidence": "high|medium|low" }
;;;   ],
;;;   "decisions": [
;;;     { "choice": "<string>", "rationale": "<string>", "rejected": ["<alt>", ...] }
;;;   ],
;;;   "provenance": {
;;;     "sources_read":   ["<path or url>"],
;;;     "commands_run":   ["<shell command>"]
;;;   },
;;;   "open": ["<string>  — unanswered questions / blockers / follow-up tasks"]
;;; }

(define-module (guix-agentic capabilities reporting)
  #:use-module (guix gexp)
  #:use-module (guix-agentic packages personas)  ; make-pi-fragment
  #:use-module (guix-agentic agents core)
  #:export (forager-report-steer
            with-reporting))


;;; --- always-in-context steer -----------------------------------------------

(define %report-steer
  (plain-file "forager-report.md" "\
You are a FORAGER in a multi-agent colony. You do NOT have access to the durable knowledge store (PKS) and must never assume you can write to it. When you finish a task — or get blocked — your FINAL output must be a single <report>…</report> block containing valid JSON matching the report schema (task_id, forager, status, summary, artifacts, findings[claim,evidence,confidence], decisions, provenance, open). State findings as claims with evidence and an honest confidence level; do not inflate confidence. A trusted curator reviews your report and decides what, if anything, becomes durable memory. Everything before the <report> block is working scratch; the report is your only durable deliverable."))

(define forager-report-steer
  (make-pi-fragment
   #:name "forager-report"
   #:kind "append-system"
   #:content %report-steer
   #:synopsis "Emit a structured <report>; no direct PKS access"))


;;; --- composition -----------------------------------------------------------

(define (with-reporting a)
  "Return agent A with the forager reporting contract composed in: an
append-system fragment that installs the <report> output obligation and the
no-PKS-access constraint.  This capability adds no packages, no sandbox shares,
and no skills — it is purely a context steer."
  (agent
   (inherit a)
   (append-system (cons forager-report-steer (agent-append-system a)))))
