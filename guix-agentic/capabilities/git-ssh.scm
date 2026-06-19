;;; guix-agentic — git over SSH inside the L1 sandbox
;;;
;;; By default a sandboxed agent has no git credentials: `guix shell -C` carries
;;; in neither $SSH_AUTH_SOCK nor an `ssh` client, so cloning/pushing PRIVATE
;;; repos fails.  `with-git-ssh` turns that on for a TRUSTED agent: it puts an
;;; `ssh` client (openssh) in the agent's profile and sets `forward-ssh-agent?`,
;;; which makes the launcher --share the host's $SSH_AUTH_SOCK (resolved at
;;; runtime — the gpg-/ssh-agent socket path is only known then) and expose
;;; ~/.ssh/known_hosts read-only so host-key verification passes.
;;;
;;; This is a deliberate confinement relaxation: the agent can now act as the
;;; user against any host the forwarded agent's keys reach.  Use it only for
;;; trusted personal agents whose job is working on the user's own repos.

(define-module (guix-agentic capabilities git-ssh)
  #:use-module (gnu packages ssh)                ; openssh (the `ssh` client)
  #:use-module (guix-agentic agents core)
  #:export (with-git-ssh))

(define* (with-git-ssh a #:key (ssh openssh))
  "Return agent A able to use git over SSH inside its sandbox: SSH on PATH and
`forward-ssh-agent?' set so the launcher forwards $SSH_AUTH_SOCK + known_hosts
into the container at runtime.  A deliberate relaxation — trusted agents only."
  (agent
   (inherit a)
   (forward-ssh-agent? #t)
   (extra-packages (cons ssh (agent-extra-packages a)))))
