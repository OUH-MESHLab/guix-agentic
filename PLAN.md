# Plan: `guix-agentic` framework channel + `archimedes` consumer repo

## Context

The user wants AI coding agents to be **declaratively composable** Guix artifacts: an agent's
configuration (persona, project context, skills) and its safety posture (sandbox, secret redaction)
become Scheme data composed through `guix shell`, instead of ad-hoc dotfiles. The work splits into
**two repositories**:

- **`guix-agentic`** — the *framework/library* channel (GitHub org **OUH-MESHLab**). It exports the
  composition primitives, the first-class `pi` package, the L1/L2 guardrail layers, and the
  `pi-backend`. It contains **no** agent-specific content.
- **`archimedes`** — a *separate consumer channel* at `~/src/archimedes` (local-only for now, no
  remote). It declares `guix-agentic` as a channel dependency and defines the concrete agent for the
  user's 10-year-old son: a Socratic programming tutor styled after the owl Archimedes from Disney's
  *The Sword in the Stone* — never gives the answer directly, draws it out, collaborates inside the
  son's git repos. The `guix shell` validation command lives here.

Why now: the user already packages `pi` in `~/src/guix-openclaw`, but only as a transitive,
ugly-named dep (`node-earendil-works-pi-coding-agent-0.78.1`). They want `pi` first-class and
**owned from-source**, plus a home for the two guardrail layers we designed:

