;;; guix-agentic — skill factory
;;;
;;; `make-pi-skill` builds a trivial package that installs
;;;   share/pi/skills/<name>/SKILL.md          (+ optional extra data dirs)
;;; and declares an *accumulating* native-search-path on the framework
;;; variable GUIX_AGENTIC_PI_SKILL_PATH (files "share/pi/skills").
;;;
;;; IMPORTANT: pi (0.78.1) has NO skill env var.  GUIX_AGENTIC_PI_SKILL_PATH is
;;; the FRAMEWORK's own accumulator: when skill packages are in the profile,
;;; their share/pi/skills dirs accumulate into it; the agent launcher reads it
;;; and symlinks each skill into the synthesized $PI_CODING_AGENT_DIR/skills/,
;;; which is the directory pi actually discovers (ADR-0003, PLAN §verified).

(define-module (guix-agentic packages skills)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system trivial)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix search-paths)
  #:export (make-pi-skill
            %pi-skill-search-path-variable))

(define %pi-skill-search-path-variable "GUIX_AGENTIC_PI_SKILL_PATH")

(define* (make-pi-skill
          #:key
          name                          ; string, e.g. "socratic-method"
          skill-md                      ; local-file: the SKILL.md
          (extra-data '())              ; ((dest-name . src) ...) copied into the skill dir
          (version "0")
          (synopsis "pi skill")
          (description "A skill composed into a pi agent via PI_CODING_AGENT_DIR/skills.")
          (home-page "https://github.com/OUH-MESHLab/guix-agentic")
          (license license:gpl3+))
  "Build a trivial skill package installing share/pi/skills/NAME/SKILL.md
(+ EXTRA-DATA), discoverable via the GUIX_AGENTIC_PI_SKILL_PATH search path."
  (let ((skill-name name))
    (package
      (name (string-append "pi-skill-" skill-name))
      (version version)
      (source #f)
      (build-system trivial-build-system)
      (arguments
       (list
        #:builder
        (with-imported-modules '((guix build utils))
          #~(begin
              (use-modules (guix build utils))
              (let ((skill-dir (string-append #$output
                                              "/share/pi/skills/"
                                              #$skill-name)))
                (mkdir-p skill-dir)
                (copy-file #$skill-md (string-append skill-dir "/SKILL.md"))
                #$@(map (lambda (pair)
                          (let ((dest (car pair)) (src (cdr pair)))
                            #~(let ((dst (string-append #$output
                                                        "/share/pi/skills/"
                                                        #$skill-name "/" #$dest)))
                                (mkdir-p (dirname dst))
                                (copy-recursively #$src dst))))
                        extra-data))))))
      (native-search-paths
       (list (search-path-specification
              (variable %pi-skill-search-path-variable)
              (files '("share/pi/skills")))))
      (synopsis synopsis)
      (description description)
      (home-page home-page)
      (license license))))
