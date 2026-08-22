;;; guix-agentic — agent composition record + builders (ADR-0002)
;;;
;;; An <agent> is declarative data: a backend, persona/context fragments,
;;; skills, extra tools, an L1 <sandbox>, and an optional L2 egress posture.
;;;   agent->package           -> a package emitting bin/<name>, the launcher.
;;;   agent->manifest-entries  -> the package list for packages->manifest.
;;;
;;; The launcher (generated shell) synthesizes a private PI_CODING_AGENT_DIR at
;;; runtime: persona fragments (baked store paths) are copied in; skills found
;;; on GUIX_AGENTIC_PI_SKILL_PATH are symlinked into <cfgdir>/skills/ (the dir
;;; pi discovers).  If a sandbox is set, it re-execs the backend inside
;;; `guix shell -C ...`, exposing the backend + tool store closures so the
;;; confined container can still run them.

(define-module (guix-agentic agents core)
  #:use-module (guix records)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (guix build-system trivial)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (srfi srfi-1)
  #:use-module (ice-9 match)
  #:use-module (gnu packages bash)                ; bash (provides bin/sh)
  #:use-module (guix-agentic agents backends)
  #:use-module (guix-agentic guardrails sandbox)
  #:export (agent
            <agent>
            make-agent
            agent?
            agent-name
            agent-backend
            agent-system
            agent-append-system
            agent-agents-md
            agent-skills
            agent-extensions
            agent-mcp-config
            agent-models-config
            agent-extra-packages
            agent-settings
            agent-sandbox
            agent-forward-ssh-agent?
            agent-egress
            agent->package
            agent->manifest-entries))

