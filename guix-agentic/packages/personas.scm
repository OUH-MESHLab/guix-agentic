;;; guix-agentic — persona / context fragment factory
;;;
;;; `make-pi-fragment` builds a trivial package that installs a single
;;; markdown file under share/pi/<kind>/<name>.md, where <kind> is one of:
;;;   system        -> SYSTEM.md        (REPLACES pi's system prompt; singleton)
;;;   append-system -> APPEND_SYSTEM.md (APPENDS; composable)
;;;   agents-md     -> AGENTS.md        (project context; concatenated)
;;;
;;; The launcher (agents/core.scm) collects these store paths at build time
;;; and assembles them into the synthesized PI_CODING_AGENT_DIR at runtime.

(define-module (guix-agentic packages personas)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system trivial)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:export (make-pi-fragment
            pi-fragment-kind))

(define %fragment-kinds '("system" "append-system" "agents-md"))

(define (pi-fragment-kind pkg)
  "Best-effort accessor: the kind a fragment package was built for, stored in
its properties."
  (assq-ref (package-properties pkg) 'pi-fragment-kind))

(define* (make-pi-fragment
          #:key
          name                          ; string, e.g. "archimedes"
          kind                          ; "system" | "append-system" | "agents-md"
          content                       ; local-file / computed-file: the .md
          (version "0")
          (synopsis "pi persona/context fragment")
          (description "A markdown fragment composed into a pi agent's config.")
          (home-page "https://github.com/OUH-MESHLab/guix-agentic")
          (license license:gpl3+))
  "Build a trivial package installing CONTENT at share/pi/KIND/NAME.md."
  (unless (member kind %fragment-kinds)
    (error "make-pi-fragment: unknown kind" kind %fragment-kinds))
  (let ((frag-name name) (frag-kind kind))
    (package
      (name (string-append "pi-fragment-" frag-kind "-" frag-name))
      (version version)
      (source #f)
      (build-system trivial-build-system)
      (arguments
       (list
        #:builder
        (with-imported-modules '((guix build utils))
          #~(begin
              (use-modules (guix build utils))
              (let ((dir (string-append #$output "/share/pi/" #$frag-kind)))
                (mkdir-p dir)
                (copy-file #$content
                           (string-append dir "/" #$frag-name ".md")))))))
      (properties `((pi-fragment-kind . ,(string->symbol frag-kind))))
      (synopsis synopsis)
      (description description)
      (home-page home-page)
      (license license))))
