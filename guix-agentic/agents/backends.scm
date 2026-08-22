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
  #:use-module (guix gexp)                ; plain-file (%pi-frontier-models)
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
            pi-backend
            %pi-frontier-models))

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


;;; ---------------------------------------------------------------------------
;;; Frontier-model catalog extension
;;;
;;; pi bakes its model catalog into the release.  pi 0.78.1 tops out at
;;; claude-opus-4.8 / claude-sonnet-4.6, so a `--model anthropic/claude-sonnet-5'
;;; pattern — or a settings.json `defaultModel' naming it — does NOT error.  pi
;;; prints `Warning: No models match pattern' and then quietly runs whatever
;;; else resolved, so an agent can spend months on a model nobody chose.  That
;;; is what happened to Mr. Banks: configured for sonnet-5, actually answering
;;; on claude-haiku-4.5.
;;;
;;; Rather than chase pi releases (0.84.2 still has no Claude 5), declare the
;;; models ourselves.  pi merges $PI_CODING_AGENT_DIR/models.json into the
;;; built-in providers: models are upserted BY ID and built-ins are kept, so
;;; this adds without displacing anything.
;;;
;;; Attach with the <agent> `models-config' field.  Verify after deploying with
;;;   echo hi | <agent> -p --model anthropic/claude-sonnet-5 --mode json \
;;;     | grep -o '"model":"[^"]*"'
;;; because a silent fallback looks exactly like success.
;;;
;;; contextWindow/maxTokens/cost from OpenRouter's /api/v1/models, 2026-08-22.
;;; NOTE: sonnet-5 input/output ($2/$10 per Mtok) is INTRODUCTORY pricing that
;;; ends 2026-08-31; the standard rate is $3/$15.  `cost' only feeds pi's own
;;; accounting display, so a stale number misreports spend, it does not misbill.
;;; `thinkingLevelMap' is deliberately omitted: these models take adaptive
;;; thinking and pi's provider default is the right mapping.
(define %pi-frontier-models
  (plain-file "models.json" "\
{
  \"providers\": {
    \"openrouter\": {
      \"models\": [
        {
          \"id\": \"anthropic/claude-sonnet-5\",
          \"name\": \"claude-sonnet-5\",
          \"reasoning\": true,
          \"input\": [\"text\", \"image\"],
          \"contextWindow\": 1000000,
          \"maxTokens\": 128000,
          \"cost\": { \"input\": 2, \"output\": 10, \"cacheRead\": 0.2, \"cacheWrite\": 2.5 }
        },
        {
          \"id\": \"anthropic/claude-opus-5\",
          \"name\": \"claude-opus-5\",
          \"reasoning\": true,
          \"input\": [\"text\", \"image\"],
          \"contextWindow\": 1000000,
          \"maxTokens\": 128000,
          \"cost\": { \"input\": 5, \"output\": 25, \"cacheRead\": 0.5, \"cacheWrite\": 6.25 }
        }
      ]
    }
  }
}
"))
