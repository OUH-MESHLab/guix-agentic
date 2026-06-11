;;; guix-agentic — L1 sandbox (guix shell -C invocation, not a package)
;;;
;;; A <sandbox> is plain data describing OS-level confinement for an agent.
;;; It renders to `guix shell -C ...` flags (sandbox->guix-shell-args) and
;;; composes by *meet* — most-restrictive-wins (sandbox-meet).  The sandbox
;;; lives on the invocation/profile, never as an additive package (ADR-0004).
;;;
;;; Verified inversion (guix 0.x): `guix shell -C` has NO network by default;
;;; `-N` *enables* it.  So 'none renders nothing and 'open/'allowlist render -N.

(define-module (guix-agentic guardrails sandbox)
  #:use-module (guix records)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:export (sandbox
            <sandbox>
            make-sandbox
            sandbox?
            sandbox-network
            sandbox-expose
            sandbox-share
            sandbox-no-cwd?
            sandbox-cwd
            sandbox-user
            sandbox-preserve
            sandbox-extra-flags
            sandbox->guix-shell-args
            sandbox-meet))

(define-record-type* <sandbox>
  sandbox make-sandbox sandbox?
  ;; 'none | 'open | (allowlist HOST ...)
  (network      sandbox-network      (default 'none))
  ;; read-only bind mounts: list of path strings (or "SRC=DEST")
  (expose       sandbox-expose       (default '()))
  ;; read-write bind mounts: list of path strings (or "SRC=DEST")
  (share        sandbox-share        (default '()))
  ;; --no-cwd: do not map the caller's working directory into the container
  (no-cwd?      sandbox-no-cwd?       (default #t))
  ;; optional working directory inside the container (mapped via --share)
  (cwd          sandbox-cwd          (default #f))
  ;; --user=NAME inside the container
  (user         sandbox-user         (default #f))
  ;; environment variables to carry in: list of regex strings for --preserve
  (preserve     sandbox-preserve     (default '()))
  ;; escape hatch: extra raw guix-shell flags
  (extra-flags  sandbox-extra-flags  (default '())))

;;; --- rendering -------------------------------------------------------------

(define (network-flags net)
  "Render the network posture to guix-shell flags.  'none => no flag (the
container is network-isolated by default); anything else => -N (share host net)."
  (match net
    ('none '())
    ('open (list "-N"))
    (('allowlist . _) (list "-N"))     ; allowlist not enforced at L1 (see L2)
    (_ '())))

(define (sandbox->guix-shell-args s)
  "Render SANDBOX to the list of `guix shell` argument strings (without the
trailing `--` or command).  Always container (-C)."
  (append
   (list "-C")
   (network-flags (sandbox-network s))
   (if (sandbox-no-cwd? s) (list "--no-cwd") '())
   (map (lambda (p) (string-append "--expose=" p)) (sandbox-expose s))
   (map (lambda (p) (string-append "--share=" p)) (sandbox-share s))
   (if (sandbox-cwd s) (list (string-append "--share=" (sandbox-cwd s))) '())
   (if (sandbox-user s) (list (string-append "--user=" (sandbox-user s))) '())
   (map (lambda (r) (string-append "--preserve=" r)) (sandbox-preserve s))
   (sandbox-extra-flags s)))

;;; --- composition: meet (most-restrictive-wins) -----------------------------

(define (network-rank net)
  (match net ('none 0) (('allowlist . _) 1) ('open 2) (_ 0)))

(define (network-meet a b)
  "Most-restrictive network of A and B.  none < allowlist < open.  Two
allowlists intersect their host sets."
  (cond
   ((and (pair? a) (eq? (car a) 'allowlist)
         (pair? b) (eq? (car b) 'allowlist))
    (cons 'allowlist (lset-intersection equal? (cdr a) (cdr b))))
   ((<= (network-rank a) (network-rank b)) a)
   (else b)))

(define (sandbox-meet a b)
  "Compose two sandboxes, taking the most restrictive of each dimension:
network = lattice meet; expose (RO) = union; share (RW) = intersection;
no-cwd? = OR (either forbids => forbidden); preserve = intersection;
extra-flags = union."
  (sandbox
   (network (network-meet (sandbox-network a) (sandbox-network b)))
   (expose (delete-duplicates (append (sandbox-expose a) (sandbox-expose b))))
   (share (lset-intersection equal? (sandbox-share a) (sandbox-share b)))
   (no-cwd? (or (sandbox-no-cwd? a) (sandbox-no-cwd? b)))
   (cwd (or (sandbox-cwd a) (sandbox-cwd b)))
   (user (or (sandbox-user a) (sandbox-user b)))
   (preserve (lset-intersection equal? (sandbox-preserve a) (sandbox-preserve b)))
   (extra-flags (delete-duplicates
                 (append (sandbox-extra-flags a) (sandbox-extra-flags b))))))
