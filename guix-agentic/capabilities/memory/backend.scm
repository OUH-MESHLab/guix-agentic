;;; guix-agentic — memory backend indirection (ADR-0007)
;;;
;;; A <memory-backend> describes how an <agent> reads and writes its *durable*
;;; memory: the policy fragment that tells the agent how to navigate layers, the
;;; skills/extensions/tools that realise capture & recall, and the filesystem
;;; paths the durable store needs mounted into the L1 sandbox.  It is the
;;; declarative analogue of <agent-backend>: `pi` is the agent CLI; a memory
;;; backend is the durable store + its access discipline.
;;;
;;; Two backends are anticipated: a generic `markdown-memory-backend` (this
;;; channel, no opinions) and a `pks-memory-backend` (the alpha-agent consumer
;;; channel — denotecli/Denote/org, never imported here).  Same interface,
;;; swappable per agent.
;;;
;;; `with-memory` folds a backend into an agent.  Note the deliberate asymmetry
;;; with the rest of composition: a backend's read-write `shares` are unioned
;;; onto the agent's OWN <sandbox>, NOT contributed through `sandbox-meet`.
;;; `sandbox-meet` *intersects* rw shares (ADR-0004) and so can never widen
;;; them; durable memory lives outside the agent's cwd, so its shares must be
;;; added directly.  Enabling memory therefore relaxes L1 confinement — by
;;; design, and visibly, at the call site.

(define-module (guix-agentic capabilities memory backend)
  #:use-module (guix records)
  #:use-module (srfi srfi-1)
  #:use-module (guix-agentic agents core)
  #:use-module (guix-agentic guardrails sandbox)
  #:export (memory-backend
            <memory-backend>
            make-memory-backend
            memory-backend?
            memory-backend-id
            memory-backend-policy
            memory-backend-skills
            memory-backend-extensions
            memory-backend-tools
            memory-backend-shares
            memory-backend-exposes
            with-memory))

(define-record-type* <memory-backend>
  memory-backend make-memory-backend memory-backend?
  ;; symbol, e.g. 'markdown | 'pks
  (id          memory-backend-id)
  ;; append-system fragment package (the navigation / write-gradient policy), or #f
  (policy      memory-backend-policy      (default #f))
  ;; skill packages: capture / recall / structural (GUIX_AGENTIC_PI_SKILL_PATH)
  (skills      memory-backend-skills      (default '()))
  ;; pi extension packages: e.g. an MCP/recall extension (the heavier upgrade path)
  (extensions  memory-backend-extensions  (default '()))
  ;; CLIs the skills invoke at runtime, placed on PATH (e.g. denotecli, graphify)
  (tools       memory-backend-tools       (default '()))
  ;; read-write dirs the durable store needs mounted into the L1 sandbox
  (shares      memory-backend-shares      (default '()))
  ;; read-only paths to --expose into the L1 sandbox
  (exposes     memory-backend-exposes     (default '())))

(define (with-memory a mb)
  "Return a copy of agent A with memory backend MB composed in: MB's policy
prepended to A's append-system fragments; its skills, extensions, and tools
unioned into A; and its read-write `shares` / read-only `exposes` folded onto
A's OWN sandbox.

The sandbox step bypasses `sandbox-meet` deliberately: meet intersects rw shares
(ADR-0004) and cannot widen them, but durable memory lives outside the agent's
cwd and must be reachable.  If A has no sandbox (#f, unconfined) the shares are
irrelevant and the sandbox is left untouched."
  (let* ((sb (agent-sandbox a))
         (sb* (if (sandbox? sb)
                  (sandbox
                   (inherit sb)
                   (share (delete-duplicates
                           (append (memory-backend-shares mb)
                                   (sandbox-share sb))))
                   (expose (delete-duplicates
                            (append (memory-backend-exposes mb)
                                    (sandbox-expose sb)))))
                  sb))
         (policy (memory-backend-policy mb)))
    (agent
     (inherit a)
     (append-system (append (if policy (list policy) '())
                            (agent-append-system a)))
     (skills (append (memory-backend-skills mb) (agent-skills a)))
     (extensions (append (memory-backend-extensions mb) (agent-extensions a)))
     (extra-packages (append (memory-backend-tools mb) (agent-extra-packages a)))
     (sandbox sb*))))