(define-record-type* <agent>
  agent make-agent agent?
  (name             agent-name)                                  ; "archimedes" -> bin/archimedes
  (backend          agent-backend          (default pi-backend))
  (system           agent-system           (default #f))         ; SYSTEM.md fragment (singleton)
  (append-system    agent-append-system    (default '()))        ; APPEND_SYSTEM.md fragments
  (agents-md        agent-agents-md        (default '()))        ; AGENTS.md fragments
  (skills           agent-skills           (default '()))        ; skill packages (search-path union)
  (extensions       agent-extensions       (default '()))        ; pi extension packages (search-path union)
  (mcp-config       agent-mcp-config       (default #f))         ; file-like -> $config-dir/mcp.json (pi-mcp-extension servers)
  (models-config    agent-models-config    (default #f))         ; file-like -> $config-dir/models.json (extends pi's BUILT-IN model
                                                                 ; catalog, which is static per pi release and goes stale as new
                                                                 ; models ship; upserted by id, built-ins kept)
  (extra-packages   agent-extra-packages   (default '()))        ; tools on PATH / in container
  (settings         agent-settings         (default #f))         ; file-like -> $config-dir/settings.json (model/provider/etc.)
  (sandbox          agent-sandbox          (default (sandbox)))  ; <sandbox> | #f (#f => no container)
  (forward-ssh-agent? agent-forward-ssh-agent? (default #f))     ; forward $SSH_AUTH_SOCK + known_hosts into the container (runtime)
  (egress           agent-egress           (default #f)))        ; #f | <egress> (L2, follow-up)

;;; --- launcher generation ---------------------------------------------------

(define (agent->package a)
  "Build the launcher package emitting bin/<name>."
  (let* ((name        (agent-name a))
         (backend     (agent-backend a))
         (command     (backend-command backend))
         (launcher    (backend-launcher backend))
         (cfg-env     (backend-config-dir-env backend))
         (skill-env   (backend-skill-path-env backend))
         (ext-env     (backend-extension-path-env backend))
         (system-pkg  (agent-system a))
         (append-pkgs (agent-append-system a))
         (agents-pkgs (agent-agents-md a))
         (extra-pkgs  (agent-extra-packages a))
         (settings    (agent-settings a))
         (mcp-config  (agent-mcp-config a))
         (models-config (agent-models-config a))
         (sb          (agent-sandbox a))
         (ssh?        (agent-forward-ssh-agent? a))
         (sb-args     (if sb (sandbox->guix-shell-args sb) '())))
    (package
      (name name)
      (version "0")
      (source #f)
      (build-system trivial-build-system)
      (arguments
       (list
        #:builder
        (with-imported-modules '((guix build utils))
          #~(begin
              (use-modules (guix build utils) (ice-9 format))

              ;; Build-time shell quoting (store paths have no spaces/quotes,
              ;; but keep it correct anyway).
              (define (sh-squote s)
                (string-append "'" (string-join (string-split s #\') "'\\''") "'"))
              (define (sh-list strs) (string-join (map sh-squote strs) " "))

              (let* ((out    #$output)
                     (bin    (string-append out "/bin"))
                     (script (string-append bin "/" #$name))
                     (system-dir  #$(if system-pkg
                                        (file-append system-pkg "/share/pi/system")
                                        ""))
                     (settings-file #$(if settings settings ""))
                     (mcp-config-file #$(if mcp-config mcp-config ""))
                     (models-config-file #$(if models-config models-config ""))
                     (append-dirs (list #$@(map (lambda (p)
                                                  (file-append p "/share/pi/append-system"))
                                                append-pkgs)))
                     (agents-dirs (list #$@(map (lambda (p)
                                                  (file-append p "/share/pi/agents-md"))
                                                agents-pkgs)))
                     (extra-paths (list #$@(map (lambda (p) (file-append p)) extra-pkgs)))
                     (cmd    #$(if launcher
                                   (file-append launcher "/bin/" command)
                                   command))
                     (cfg-env   #$cfg-env)
                     (skill-env #$skill-env)
                     (ext-env   #$ext-env)
                     (ssh?      #$ssh?)
                     (sb-args (list #$@sb-args)))
                (mkdir-p bin)
                (call-with-output-file script
                  (lambda (port)
                    (format port "#!/bin/sh\n")
                    (format port "set -eu\n")
                    (format port "# guix-agentic launcher for agent: ~a\n" #$name)
                    (format port "CFGDIR=\"$(mktemp -d \"${TMPDIR:-/tmp}/~a.XXXXXX\")\"\n" #$name)
                    (format port "cleanup() { rm -rf \"$CFGDIR\"; }\n")
                    (format port "trap cleanup EXIT INT TERM\n")
                    (format port "mkdir -p \"$CFGDIR/skills\" \"$CFGDIR/extensions\"\n\n")

                    ;; SYSTEM.md (singleton, replaces)
                    (format port "SYSTEM_DIR=~a\n"
                            (if (string=? system-dir "") "''" (sh-squote system-dir)))
                    (format port "if [ -n \"$SYSTEM_DIR\" ]; then\n")
                    (format port "  for f in \"$SYSTEM_DIR\"/*.md; do\n")
                    (format port "    if [ -e \"$f\" ]; then cp \"$f\" \"$CFGDIR/SYSTEM.md\"; fi\n")
                    (format port "  done\nfi\n\n")

                    ;; settings.json (model/provider/thinking/enabledModels)
                    (format port "SETTINGS_FILE=~a\n"
                            (if (string=? settings-file "") "''" (sh-squote settings-file)))
                    (format port "if [ -n \"$SETTINGS_FILE\" ]; then cp \"$SETTINGS_FILE\" \"$CFGDIR/settings.json\"; fi\n\n")

                    ;; APPEND_SYSTEM.md (concatenated)
                    (format port "for d in ~a; do\n" (sh-list append-dirs))
                    (format port "  for f in \"$d\"/*.md; do\n")
                    (format port "    if [ -e \"$f\" ]; then cat \"$f\" >> \"$CFGDIR/APPEND_SYSTEM.md\"; printf '\\n' >> \"$CFGDIR/APPEND_SYSTEM.md\"; fi\n")
                    (format port "  done\ndone\n\n")

                    ;; AGENTS.md (concatenated)
                    (format port "for d in ~a; do\n" (sh-list agents-dirs))
                    (format port "  for f in \"$d\"/*.md; do\n")
                    (format port "    if [ -e \"$f\" ]; then cat \"$f\" >> \"$CFGDIR/AGENTS.md\"; printf '\\n' >> \"$CFGDIR/AGENTS.md\"; fi\n")
                    (format port "  done\ndone\n\n")

                    ;; Skills: symlink each <dir>/*/ from the framework search path.
                    (format port "SKILL_PATH=\"${~a:-}\"\n" skill-env)
                    (format port "OLDIFS=\"$IFS\"; IFS=':'\n")
                    (format port "for d in $SKILL_PATH; do\n")
                    (format port "  IFS=\"$OLDIFS\"\n")
                    (format port "  if [ -d \"$d\" ]; then\n")
                    (format port "    for s in \"$d\"/*/; do\n")
                    (format port "      if [ -d \"$s\" ]; then ln -sfn \"${s%/}\" \"$CFGDIR/skills/$(basename \"$s\")\"; fi\n")
                    (format port "    done\n  fi\n  IFS=':'\ndone\nIFS=\"$OLDIFS\"\n\n")

                    ;; Extensions: symlink each <dir>/*/ from the framework search path.
                    (format port "EXT_PATH=\"${~a:-}\"\n" ext-env)
                    (format port "OLDIFS=\"$IFS\"; IFS=':'\n")
                    (format port "for d in $EXT_PATH; do\n")
                    (format port "  IFS=\"$OLDIFS\"\n")
                    (format port "  if [ -d \"$d\" ]; then\n")
                    (format port "    for e in \"$d\"/*/; do\n")
                    (format port "      if [ -d \"$e\" ]; then ln -sfn \"${e%/}\" \"$CFGDIR/extensions/$(basename \"$e\")\"; fi\n")
                    (format port "    done\n  fi\n  IFS=':'\ndone\nIFS=\"$OLDIFS\"\n\n")

                    ;; mcp.json (pi-mcp-extension reads $PI_CODING_AGENT_DIR/mcp.json
                    ;; via our build-time patch) — declares the MCP servers.
                    (format port "MCP_CONFIG=~a\n"
                            (if (string=? mcp-config-file "") "''" (sh-squote mcp-config-file)))
                    (format port "if [ -n \"$MCP_CONFIG\" ]; then cp \"$MCP_CONFIG\" \"$CFGDIR/mcp.json\"; fi\n\n")

                    ;; models.json — pi's built-in catalog is baked into the
                    ;; release, so a `--model' pattern for anything newer than
                    ;; the pinned pi silently FAILS TO RESOLVE and pi falls back
                    ;; to another entry without erroring.  This file upserts
                    ;; models by id into the built-in providers (built-ins are
                    ;; kept), which is how a pinned agent reaches a model that
                    ;; shipped after its pi did.
                    (format port "MODELS_CONFIG=~a\n"
                            (if (string=? models-config-file "") "''" (sh-squote models-config-file)))
                    (format port "if [ -n \"$MODELS_CONFIG\" ]; then cp \"$MODELS_CONFIG\" \"$CFGDIR/models.json\"; fi\n")

                    (format port "export ~a=\"$CFGDIR\"\n\n" cfg-env)

                    ;; Resolve the backend command.
                    (format port "CMD=~a\n" (sh-squote cmd))
                    (format port "case \"$CMD\" in\n")
                    (format port "  /*) : ;;\n")
                    (format port "  *) CMD=\"$(command -v \"$CMD\" || true)\" ;;\n")
                    (format port "esac\n")
                    (format port "if [ -z \"$CMD\" ]; then echo '~a: backend not found on PATH' >&2; exit 127; fi\n\n" #$name)

                    ;; Launch — sandboxed (guix shell -C) or direct.
                    (if (null? sb-args)
                        (format port "exec \"$CMD\" \"$@\"\n")
                        (begin
                          (format port "# --- sandboxed launch (L1) ---\n")
                          ;; Resolve CMD through the symlink chain; expose its
                          ;; store closure so the container can run it.
                          (format port "REAL_CMD=\"$(readlink -f \"$CMD\")\"\n")
                          (format port "EXPOSES=\"\"\n")
                          (format port "for p in $(guix gc --requisites \"$REAL_CMD\"); do EXPOSES=\"$EXPOSES --expose=$p\"; done\n")
                          ;; Prefer reusing the launcher's own profile inside the
                          ;; container (sets PATH to the agent's tools + skills).
                          ;; GUIX_ENVIRONMENT is set when run under `guix shell`.
                          (format port "PROFILE_ARG=\"\"\n")
                          (format port "if [ -n \"${GUIX_ENVIRONMENT:-}\" ]; then\n")
                          (format port "  PROFILE_ARG=\"-p ${GUIX_ENVIRONMENT}\"\n")
                          (format port "else\n")
                          (format port "  for ep in ~a; do\n" (sh-list extra-paths))
                          (format port "    for p in $(guix gc --requisites \"$ep\"); do EXPOSES=\"$EXPOSES --expose=$p\"; done\n")
                          (format port "  done\n")
                          (format port "  OLDIFS=\"$IFS\"; IFS=':'\n")
                          (format port "  for d in $SKILL_PATH; do IFS=\"$OLDIFS\"; if [ -d \"$d\" ]; then EXPOSES=\"$EXPOSES --expose=$d\"; fi; IFS=':'; done\n")
                          (format port "  for d in $EXT_PATH; do IFS=\"$OLDIFS\"; if [ -d \"$d\" ]; then EXPOSES=\"$EXPOSES --expose=$d\"; fi; IFS=':'; done\n")
                          (format port "  IFS=\"$OLDIFS\"\n")
                          (format port "fi\n")
                          ;; Optional SSH-agent forwarding (git over SSH inside the
                          ;; container).  The $SSH_AUTH_SOCK path is only known at
                          ;; runtime, so resolve and --share it here; expose
                          ;; ~/.ssh/known_hosts read-only so host-key checks pass.
                          (format port "SSH_FWD=\"\"\n")
                          (when ssh?
                            (format port "if [ -n \"${SSH_AUTH_SOCK:-}\" ] && [ -S \"${SSH_AUTH_SOCK}\" ]; then\n")
                            (format port "  SSH_FWD=\"--share=${SSH_AUTH_SOCK} --preserve=^SSH_AUTH_SOCK$\"\n")
                            (format port "  if [ -f \"${HOME}/.ssh/known_hosts\" ]; then SSH_FWD=\"$SSH_FWD --expose=${HOME}/.ssh/known_hosts\"; fi\n")
                            (format port "fi\n"))
                          (format port "exec guix shell ~a $PROFILE_ARG --share=\"$CFGDIR\" --preserve=\"^~a$\" --preserve='^TERM$' --preserve='^SSL_CERT' $SSH_FWD $EXPOSES -- \"$REAL_CMD\" \"$@\"\n"
                                  (sh-list sb-args) cfg-env)))))
                (chmod script #o755))))))
      (synopsis (string-append "Launcher for the " name " agent"))
      (description
       (string-append "Generated launcher that synthesizes a private agent "
                      "config directory (persona + skills) and execs the "
                      "backend, optionally inside an L1 guix-shell container."))
      (home-page "https://github.com/OUH-MESHLab/guix-agentic")
      (license license:gpl3+))))

(define (agent->manifest-entries a)
  "The package list to feed packages->manifest: the launcher, the skills and
extensions (needed in the profile so their search-path vars are set), and extra
tools."
  (cons (agent->package a)
        (append (agent-skills a)
                (agent-extensions a)
                (agent-extra-packages a)
                ;; pi's bash tool spawns `sh`; inside an L1 container there is no
                ;; host /bin/sh, so a shell must live in the agent's OWN profile
                ;; (the launcher runs pi via `guix shell -C -p <this-profile>`).
                ;; Without it every tool call dies with `spawn sh ENOENT`.
                (if (agent-sandbox a) (list bash) '()))))
