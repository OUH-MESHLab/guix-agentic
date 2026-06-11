;;; guix-agentic — in-repo smoke agent (framework self-validation)
;;;
;;; A trivial agent with one APPEND_SYSTEM fragment and one skill, using a
;;; STUB backend (`bash`) so the framework validates WITHOUT pi or any consumer
;;; repo.  Returns a manifest for `guix shell -m`.  Run e.g.:
;;;
;;;   guix shell -L . -m guix-agentic/tests/smoke-agent.scm -- \
;;;     smoke-agent -c 'cat "$PI_CODING_AGENT_DIR/APPEND_SYSTEM.md"; \
;;;                     ls "$PI_CODING_AGENT_DIR/skills"'
;;;
;;; Expect SMOKE-PERSONA-MARKER and a smoke-skill/ symlink.

(use-modules (guix-agentic agents core)
             (guix-agentic agents backends)
             (guix-agentic packages personas)
             (guix-agentic packages skills)
             (guix-agentic packages extensions)
             (guix-agentic guardrails sandbox)
             (guix gexp)
             (guix profiles)
             (gnu packages bash))

(define smoke-append
  (make-pi-fragment
   #:name "smoke"
   #:kind "append-system"
   #:content (plain-file "smoke-append.md"
                         "SMOKE-PERSONA-MARKER: composed via guix-agentic\n")))

(define smoke-skill
  (make-pi-skill
   #:name "smoke-skill"
   #:skill-md (plain-file "SKILL.md" "# smoke-skill\nSMOKE-SKILL-MARKER\n")))

(define smoke-extension
  (make-pi-extension
   #:name "smoke-extension"
   #:index-ts (plain-file "index.ts"
                          "// SMOKE-EXTENSION-MARKER\nexport default (pi) => {};\n")))

;; Stub backend: exec `bash` instead of pi, so `smoke-agent -c '…'` runs a
;; shell with the synthesized PI_CODING_AGENT_DIR in the environment.
(define stub-backend
  (agent-backend (id 'stub) (command "bash")))

(define-public smoke-agent
  (agent (name "smoke-agent")
         (backend stub-backend)
         (append-system (list smoke-append))
         (skills (list smoke-skill))
         (extensions (list smoke-extension))
         (settings (plain-file "settings.json"
                               "{\"defaultProvider\":\"SMOKE-SETTINGS-MARKER\"}\n"))
         (extra-packages (list bash))
         (sandbox #f)))                 ; no container: test pure composition

(packages->manifest (agent->manifest-entries smoke-agent))
