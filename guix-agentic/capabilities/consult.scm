;;; guix-agentic — consult: let a QUEEN consult a TRUSTED SPECIALIST
;;;
;;; Sibling of `foraging' (queen -> cheap isolated forager).  Where a forager is
;;; a cheap public worker whose <report> must be treated skeptically, a SPECIALIST
;;; is a trusted domain agent that owns data the queen deliberately cannot see —
;;; e.g. Poppins (household queen) consulting the children's tutor about their
;;; learning, without Poppins ever reading the kids' journals.  Same membrane as
;;; foraging, opposite trust posture:
;;;
;;;   queen (sandboxed)  --request file-->  [shared dispatch dir]  <--watch--  broker (host)
;;;                      <--report file--                          --spawns--> specialist (own sandbox, own data)
;;;
;;; This is the QUEEN/CLIENT half: a `consult' CLI restricted to a CLOSED LITERAL
;;; allow-list of specialists, plus the dispatch dir folded onto the queen's
;;; sandbox rw.  Giving the client ONLY to the queen — and NOT to the specialists —
;;; is what enforces the star topology (specialists cannot consult each other or
;;; the queen).  The BROKER half (privileged spawner, one wrapper per specialist)
;;; is host-side and deployment-specific; see the entelequia `consult' broker.

(define-module (guix-agentic capabilities consult)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix build-system trivial)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (srfi srfi-13)                              ; string-join
  #:use-module (guix-agentic packages personas)            ; make-pi-fragment
  #:use-module (guix-agentic agents core)
  #:use-module (guix-agentic capabilities memory backend)  ; agent-add-shares
  #:export (make-consult-cli
            make-consult-steer
            with-consult))

;;; --- the consult client (runs INSIDE the queen's sandbox) ------------------

(define (consult-script dispatch-dir agents)
  "A `consult' client bound to DISPATCH-DIR, reaching ONLY the specialists named
in AGENTS (a list of literal strings).  The allow-list is emitted as a shell
`case' of exact literals, so an unknown or crafted specialist name is refused
BEFORE it can become a request filename — a request carries a task, never a
command, and the topology cannot be widened by input (blocker B3)."
  (let ((allow (string-join agents "|")))
    (plain-file "consult"
      (string-append "\
#!/bin/sh
# consult <specialist>  — question on stdin.  Ask a trusted specialist (run by a
# host-side broker in its OWN sandbox, over its OWN data) and block for the reply.
# Touches ONLY the shared dispatch dir; never a daemon, a key, or the host.
set -eu
DIR=\"" dispatch-dir "\"
agent=\"${1:-}\"
# Closed literal allow-list — the ONLY specialists this queen may reach.  An
# unknown/crafted name is refused here, before it is ever interpolated into a
# filename (path/glob-injection safe).
case \"$agent\" in
  " allow ") ;;
  *) echo \"consult: unknown specialist '$agent' (allowed: " allow ")\" >&2; exit 2;;
esac
mkdir -p \"$DIR/requests\" \"$DIR/reports\"
id=\"$(date +%Y%m%dT%H%M%S)-$$\"
tmp=\"$DIR/requests/.$id.tmp\"
cat > \"$tmp\"                              # the question, from stdin
mv \"$tmp\" \"$DIR/requests/$id.$agent\"        # atomic publish; extension = specialist
rep=\"$DIR/reports/$id.report\"
to=\"${CONSULT_TIMEOUT:-120}\"; w=0            # chat-turn scale, NOT the 900s forage default
while [ ! -f \"$rep\" ]; do
  sleep 2; w=$((w+2))
  [ \"$w\" -ge \"$to\" ] && { echo \"consult: the specialist didn't answer in time ($id)\" >&2; exit 4; }
done
cat \"$rep\"
"))))

(define (make-consult-cli dispatch-dir agents)
  "A package placing the `consult' client at bin/consult, bound to DISPATCH-DIR
and restricted to the literal specialist names in AGENTS."
  (package
    (name "consult-cli")
    (version "0")
    (source #f)
    (build-system trivial-build-system)
    (arguments
     (list #:builder
           (with-imported-modules '((guix build utils))
             #~(begin
                 (use-modules (guix build utils))
                 (let ((dst (string-append #$output "/bin/consult")))
                   (mkdir-p (string-append #$output "/bin"))
                   (copy-file #$(consult-script dispatch-dir agents) dst)
                   (chmod dst #o755))))))
    (synopsis "Consult a trusted specialist via a host-side broker")
    (description "Queen-side client: writes a question into the shared dispatch
dir for one of a closed set of trusted specialists and blocks for the reply.  The
broker (host-side) owns the spawn and runs the specialist in its own sandbox.")
    (home-page "https://github.com/OUH-MESHLab/guix-agentic")
    (license license:gpl3+)))

;;; --- the steer -------------------------------------------------------------

(define (make-consult-steer content)
  "Wrap CONTENT (a persona-specific description of who the queen may consult and
when) as an append-system fragment."
  (make-pi-fragment
   #:name "consult"
   #:kind "append-system"
   #:content (plain-file "consult.md" content)
   #:synopsis "Consult trusted specialists that own data the queen cannot see"))

;;; --- composition -----------------------------------------------------------

(define* (with-consult a agents steer-content
                       #:key (dispatch-dir "/home/rafael/.local/share/consult-dispatch"))
  "Return agent A able to CONSULT the specialists in AGENTS: the `consult' client
(restricted to AGENTS) on PATH, the STEER-CONTENT fragment, and DISPATCH-DIR
folded onto A's sandbox rw (so the client and the host broker meet on one dir).
No daemon, no key, no spawn capability, and NO specialist data cross into A —
only the shared dispatch dir.  Give this to the QUEEN only; withholding it from
the specialists is what keeps them mutually blind."
  (agent-add-shares
   (agent
    (inherit a)
    (extra-packages (cons (make-consult-cli dispatch-dir agents) (agent-extra-packages a)))
    (append-system (cons (make-consult-steer steer-content) (agent-append-system a))))
   (list dispatch-dir)
   '()))
