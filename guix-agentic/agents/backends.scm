;;; guix-agentic — agent backend indirection (ADR-0003)
;;;
;;; An <agent-backend> names the concrete coding-agent CLI an <agent> drives
;;; and the env-var contract used to inject its config.  `pi` is the only
;;; backend today; the record exists so `hermes`, `openclaw`, `claude-code`
;;; can slot in later without touching the composition layer.
;;;
;;; Verified against pi 0.78.1:
;;;   config-dir-env "PI_CODING_AGENT_DIR" — REAL (config.js getAgentDir)
;;;   skill-path-env "GUIX_AGENTIC_PI_SKILL_PATH" — FRAMEWORK var, NOT pi-native:
;;;     pi has no skill env; skills reach it only via $config-dir/skills/.

(define-module (guix-agentic agents backends)
  #:use-module (guix records)
  #:export (agent-backend
            <agent-backend>
            make-agent-backend
            agent-backend?
            backend-id
            backend-launcher
            backend-command
            backend-config-dir-env
            backend-skill-path-env
            backend-extension-path-env
            pi-backend))

(define-record-type* <agent-backend>
  agent-backend make-agent-backend agent-backend?
  (id              backend-id)
  ;; #f => exec COMMAND from PATH (day-one: the guix-home pi).  A package or
  ;; file-like swaps in the from-source binary (follow-up #1) with one edit.
  (launcher        backend-launcher        (default #f))
  (command         backend-command         (default "pi"))
  (config-dir-env  backend-config-dir-env  (default "PI_CODING_AGENT_DIR"))
  (skill-path-env  backend-skill-path-env  (default "GUIX_AGENTIC_PI_SKILL_PATH"))
  ;; framework-owned accumulating search path for pi extensions; the launcher
  ;; symlinks each into $config-dir/extensions/ (the dir pi discovers).
  (extension-path-env backend-extension-path-env
                      (default "GUIX_AGENTIC_PI_EXTENSION_PATH")))

(define pi-backend
  (agent-backend
   (id 'pi)
   (launcher #f)                        ; exec pi from PATH (guix-home) today
   (command "pi")
   (config-dir-env "PI_CODING_AGENT_DIR")
   (skill-path-env "GUIX_AGENTIC_PI_SKILL_PATH")
   (extension-path-env "GUIX_AGENTIC_PI_EXTENSION_PATH")))
