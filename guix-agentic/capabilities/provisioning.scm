;;; guix-agentic — project provisioning: bare repo + worktrees (multi-agent-ready)
;;;
;;; A capability for laying out a cloned repository as a SHARED bare object store
;;; plus per-agent WORKTREES, so several agents can work the same repo on
;;; independent branches without stepping on one tree.  This is the layout a
;;; multi-agent run wants by default: one `.bare/` object store, N worktrees.
;;;
;;;   <root>/
;;;     .bare/            git clone --bare <url> .bare   (the shared object store)
;;;     .git              file: "gitdir: ./.bare"        (so git works from root)
;;;     <default-branch>/ primary worktree
;;;     <agent-name>/     a worktree per agent, on its own branch
;;;
;;; Mechanism = a small POSIX-sh CLI (`project-provision`) over `git worktree` +
;;; two skills, packaged via the existing factories — pi's "CLI + README skill"
;;; surface, no MCP server, no heavy closure.  Like Layer-1 structural, it works
;;; entirely in the working tree (cwd), so `with-provisioning` adds NO out-of-cwd
;;; share — the agent's sandbox already maps cwd.  Cloning needs network, which is
;;; the agent's own `network` posture, not this capability's concern.

(define-module (guix-agentic capabilities provisioning)
  #:use-module ((guix licenses) #:prefix license:)
  #:use-module (guix build-system trivial)
  #:use-module (guix gexp)
  #:use-module (guix packages)
  #:use-module (gnu packages base)               ; coreutils
  #:use-module (gnu packages version-control)    ; git
  #:use-module (guix-agentic packages skills)
  #:use-module (guix-agentic packages personas)  ; make-pi-fragment
  #:use-module (guix-agentic agents core)
  #:export (project-provision-cli
            provisioning-clone-skill
            provisioning-worktree-skill
            provisioning-skills
            provisioning-fragment
            with-provisioning))

;;; --- the CLI ---------------------------------------------------------------

(define %provision-script
  (plain-file "project-provision" "\
#!/bin/sh
# project-provision — bare repo + worktrees layout for multi-agent work.
# Layout: <root>/.bare (object store), <root>/.git (gitdir pointer), and one
# worktree directory per branch/agent under <root>/.
set -eu

# Walk up from PWD to the dir holding .bare; print it, or empty.
find_root() {
  d=\"$PWD\"
  while [ \"$d\" != / ]; do
    if [ -d \"$d/.bare\" ]; then printf '%s\\n' \"$d\"; return 0; fi
    d=\"$(dirname \"$d\")\"
  done
  return 1
}

# git against the bare object store at <root>/.bare
bare() { git --git-dir=\"$ROOT/.bare\" \"$@\"; }

default_branch() {
  bare symbolic-ref --short HEAD 2>/dev/null \\
    || bare rev-parse --abbrev-ref origin/HEAD 2>/dev/null | sed 's#^origin/##' \\
    || echo main
}

cmd=\"${1:-list}\"; [ $# -gt 0 ] && shift

case \"$cmd\" in
  clone)
    url=\"${1:?usage: project-provision clone <url> [root-dir]}\"
    root=\"${2:-$(basename \"$url\" .git)}\"
    if [ -e \"$root\" ]; then echo \"project-provision: '$root' already exists\" >&2; exit 1; fi
    mkdir -p \"$root\"
    git clone --bare \"$url\" \"$root/.bare\"
    printf 'gitdir: ./.bare\\n' > \"$root/.git\"
    ROOT=\"$(cd \"$root\" && pwd)\"
    # Normalise the bare clone to a remotes layout so worktrees track origin/*.
    bare config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
    bare fetch origin --quiet || true
    def=\"$(default_branch)\"
    git -C \"$ROOT\" worktree add \"$def\" \"$def\" >/dev/null 2>&1 \\
      || git -C \"$ROOT\" worktree add -b \"$def\" \"$def\" \"origin/$def\"
    echo \"provisioned $ROOT (bare + worktree '$def')\"
    echo \"add an agent worktree with: (cd '$ROOT' && project-provision worktree <agent-name>)\"
    ;;
  worktree)
    name=\"${1:?usage: project-provision worktree <name> [base-ref]}\"
    ROOT=\"$(find_root)\" || { echo 'project-provision: not inside a provisioned project (no .bare)' >&2; exit 3; }
    base=\"${2:-$(default_branch)}\"
    git -C \"$ROOT\" worktree add -b \"$name\" \"$name\" \"$base\"
    echo \"worktree '$name' (branch '$name' off '$base') -> $ROOT/$name\"
    ;;
  remove)
    name=\"${1:?usage: project-provision remove <name>}\"
    ROOT=\"$(find_root)\" || { echo 'project-provision: not inside a provisioned project' >&2; exit 3; }
    git -C \"$ROOT\" worktree remove \"$name\"
    echo \"removed worktree '$name'\"
    ;;
  list)
    ROOT=\"$(find_root)\" || { echo 'project-provision: not inside a provisioned project' >&2; exit 3; }
    git -C \"$ROOT\" worktree list
    ;;
  path)
    find_root || { echo 'project-provision: not inside a provisioned project' >&2; exit 3; }
    ;;
  *)
    echo 'usage: project-provision {clone <url> [dir]|worktree <name> [base]|remove <name>|list|path}' >&2
    exit 2
    ;;
