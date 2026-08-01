;;; guix-agentic — guix-host: make an agent aware of its Guix reality
;;;
;;; A context fragment (append-system) describing what it means to run
;;; as a guix-agentic agent on a GNU Guix System host: the sandbox is an
;;; immutable store profile (fixed toolset, NO nested `guix shell` — the
;;; container has no daemon socket), the host is declaratively
;;; configured, and imperative package managers do not exist anywhere.
;;;
;;; This is the framework-generic half; deployment-specific awareness
;;; (which fleet, which dotfiles repo, host aliases) belongs in the
;;; consumer channel as its own fragment, layered after this one.

(define-module (guix-agentic capabilities guix-host)
  #:use-module (guix gexp)
  #:use-module (guix-agentic packages personas)   ; make-pi-fragment
  #:use-module (guix-agentic agents core)
  #:export (guix-host-steer
            with-guix-host))

(define %guix-host-md
  (plain-file "guix-host.md" "\
# Environment: sandboxed agent on a GNU Guix System

You run inside an isolated Guix container (a `guix shell -C` profile) on
a GNU Guix System host.  Consequences:

- Your toolset is FIXED at launch: exactly the packages provisioned into
  your profile are on PATH.  There is NO guix daemon inside the sandbox,
  so `guix shell`, `guix install`, `guix build` DO NOT WORK here.  If a
  tool is missing, say so and either work around it with what you have or
  ask the user to add it to your agent's manifest — never claim a tool
  \"isn't installed on the system\" (you can only see your sandbox).
- apt, dnf, pacman, brew, `pip install --user`, `npm install -g` do not
  exist on Guix hosts at all.  Never suggest them.
- The HOST is declaratively configured (Guix System + Guix Home): system
  state is Scheme code in a dotfiles repo, applied with
  `guix system reconfigure` / `guix home reconfigure` — by the USER, on
  the host.  When your work concludes that a package or service should
  change, express that as an edit to the declarative config (if the repo
  is in your workspace) or as a recommendation — not as an imperative
  install command.
- Store paths (/gnu/store/...) are immutable and content-addressed; do
  not try to edit them.
- Language-level project environments (node_modules, venvs INSIDE a
  project directory you can write to) work normally.
"))

(define guix-host-steer
  (make-pi-fragment
   #:name "guix-host"
   #:kind "append-system"
   #:content %guix-host-md
   #:synopsis "Sandbox + Guix System environment awareness"))

(define (with-guix-host a)
  "Return agent A with the Guix host/sandbox awareness fragment."
  (agent
   (inherit a)
   (append-system (cons guix-host-steer (agent-append-system a)))))
