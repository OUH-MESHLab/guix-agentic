;;; guix-agentic — the pi coding agent, from its npm bundle (ADR-0010)
;;;
;;; Since 1.x, @earendil-works/pi-coding-agent ships a pre-bundled
;;; dist/bundle/cli.js: every JS dependency is inlined, and the modules
;;; extensions import (`@earendil-works/pi-coding-agent', `typebox',
;;; `@earendil-works/pi-tui', ...) are served from inside the bundle by its
;;; jiti loader (VIRTUAL_MODULES; bundle mode is hard-wired on).  The only
;;; packages it still loads from node_modules are two dependency-free
;;; WebAssembly modules: @silvia-odwyer/photon-node (image resize, loaded
;;; lazily) and quickjs-wasi (code mode).
;;;
;;; So pi needs no node-build-system and no vendored node: three npm tarballs
;;; are copied into place and run on guix's own (substituted) `node', which
;;; also satisfies pi's engines floor (>=22.19.0) -- the node 22.14 that
;;; guix-openclaw built pi with never did.

(define-module (guix-agentic packages pi)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system copy)
  #:use-module (guix download)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (gnu packages bash)
  #:use-module (gnu packages compression)
  #:use-module (gnu packages base)
  #:use-module (gnu packages node)
  #:export (pi-coding-agent))

(define (npm-tarball name version hash)
  "Origin for the npm registry tarball of NAME (scoped or not) at VERSION."
  (origin
    (method url-fetch)
    (uri (string-append "https://registry.npmjs.org/" name "/-/"
                        (basename name) "-" version ".tgz"))
    (sha256 (base32 hash))))

(define pi-photon-node
  (npm-tarball "@silvia-odwyer/photon-node" "0.3.4"
               "02n55fjxr7nj92whzzyja8pvjisjk0lnkn9d94y8xhyj3if028ss"))

(define pi-quickjs-wasi
  (npm-tarball "quickjs-wasi" "3.6.2"
               "10h9faibmpaij1yb3kjfky1vhqkh5vn9pbm07vilkn5236gk9x7i"))

(define pi-coding-agent
  (package
    (name "pi-coding-agent")
    (version "1.10.0")
    (source (npm-tarball "@earendil-works/pi-coding-agent" version
                         "1x57y8cs218h33yaxhml7xw99f3ialdfmyji26h8c3d3bbhg1dm8"))
    (build-system copy-build-system)
    (arguments
     (list
      #:install-plan
      #~'(("." "lib/node_modules/@earendil-works/pi-coding-agent/"))
      #:phases
      #~(modify-phases %standard-phases
          (add-after 'install 'install-wasm-modules
            (lambda* (#:key inputs #:allow-other-keys)
              (let ((modules (string-append
                              #$output "/lib/node_modules/@earendil-works/"
                              "pi-coding-agent/node_modules")))
                (for-each
                 (lambda (tarball dest)
                   (let ((dir (string-append modules "/" dest)))
                     (mkdir-p dir)
                     (invoke "tar" "xzf" tarball "-C" dir
                             "--strip-components=1")))
                 (list #$pi-photon-node #$pi-quickjs-wasi)
                 '("@silvia-odwyer/photon-node" "quickjs-wasi")))))
          (add-after 'install-wasm-modules 'install-launcher
            (lambda* (#:key inputs #:allow-other-keys)
              (let ((pkg (string-append #$output "/lib/node_modules/"
                                        "@earendil-works/pi-coding-agent"))
                    (bin (string-append #$output "/bin/pi")))
                (mkdir-p (dirname bin))
                (call-with-output-file bin
                  (lambda (port)
                    (format port "#!~a
# PI_PACKAGE_DIR: pi's own lookup walks up from the bundle; pin it to the
# store so docs/themes/version resolve.  PI_SKIP_VERSION_CHECK: the store is
# read-only, so pi's \"new version available\" nag is noise -- bump the package.
export PI_PACKAGE_DIR=\"${PI_PACKAGE_DIR:-~a}\"
export PI_SKIP_VERSION_CHECK=\"${PI_SKIP_VERSION_CHECK:-1}\"
exec ~a ~a/dist/bundle/cli.js \"$@\"~%"
                            (search-input-file inputs "bin/bash")
                            pkg
                            (search-input-file inputs "bin/node")
                            pkg)))
                (chmod bin #o555)))))))
    (native-inputs (list tar gzip))
    (inputs (list bash-minimal node))
    (home-page "https://pi.dev")
    (synopsis "Minimal, extensible terminal coding agent")
    (description
     "pi is a terminal coding agent with a small core that is extended with
TypeScript extensions, skills and prompt templates.  This package runs pi's
self-contained npm bundle on Guix's Node.js.")
    (license license:expat)))