esac
"))

(define project-provision-cli
  (package
    (name "project-provision-cli")
    (version "0")
    (source #f)
    (build-system trivial-build-system)
    (arguments
     (list
      #:builder
      (with-imported-modules '((guix build utils))
        #~(begin
            (use-modules (guix build utils))
            (let* ((bin (string-append #$output "/bin"))
                   (dst (string-append bin "/project-provision")))
              (mkdir-p bin)
              (copy-file #$%provision-script dst)
              (chmod dst #o755))))))
    (propagated-inputs (list git coreutils))
    (synopsis "Bare-repo + worktrees project provisioning for multi-agent work")
    (description
     "A tiny CLI over @command{git worktree} that lays a cloned repository out as
a shared bare object store (@file{.bare/}) plus one worktree directory per
branch/agent, so several agents can work the same repo on independent branches
without contending for one working tree.  Commands: clone, worktree, remove,
list, path.")
    (home-page "https://github.com/OUH-MESHLab/guix-agentic")
    (license license:gpl3+)))

;;; --- skills ----------------------------------------------------------------

(define %clone-md
  (plain-file "SKILL.md" "\
---
name: provision-project
description: Clone a repo as a shared bare object store plus worktrees, ready for multi-agent work, instead of a plain git clone.
---

# provision-project

When asked to clone a project to work on it — especially when more than one agent
may touch it — RUN this command (do NOT `git clone` into a single tree, and do
NOT reproduce its steps with raw `git clone --bare` / `git worktree`; call the
CLI so there is one maintained code path):

    project-provision clone <url> [root-dir]

This creates `<root>/.bare/` (the shared object store), a `<root>/.git` pointer,
and a primary worktree for the default branch.  Then add an isolated worktree per
agent/task so each works its own branch over the same objects:

    cd <root>
    project-provision worktree <agent-or-task-name> [base-ref]

Each worktree is a normal checkout on its own branch — agents never collide.
`project-provision list` shows them; `project-provision remove <name>` cleans one
up.  Plain `git` works as usual inside any worktree.
"))

(define %worktree-md
  (plain-file "SKILL.md" "\
---
name: provision-worktree
description: Add or remove a per-agent worktree in an already-provisioned project.
---

# provision-worktree

Inside a provisioned project (one with a `.bare/` object store), give each
parallel task its own worktree + branch so trees never collide:

    project-provision worktree <name> [base-ref]   # add, on a new branch <name>
    project-provision list                          # show all worktrees
    project-provision remove <name>                 # drop one when done

`base-ref` defaults to the default branch.  The worktree is a normal git checkout
at `<root>/<name>`; commit, push, and rebase in it as usual.  Do not hand-edit
`.bare/` — treat it as the shared store only.
"))

(define provisioning-clone-skill
  (make-pi-skill
   #:name "provision-project"
   #:skill-md %clone-md
   #:synopsis "Clone a repo as bare + worktrees (multi-agent-ready)"))

(define provisioning-worktree-skill
  (make-pi-skill
   #:name "provision-worktree"
   #:skill-md %worktree-md
   #:synopsis "Add/remove per-agent worktrees in a provisioned project"))

(define provisioning-skills
  (list provisioning-clone-skill provisioning-worktree-skill))

;;; --- always-in-context steer -----------------------------------------------
;;; A skill description is a soft signal pi may or may not act on; for a firm
;;; convention ("clone for work => bare + worktrees, not a plain git clone") an
;;; append-system fragment keeps the rule in context so the capability is
;;; actually adopted rather than ignored in favour of the model's git-clone prior.

(define %steer
  (plain-file "project-provisioning.md" "\
# Cloning a repo to work on it

When you clone a repository in order to WORK on it, RUN the `project-provision`
CLI verbatim:

    project-provision clone <url> [root-dir]
    project-provision worktree <name> [base-ref]   # one per parallel task

Do NOT `git clone` into a single working tree, and do NOT hand-roll the layout
with raw `git clone --bare` / `git worktree` commands — call `project-provision`
so the `.bare/` + worktrees layout stays consistent and is the single code path
that gets maintained.  A throwaway inspection clone (read one file, discard) may
still use plain `git clone`.
"))

(define provisioning-fragment
  (make-pi-fragment
   #:name "project-provisioning"
   #:kind "append-system"
   #:content %steer
   #:synopsis "Prefer bare+worktrees provisioning over plain git clone for work"))

;;; --- composition -----------------------------------------------------------

(define* (with-provisioning a #:key (tool project-provision-cli))
  "Return agent A with the project-provisioning layer composed in: the TOOL on
PATH, the clone/worktree skills, and an append-system steer so the bare+worktrees
convention is reliably adopted.  No sandbox share is added — provisioning works
in cwd, which the agent's sandbox already maps (cloning uses the agent's own
`network` posture)."
  (agent
   (inherit a)
   (append-system (cons provisioning-fragment (agent-append-system a)))
   (skills (append provisioning-skills (agent-skills a)))
   (extra-packages (cons tool (agent-extra-packages a)))))
