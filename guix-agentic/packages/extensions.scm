;;; guix-agentic — pi extension factory (ADR-0005)
;;;
;;; `make-pi-extension` builds a trivial package that installs
;;;   share/pi/extensions/<name>/index.ts   (+ optional extra data)
;;; and declares an *accumulating* native-search-path on the framework
;;; variable GUIX_AGENTIC_PI_EXTENSION_PATH (files "share/pi/extensions").
;;;
;;; pi (0.78.1) auto-discovers extensions from $PI_CODING_AGENT_DIR/extensions/
;;; (verified: docs/extensions.md, "Extension Locations").  An extension is a
;;; TypeScript module whose default export receives the ExtensionAPI; imports
;;; like `@earendil-works/pi-coding-agent`, `typebox`, and node built-ins are
;;; provided by pi itself, so a self-contained extension needs NO node_modules
;;; — it packages exactly like a skill.  The launcher (agents/core.scm) reads
;;; the search path and symlinks each extension into the synthesized
;;; $PI_CODING_AGENT_DIR/extensions/, which is the directory pi discovers.
;;;
;;; (For the rare extension with real npm deps, ship a co-located package.json +
;;; vendored node_modules via #:extra-data; pi resolves node_modules upward.)

(define-module (guix-agentic packages extensions)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system trivial)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix search-paths)
  #:export (make-pi-extension
            %pi-extension-search-path-variable))

(define %pi-extension-search-path-variable "GUIX_AGENTIC_PI_EXTENSION_PATH")

(define* (make-pi-extension
          #:key
          name                          ; string, e.g. "safety-gate"
          index-ts                      ; local-file: the extension's index.ts
          (extra-data '())              ; ((dest-name . src) ...) copied into the ext dir
          (version "0")
          (synopsis "pi extension")
          (description "An extension composed into a pi agent via PI_CODING_AGENT_DIR/extensions.")
          (home-page "https://github.com/OUH-MESHLab/guix-agentic")
          (license license:gpl3+))
  "Build a trivial extension package installing share/pi/extensions/NAME/index.ts
(+ EXTRA-DATA), discoverable via the GUIX_AGENTIC_PI_EXTENSION_PATH search path."
  (let ((ext-name name))
    (package
      (name (string-append "pi-extension-" ext-name))
      (version version)
      (source #f)
      (build-system trivial-build-system)
      (arguments
       (list
        #:builder
        (with-imported-modules '((guix build utils))
          #~(begin
              (use-modules (guix build utils))
              (let ((ext-dir (string-append #$output
                                            "/share/pi/extensions/"
                                            #$ext-name)))
                (mkdir-p ext-dir)
                (copy-file #$index-ts (string-append ext-dir "/index.ts"))
                #$@(map (lambda (pair)
                          (let ((dest (car pair)) (src (cdr pair)))
                            #~(let ((dst (string-append #$output
                                                        "/share/pi/extensions/"
                                                        #$ext-name "/" #$dest)))
                                (mkdir-p (dirname dst))
                                (copy-recursively #$src dst))))
                        extra-data))))))
      (native-search-paths
       (list (search-path-specification
              (variable %pi-extension-search-path-variable)
              (files '("share/pi/extensions")))))
      (synopsis synopsis)
      (description description)
      (home-page home-page)
      (license license))))
