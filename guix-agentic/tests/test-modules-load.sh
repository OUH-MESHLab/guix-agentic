#!/bin/sh
# guix-agentic framework self-test: all library modules compile + load, and the
# composition combinators (with-memory / with-episodic / with-structural) behave.
# No external repos, no pi, no API keys.
#
# NOTE: this is a shell script, not a Guile module — it is NOT compiled as part
# of the channel.  Do NOT add non-module `.scm` files under the channel's module
# tree (directory "." in .guix-channel): the channel build compiles every `.scm`
# and a non-module file breaks it ("no code for module ...").
#
#   Run from the repo root:  sh guix-agentic/tests/test-modules-load.sh
set -eu

REPO="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
L="$REPO"
fail() { echo "FAIL: $*" >&2; exit 1; }
ok()   { echo "ok: $*"; }

echo "== module load + composition =="
guix repl -L "$L" <<'EOF' | grep -q 'ALL-MODULES-OK' || fail "module load / composition"
(use-modules (guix packages)
             (guix-agentic guardrails sandbox)
             (guix-agentic packages personas)
             (guix-agentic packages skills)
             (guix-agentic packages extensions)
             (guix-agentic packages pi)
             (guix-agentic agents backends)
             (guix-agentic agents core)
             (guix-agentic capabilities memory backend)
             (guix-agentic capabilities memory markdown)
             (guix-agentic capabilities memory episodic)
             (guix-agentic capabilities structural))
(let* ((mb  (make-markdown-memory-backend #:dir "/tmp/mem-test"))
       (a   (agent (name "t") (sandbox (sandbox (share '("/work"))))))
       (a*  (with-memory a mb))
       (shr (sandbox-share (agent-sandbox a*)))
       (ae  (with-episodic a #:dir "/tmp/ep-test"))
       (esh (sandbox-share (agent-sandbox ae)))
       (as  (with-structural a))
       (ssh (sandbox-share (agent-sandbox as))))
  (when (and (not (member "-N" (sandbox->guix-shell-args (sandbox))))
             (member "-N" (sandbox->guix-shell-args (sandbox (network 'open))))
             (eq? 'none (sandbox-network
                         (sandbox-meet (sandbox (network 'open)) (sandbox))))
             (member "/tmp/mem-test" shr) (member "/work" shr)
             (= 0 (length (agent-skills a)))
             (= 2 (length (agent-skills a*)))
             (member "/tmp/ep-test" esh) (member "/work" esh)
             (= 2 (length (agent-skills ae)))
             (member "agent-memory" (map package-name (agent-extra-packages ae)))
             (= 2 (length (agent-skills as)))
             (member "structure-cli" (map package-name (agent-extra-packages as)))
             (equal? ssh '("/work")))
    (display "ALL-MODULES-OK\n")))
EOF
ok "modules load; with-memory / with-episodic / with-structural compose"