- **L1 — sandbox**: `guix shell -C` (kernel-enforced, intent-blind; peer to NVIDIA NemoClaw's OpenShell).
- **L2 — egress secret redaction**: rules-as-Scheme → generated filter behind a TLS-intercepting proxy.

Both repos are **ADR-based** (no separate architecture docs — the Scheme *is* the architecture),
mirroring the ivs-infrastructure ADR convention. `pi` is the only backend now; the design
anticipates `hermes`, `openclaw`, `claude-code`.

**Validation bar (today):** from the `archimedes` repo, compose and launch the son's pi agent via a
single `guix shell` command.

### Decisions locked with the user
1. **Two repos:** `guix-agentic` (framework, OUH-MESHLab) + `archimedes` (consumer, local-only `~/src/archimedes`).
2. **archimedes is a full Guix channel** (own `.guix-channel` with `guix-agentic` + `nonguix` deps);
   consumed via `channels.scm` eventually, via `-L` during local dev.
3. **Network/model posture for Archimedes:** *Cloud API, open network.* Sandbox renders `-C -N`,
   filesystem-confined to the son's repo. Egress not enforced for this agent (FS sandbox is the boundary).
4. **Pi packaging:** *own pi from-source* in guix-agentic — heavy (~hundreds of npm deps) → **follow-up #1**, not a blocker.
5. **L2 scope:** *scaffold now, enforce later* (cooperative Guile filter day-one; nft/netns enforced as follow-up ADR).
6. **Skill injection mechanism (decided 2026-06-07, post-verification):** *symlink-into-config-dir*, not
   `--skill` flags. Skill packages accumulate store paths into the framework var `GUIX_AGENTIC_PI_SKILL_PATH`;
   the launcher symlinks each into `$PI_CODING_AGENT_DIR/skills/`, which pi auto-discovers. Rationale:
   profile-union composition (multiple skill packages merge cleanly via search-path) and backend-neutrality
   (a future backend just maps the same dir into its own convention). `--skill <path>` is retained **only**
   as a documented regression fallback if a pi version stops auto-loading the skills dir. ADR-0003.

### Reconciliation: "own from-source" + "validate today"
The composition layer is decoupled from the pi build. Day-one the launcher execs the pi **already in
the user's guix-home profile** (backend `launcher` unset → execs `pi` from `PATH`). The from-source
`(guix-agentic packages pi)` proceeds in parallel and swaps in via a one-line backend change once it
builds. Preserves today's validation without abandoning the from-source decision.

### Verified against pi 0.78.1 source (2026-06-07)
Read directly from `@earendil-works/pi-coding-agent` 0.78.1 (`dist/config.js`, `dist/core/resource-loader.js`,
`dist/core/skills.js`, `dist/cli/args.js`):
- **`PI_CODING_AGENT_DIR` — REAL.** `getAgentDir()` (config.js) returns it (default `~/.pi/agent`).
  Var name is derived as `${APP_NAME.toUpperCase()}_CODING_AGENT_DIR`, so a rebranded backend would
  change it — backend `config-dir-env` field is correct to keep this configurable.
- **`SYSTEM.md` / `APPEND_SYSTEM.md` / `AGENTS.md` — REAL, exact, case-sensitive** (resource-loader.js).
  Read **directly from the agent dir** (`$PI_CODING_AGENT_DIR/SYSTEM.md`, …), *not* a nested `.pi/`.
  The launcher writing them flat into `CFGDIR` is correct. (The nested `.pi/` form is only the
  *project-local* override, which the sandbox excludes by confining cwd.)
- **`PI_SKILL_PATH` — DOES NOT EXIST.** Pi finds skills only via `$PI_CODING_AGENT_DIR/skills/*/SKILL.md`,
  `./.pi/skills/`, or repeatable `--skill <path>`. **Consequence:** the accumulating search-path var is
  the *framework's own* (`GUIX_AGENTIC_PI_SKILL_PATH`), consumed by the launcher, which symlinks each
  skill into `CFGDIR/skills/` — pi never sees the var. (`--skill` flags are the documented fallback if
  the symlink approach regresses.)
- **Bonus real vars for sealed/test runs:** `PI_OFFLINE` (no startup network), `PI_SKIP_VERSION_CHECK`,
  `PI_CODING_AGENT_SESSION_DIR`, `PI_PACKAGE_DIR`. The smoke test should set `PI_OFFLINE=1`
  `PI_SKIP_VERSION_CHECK=1` so it passes in a no-network container.

---

## Repo 1 — `guix-agentic` (framework, no agent content)

```
guix-agentic/
├── .guix-channel                 ; (version 0) (directory "guix-agentic") (dependencies nonguix)
├── README.md  CLAUDE.md  LICENSE.md  .gitignore  guix.scm  channels-lock.scm
└── guix-agentic/
    ├── packages/
    │   ├── pi.scm                ; (guix-agentic packages pi)      — first-class pi (FOLLOW-UP build)
    │   ├── pi-deps.scm           ; npm-importer output             (FOLLOW-UP)
    │   ├── skills.scm            ; EXPORTS make-pi-skill factory
    │   └── personas.scm          ; EXPORTS make-pi-fragment factory
    ├── agents/
    │   ├── core.scm              ; EXPORTS <agent>, agent->package, agent->manifest-entries, launcher gexp
    │   └── backends.scm          ; EXPORTS <agent-backend>, pi-backend
    ├── guardrails/
    │   ├── sandbox.scm           ; EXPORTS <sandbox>, sandbox-meet, sandbox->guix-shell-args
    │   ├── rules.scm             ; EXPORTS <redaction-rule>, %default-redaction-rules, emitters (FOLLOW-UP)
    │   └── redact.scm            ; EXPORTS guix-agentic-redact package                         (FOLLOW-UP)
    ├── Docs/adr/
    │   ├── 0000-template.md  README.md
    │   ├── 0001-pi-first-class-from-source.md
    │   ├── 0002-agent-composition-record.md
    │   ├── 0003-agent-backend-indirection.md  ; MUST record: pi exposes no skill env var → framework
    │   │                                       ;   synthesizes the config dir; skills via symlink, --skill fallback

    │   ├── 0004-l1-sandbox-as-invocation-not-package.md
    │   └── 0005-l2-redaction-rules-as-scheme.md
    └── tests/
        ├── test-modules-load.sh
        └── smoke-agent.scm       ; a TRIVIAL in-repo agent (one fragment + one skill) so the
                                  ;   framework self-validates WITHOUT depending on the archimedes repo
```

`.guix-channel` mirrors `~/src/guix-systole/.guix-channel`. Module naming `(guix-agentic <subdir> NAME)`.
ADR format mirrors `/home/rafael/src/ivs-infrastructure/main/Docs/adr/`
(Status/Date/Deciders/Diagrams/PR/Context/Decision/Alternatives/Consequences/**Conformance**/References;
`NNNN-kebab.md`; append-only / supersede).

**This repo's public API is now load-bearing** (a second repo consumes it). Each module's
`#:export` list is part of the contract: `make-pi-skill`, `make-pi-fragment`, `agent`, `<agent>`
accessors, `agent->package`, `agent->manifest-entries`, `pi-backend`, `<agent-backend>`, `sandbox`,
`<sandbox>` accessors, `sandbox->guix-shell-args`, `sandbox-meet`. ADR-0002/0003/0004 document it.

### Core abstraction — `agents/core.scm` + `agents/backends.scm`
House style: `define-record-type*` per `/home/rafael/.dotfiles/entelequia/lib/records.scm`.

```scheme
(define-record-type* <agent> agent make-agent agent?
  (name agent-name)                                    ; "archimedes" → bin/archimedes
  (backend agent-backend (default pi-backend))
  (system agent-system (default #f))                   ; SYSTEM.md fragment (REPLACES; singleton)
  (append-system agent-append-system (default '()))    ; APPEND_SYSTEM.md fragments (composable)
  (agents-md agent-agents-md (default '()))             ; AGENTS.md fragments (concatenated)
  (skills agent-skills (default '()))                   ; skill PACKAGES (PI_SKILL_PATH; union)
  (extra-packages agent-extra-packages (default '()))   ; tools on PATH
  (sandbox agent-sandbox (default (sandbox)))           ; <sandbox> — L1
  (egress agent-egress (default #f)))                    ; #f | <egress> — L2

(define-record-type* <agent-backend> agent-backend* make-agent-backend agent-backend?
  (id backend-id) (launcher backend-launcher (default #f))   ; #f → exec from PATH
  (command backend-command (default "pi"))
  (config-dir-env backend-config-dir-env (default "PI_CODING_AGENT_DIR"))   ; CONFIRMED (config.js getAgentDir)
  (skill-path-env backend-skill-path-env (default "GUIX_AGENTIC_PI_SKILL_PATH"))) ; FRAMEWORK var (NOT pi-native);
                                                                            ;   launcher reads it, symlinks into CFGDIR/skills/
```

Builders: `agent->package` → `trivial-build-system` package emitting `bin/<name>` (launcher), with
persona-fragment store paths baked via `#$(file-append <frag> "/share/pi/...")`; `agent->manifest-entries`
→ list for `packages->manifest`.

Launcher algorithm (skills resolved at *runtime* from the framework search-path var; persona baked at
build time). Pi has **no** skill env var — skills reach pi solely by landing in `CFGDIR/skills/`, where
`CFGDIR` *is* `PI_CODING_AGENT_DIR`:
```
1 CFGDIR=$(mktemp -d); trap cleanup EXIT; mkdir CFGDIR/skills
2 [ -n "$SYSTEM_FRAGMENT" ] && cp "$SYSTEM_FRAGMENT" CFGDIR/SYSTEM.md
3 cat $APPEND_FRAGMENTS > CFGDIR/APPEND_SYSTEM.md
4 cat $AGENTS_FRAGMENTS > CFGDIR/AGENTS.md
5 for d in $GUIX_AGENTIC_PI_SKILL_PATH; for s in $d/*/; ln -sfn $s CFGDIR/skills/  ; pi reads CFGDIR/skills/*/SKILL.md
6 export PI_CODING_AGENT_DIR=CFGDIR
7 if [ -n "$PI_SANDBOX_CMD" ]; then exec $PI_SANDBOX_CMD -- <command> "$@"; else exec <command> "$@"; fi
```

### Factories — `packages/skills.scm`, `packages/personas.scm`
- `make-pi-skill` (adapted from `~/src/guix-systole/.../packages/claude-skills.scm`): installs
  `share/pi/skills/<name>/SKILL.md` (+ extra data); declares the accumulating search-path (proven in
  `/home/rafael/.dotfiles/entelequia/packages/cyrus-sasl-xoauth2.scm`):
  `(native-search-paths (list (search-path-specification (variable "GUIX_AGENTIC_PI_SKILL_PATH") (files '("share/pi/skills")))))`.
  **Note:** this var is the framework's accumulator, not a pi var — pi has none (verified §"Verified
  against pi 0.78.1"). The launcher consumes it and symlinks each skill into `$PI_CODING_AGENT_DIR/skills/`.
- `make-pi-fragment`: file-only `trivial-build-system` package installing one markdown at
  `share/pi/{system,append-system,agents-md}/<name>.md`.

### L1 sandbox — `guardrails/sandbox.scm`
```scheme
(define-record-type* <sandbox> sandbox make-sandbox sandbox?
  (network sandbox-network (default 'none))   ; 'none | 'open | (allowlist HOST …)
  (expose sandbox-expose (default '())) (share sandbox-share (default '()))
  (no-cwd? sandbox-no-cwd? (default #t)) (cwd sandbox-cwd (default #f))
  (user sandbox-user (default #f)) (preserve sandbox-preserve (default '()))
  (extra-flags sandbox-extra-flags (default '())))
```
- `sandbox->guix-shell-args`: **inversion (verified)** — `guix shell -C` has no network by default;
  `-N` *enables* it. `'none`→ no flag, `'open`/`'allowlist`→ `-N`. `--no-cwd` default-on.
- Composition = **meet** (most-restrictive-wins): `sandbox-meet` unions RO `expose`, intersects RW
  `share`, network lattice `none ⊏ allowlist ⊏ open`. Sandbox lives on the *invocation/profile*, not
  as an additive package (ADR-0004).
- **Outer** generated wrapper builds the container and execs pi *inside*; pi never self-sandboxes.

### L2 redaction — `guardrails/rules.scm` + `guardrails/redact.scm` (FOLLOW-UP #2)
`<redaction-rule>` (name / `pattern` = regex *source string* / replacement / flags);
`%default-redaction-rules` (anthropic/openai/github/aws keys, private-key header, SSN, CC w/ Luhn in
code, email) as plain data — the user's "inline the proxy as a Scheme package" idea (ADR-0005).
`guix-agentic-redact` build phase **generates** a Guile filter (`(ice-9 regex)` + `guile-gnutls`;
avoids mitmproxy's heavy Python closure) via the `call-with-output-file`+`format`+`chmod` mechanism
from `/home/rafael/.dotfiles/entelequia/packages/opencode.scm`. Tiers: **cooperative** (day-one;
honest caveat: pi is Node and ignores `HTTPS_PROXY`, so it constrains only curl/git/requests, not pi)
vs **enforced** (follow-up: `-N` netns + nft `:443→:8080` + transparent proxy + runtime CA;
`NODE_EXTRA_CA_CERTS` is the key that MITMs Node; needs `CAP_NET_ADMIN` → Shepherd service).

---

## Repo 2 — `archimedes` (consumer channel, `~/src/archimedes`, local-only)

```
archimedes/
├── .guix-channel                 ; (version 0) (directory "archimedes")
│                                 ;   (dependencies (channel (name guix-agentic) (url …OUH-MESHLab…))
│                                 ;                  (channel (name nonguix) …))
├── README.md  channels-lock.scm
└── archimedes/
    ├── personas/archimedes-APPEND_SYSTEM.md   ; the owl-tutor persona prose
    ├── skills/socratic-method/SKILL.md        ; guiding questions, smallest next step, never the answer
    ├── skills/git-collaboration/SKILL.md      ; work inside son's repo: diffs, tiny commits, git add -p
    ├── packages.scm              ; (archimedes packages) — uses make-pi-fragment / make-pi-skill
    ├── agent.scm                 ; (archimedes agent) — the `archimedes` <agent> + archimedes-launcher
    ├── manifests/archimedes.scm  ; packages->manifest (agent->manifest-entries archimedes)
    └── Docs/adr/                 ; this repo's own ADRs (e.g. 0001-why-append-not-system-prompt.md)
```

```scheme
;; archimedes/agent.scm
(use-modules (guix-agentic agents core) (guix-agentic agents backends)
             (guix-agentic guardrails sandbox) (archimedes packages)
             (gnu packages version-control) (gnu packages rust-apps))
(define-public archimedes
  (agent (name "archimedes") (backend pi-backend)
         (append-system (list pi-persona-archimedes))            ; APPEND, not SYSTEM (layers on pi base)
         (skills (list pi-skill-socratic-method pi-skill-git-collaboration))
         (extra-packages (list git ripgrep))
         (sandbox (sandbox (network 'open) (no-cwd? #t)
                           (share (list (or (getenv "ARCHIMEDES_WORKDIR")
                                            (string-append (getenv "HOME") "/code/son"))))))
         (egress #f)))                                           ; FS sandbox is the boundary
(define-public archimedes-launcher (agent->package archimedes))
```

Archimedes rendered container (today): `guix shell -C -N --no-cwd --share=$ARCHIMEDES_WORKDIR -- pi "$@"`.

**Validation command (today, local dev, both repos local, guix-home pi on PATH):**
```
guix shell -L ~/src/archimedes -L ~/src/guix-agentic \
  -m ~/src/archimedes/archimedes/manifests/archimedes.scm -- archimedes
```
Once published + pinned: add both channels to `channels.scm` and drop the `-L` flags.

---

## Sequencing

**Today (validation bar) — guix-agentic first, then archimedes:**
1. guix-agentic scaffold: `.guix-channel`, `guix.scm`, `channels-lock.scm`, README/CLAUDE, ADR 0000/README.
2. `agents/core.scm` + `backends.scm` (pi-backend, launcher `#f`) + launcher gexp.
3. `packages/skills.scm` (`make-pi-skill`) + `packages/personas.scm` (`make-pi-fragment`) — factories only.
4. `guardrails/sandbox.scm` (`<sandbox>`, renderer, meet).
5. `tests/smoke-agent.scm` + `tests/test-modules-load.sh` → self-validate the framework in isolation.
6. guix-agentic ADRs 0002/0003/0004.
7. **archimedes repo:** `.guix-channel` (deps on guix-agentic + nonguix), persona md, 2 skill SKILL.md,
   `packages.scm`, `agent.scm`, `manifests/archimedes.scm`, repo README + ADR-0001.
8. Run the validation command from the archimedes repo.

**Follow-up #1 — own pi from-source (guix-agentic):** `guix import npm @earendil-works/pi-coding-agent`
→ `packages/pi-deps.scm` + clean `packages/pi.scm` (symbol `pi`, `bin/pi`, `PI_SKILL_PATH` search-path);
point `pi-backend` `launcher` at it. ADR-0001. Re-run validation against owned binary.

**Follow-up #2 — L2 scaffold (guix-agentic):** `guardrails/rules.scm` + `redact.scm` (Guile filter, cooperative). ADR-0005.

**Follow-up #3 — L2 enforced:** Shepherd `agentic-sandbox-service` (netns + nft + transparent proxy + CA).

**Follow-up #4 — publish:** push guix-agentic to OUH-MESHLab; decide archimedes hosting; pin both in `channels.scm`; drop `-L`.

---

## Verification
- **Framework self-test (guix-agentic, no external deps):** `tests/test-modules-load.sh`; build
  `tests/smoke-agent.scm` and run its launcher — confirms records/builders/sandbox compose. Run with
  `PI_OFFLINE=1 PI_SKIP_VERSION_CHECK=1` so it passes inside a no-network container.
- **End-to-end (archimedes):** the validation command starts pi; confirm synthesized
  `PI_CODING_AGENT_DIR` holds `APPEND_SYSTEM.md` (owl persona) and `skills/{socratic-method,git-collaboration}`
  symlinks (inspect via a `pi -p` probe).
- **Sandbox confinement:** inside the launched agent, write outside `$ARCHIMEDES_WORKDIR` must fail,
  inside must succeed; `$HOME`/store not writable.
- **From-source pi (follow-up):** `guix build -L . pi && ls $(guix build -L . pi)/bin` shows `pi`.
- **Rules generator (follow-up):** unit test round-trips each `%default-redaction-rules` pattern
  through the emitted filter (guards `~s` cross-language escaping).

## Riskiest assumptions
1. **pi config contract** — ~~RESOLVED 2026-06-07~~ (see §"Verified against pi 0.78.1"). `PI_CODING_AGENT_DIR`
   confirmed; `PI_SKILL_PATH` confirmed **non-existent** → framework owns `GUIX_AGENTIC_PI_SKILL_PATH`,
   launcher symlinks into `CFGDIR/skills/`; `--skill` is the documented fallback. Prefer `APPEND_SYSTEM.md`
   over `SYSTEM.md` so a project-local `.pi/` can't clobber the persona (still holds). Residual risk:
   pi minor-version bumps could move the skills dir — pin the pi version the launcher targets and
   re-run the smoke test on bump.
2. **Cross-repo API stability** — archimedes now depends on guix-agentic's `#:export` surface; pin
   guix-agentic in archimedes's `channels-lock.scm` once published. During local dev, `-L` ordering
   must put both load paths on the search path.
3. **From-source import volume** — hundreds of deps, each may need guix-openclaw's
   `delete-dev-dependencies` / nested-dep fixes → why it's follow-up #1.
4. **`~s` regex escaping** when emitting Scheme strings into the generated filter (SSN/CC backslashes).
5. **enforced L2 needs `CAP_NET_ADMIN`** outside unprivileged `guix shell -C` → Shepherd service.
