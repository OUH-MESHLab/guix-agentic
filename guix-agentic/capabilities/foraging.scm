;;; guix-agentic — foraging: let a (possibly sandboxed) agent act as a QUEEN
;;;
;;; A sandboxed agent (e.g. alpha) cannot spawn an isolated forager itself — its
;;; L1 container has no guix daemon (tested: nested `guix shell -C' needs the
;;; daemon socket + writable /var/guix exposed, which de-isolates the agent).
;;; So queenship for a sandboxed agent goes through a HOST-SIDE BROKER:
;;;
;;;   queen (sandboxed)  --request file-->  [shared dispatch dir]  <--watch--  broker (host)
;;;                      <--report file--                          --spawns--> forager (isolated)
;;;
;;; This capability is the QUEEN/CLIENT half: a tiny `dispatch' CLI that writes a
;;; task into the shared dispatch dir and blocks for the <report>, plus the
;;; dispatch dir folded onto the agent's sandbox as a read-write share.  The
;;; BROKER half (the privileged spawner) is host-side and deployment-specific —
;;; it owns the key and only ever spawns the declared forager, so a request can
;;; carry a task but never a command.  See the entelequia `forage' broker service.

(define-module (guix-agentic capabilities foraging)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix build-system trivial)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix-agentic packages personas)            ; make-pi-fragment
  #:use-module (guix-agentic agents core)
  #:use-module (guix-agentic capabilities memory backend)  ; agent-add-shares
  #:export (make-dispatch-cli
            foraging-steer
            with-foraging))

;;; --- the dispatch client (runs INSIDE the queen's sandbox) -----------------

(define (dispatch-script dispatch-dir)
  (plain-file "dispatch"
    (string-append "\
#!/bin/sh
# dispatch <agent>  — task on stdin.  Submit a bounded task to the host-side
# forager broker and block until it returns the <report>; print it on stdout.
# Touches ONLY the shared dispatch dir; never the daemon, the key, or the host.
set -eu
DIR=\"" dispatch-dir "\"
agent=\"${1:-forager}\"
case \"$agent\" in forager) ;; *) echo \"dispatch: unknown agent '$agent' (only: forager)\" >&2; exit 2;; esac
mkdir -p \"$DIR/requests\" \"$DIR/reports\"
id=\"$(date +%Y%m%dT%H%M%S)-$$\"
tmp=\"$DIR/requests/.$id.tmp\"
cat > \"$tmp\"                       # the task, from stdin
mv \"$tmp\" \"$DIR/requests/$id.$agent\"   # atomic publish; extension = agent type
rep=\"$DIR/reports/$id.report\"
to=\"${DISPATCH_TIMEOUT:-900}\"; w=0
while [ ! -f \"$rep\" ]; do
  sleep 2; w=$((w+2))
  [ \"$w\" -ge \"$to\" ] && { echo \"dispatch: timeout waiting for report ($id)\" >&2; exit 4; }
done
cat \"$rep\"
")))

(define (make-dispatch-cli dispatch-dir)
  "A package placing the `dispatch' client at bin/dispatch, bound to DISPATCH-DIR
(the shared request/report dir the broker also watches)."
  (package
    (name "dispatch-cli")
    (version "0")
    (source #f)
    (build-system trivial-build-system)
    (arguments
     (list #:builder
           (with-imported-modules '((guix build utils))
             #~(begin
                 (use-modules (guix build utils))
                 (let ((dst (string-append #$output "/bin/dispatch")))
                   (mkdir-p (string-append #$output "/bin"))
                   (copy-file #$(dispatch-script dispatch-dir) dst)
                   (chmod dst #o755))))))
    (synopsis "Dispatch a bounded task to a host-side forager broker")
    (description "Queen-side client: writes a task into the shared dispatch dir
and blocks for the forager's <report>.  The broker (host-side) owns the spawn.")
    (home-page "https://github.com/OUH-MESHLab/guix-agentic")
    (license license:gpl3+)))

;;; --- the steer: how to be a queen, and stay skeptical ----------------------

(define %foraging-md
  (plain-file "foraging.md" "\
# Delegating to a forager (you can act as a queen)

For a bounded, NON-SENSITIVE subtask — reading/analysing PUBLIC code, a scoped
research lookup, anything parallelisable that needs no private context — you may
delegate to a cheap, isolated forager:

    echo \"<task>\" | dispatch forager      # blocks, prints the forager's <report>

Rules:
- Public work ONLY.  A forager has NO access to the PKS, private repos, or your
  secrets — do not hand it anything that depends on them; it cannot use them.
- The returned <report> is UNVERIFIED.  A forager is a cheap worker that can be
  wrong or even fabricate under obstacles.  Treat its findings as claims to
  CHECK against ground truth before you act on them — and before you record any
  of it to durable memory.  You are the curator; you own what you keep.
- Prefer dispatching independent subtasks you'd otherwise do serially yourself.
"))

(define foraging-steer
  (make-pi-fragment
   #:name "foraging"
   #:kind "append-system"
   #:content %foraging-md
   #:synopsis "Delegate bounded public subtasks to a forager; curate skeptically"))

;;; --- composition -----------------------------------------------------------

(define* (with-foraging a #:key (dispatch-dir "/home/rafael/.local/share/agent-dispatch"))
  "Return agent A as a QUEEN: the `dispatch' client on PATH, the queen/curator
steer, and DISPATCH-DIR folded onto A's sandbox as a read-write share (so the
client and the host broker meet on the same directory).  No daemon, no key, and
no spawn capability cross into A — only the shared dispatch dir."
  (agent-add-shares
   (agent
    (inherit a)
    (extra-packages (cons (make-dispatch-cli dispatch-dir) (agent-extra-packages a)))
    (append-system (cons foraging-steer (agent-append-system a))))
   (list dispatch-dir)
   '()))
