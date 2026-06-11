#!/bin/sh
# guix-agentic framework self-test.  No external repos, no pi, no API keys.
#   1. all modules compile + load
#   2. composition: launcher synthesizes PI_CODING_AGENT_DIR (persona + skills)
#   3. L1 sandbox: guix shell -C confinement holds (rw share in, host out)
#
# Run from the repo root:  sh guix-agentic/tests/test-modules-load.sh
set -eu

REPO="$(CDPATH= cd -- "$(dirname -- "$0")/../.." && pwd)"
L="$REPO"
fail() { echo "FAIL: $*" >&2; exit 1; }
ok()   { echo "ok: $*"; }

echo "== 1. module load =="
guix repl -L "$L" <<'EOF' | grep -q 'ALL-MODULES-OK' || fail "module load"
(use-modules (guix packages)
             (guix-agentic guardrails sandbox)
             (guix-agentic packages personas)
             (guix-agentic packages skills)
             (guix-agentic packages extensions)
             (guix-agentic agents backends)
             (guix-agentic agents core)
             (guix-agentic capabilities memory backend)
             (guix-agentic capabilities memory markdown)
             (guix-agentic capabilities memory episodic)
             (guix-agentic capabilities structural))
;; spot-check the verified sandbox inversion: 'none renders no -N, 'open does;
;; and that with-memory unions the backend's rw share onto the agent's OWN
;; sandbox (the meet-bypass widening, ADR-0007) — meet could never add it.
(let* ((mb  (make-markdown-memory-backend #:dir "/tmp/mem-test"))
       (a   (agent (name "t") (sandbox (sandbox (share '("/work"))))))
       (a*  (with-memory a mb))
       (shr (sandbox-share (agent-sandbox a*)))
       (ae  (with-episodic a #:dir "/tmp/ep-test"))   ; Layer 2
       (esh (sandbox-share (agent-sandbox ae)))
       (as  (with-structural a))                      ; Layer 1 (no share added)
       (ssh (sandbox-share (agent-sandbox as))))
  (when (and (not (member "-N" (sandbox->guix-shell-args (sandbox))))
             (member "-N" (sandbox->guix-shell-args (sandbox (network 'open))))
             (eq? 'none (sandbox-network
                         (sandbox-meet (sandbox (network 'open)) (sandbox))))
             (member "/tmp/mem-test" shr)        ; memory dir folded in
             (member "/work" shr)                ; agent's own share preserved
             (= 0 (length (agent-skills a)))     ; a had none
             (= 2 (length (agent-skills a*)))    ; mb adds recall + capture
             (member "/tmp/ep-test" esh)         ; episodic dir folded in
             (member "/work" esh)                ; agent's own share preserved
             (= 2 (length (agent-skills ae)))    ; episodic adds recall + note
             (member "agent-memory"
                     (map package-name (agent-extra-packages ae)))
             (= 2 (length (agent-skills as)))    ; structural adds query + reindex
             (member "structure-cli"
                     (map package-name (agent-extra-packages as)))
             (equal? ssh '("/work")))            ; L1 adds NO share (index in cwd)
    (display "ALL-MODULES-OK\n")))
EOF
ok "modules load; sandbox inversion + meet correct; with-memory widens share (ADR-0007)"

echo "== 2. composition (no sandbox) =="
OUT="$(guix shell -L "$L" -m "$L/guix-agentic/tests/smoke-agent.scm" -- \
  smoke-agent -c 'cat "$PI_CODING_AGENT_DIR/APPEND_SYSTEM.md"; echo "==="; ls "$PI_CODING_AGENT_DIR/skills"; echo "==="; ls "$PI_CODING_AGENT_DIR/extensions"; cat "$PI_CODING_AGENT_DIR/extensions/smoke-extension/index.ts"; echo "==="; cat "$PI_CODING_AGENT_DIR/settings.json"' \
  2>/dev/null)"
echo "$OUT" | grep -q 'SMOKE-PERSONA-MARKER'   || fail "persona fragment not composed"
echo "$OUT" | grep -q 'smoke-skill'            || fail "skill not symlinked"
echo "$OUT" | grep -q 'smoke-extension'        || fail "extension not symlinked"
echo "$OUT" | grep -q 'SMOKE-EXTENSION-MARKER' || fail "extension index.ts not resolvable"
echo "$OUT" | grep -q 'SMOKE-SETTINGS-MARKER'  || fail "settings.json not composed"
ok "persona + skill + extension + settings composed into config dir"

echo "== 3. L1 sandbox confinement =="
RW=/tmp/agentic-smoke-rw
rm -rf "$RW"; mkdir -p "$RW"
OUT="$(guix shell -L "$L" -m "$L/guix-agentic/tests/smoke-sandbox.scm" -- \
  smoke-sandbox -c '
    if echo hi > '"$RW"'/inside.txt 2>/dev/null; then echo W-IN-ok; else echo W-IN-fail; fi
    if cat '"$REPO"'/PLAN.md >/dev/null 2>&1; then echo HOST-LEAK; else echo HOST-blocked; fi
    if touch /gnu/store/zzz 2>/dev/null; then echo STORE-LEAK; else echo STORE-blocked; fi
  ' 2>/dev/null)"
echo "$OUT" | grep -q 'W-IN-ok'       || fail "cannot write rw share inside container"
echo "$OUT" | grep -q 'HOST-blocked'  || fail "host file readable inside container (confinement breach)"
echo "$OUT" | grep -q 'STORE-blocked' || fail "store writable inside container (confinement breach)"
[ -f "$RW/inside.txt" ]               || fail "rw share did not persist to host"
ok "container confines: rw share in, host fs + store out"

echo
echo "PASS: guix-agentic framework self-test"
