;;; guix-agentic — sandboxed smoke agent (L1 confinement self-test)
;;;
;;; Same stub-backend trick as smoke-agent.scm, but with an active <sandbox>
;;; (network 'none, rw share of a single workdir).  Used to prove the launcher
;;; re-execs inside `guix shell -C` and that confinement holds — without pi.
;;;
;;; The rw workdir is baked at build time (mirrors archimedes' design).  Set
;;; SMOKE_WORKDIR to override; defaults to /tmp/agentic-smoke-rw.

(use-modules (guix-agentic agents core)
             (guix-agentic agents backends)
             (guix-agentic guardrails sandbox)
             (guix gexp)
             (guix profiles)
             (gnu packages bash)
             (gnu packages base))

(define workdir (or (getenv "SMOKE_WORKDIR") "/tmp/agentic-smoke-rw"))

(define-public smoke-sandbox
  (agent (name "smoke-sandbox")
         (backend (agent-backend (id 'stub) (command "bash")))
         (extra-packages (list bash coreutils))
         (sandbox (sandbox (network 'none)
                           (no-cwd? #t)
                           (share (list workdir))))))

(packages->manifest (agent->manifest-entries smoke-sandbox))
