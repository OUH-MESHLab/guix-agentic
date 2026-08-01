;;; guix-agentic — web: give an agent a Claude-style web tool surface
;;;
;;; Two LLM-callable tools, packaged as a self-contained pi extension
;;; (web/index.ts — no npm deps; node's global `fetch`, pi-provided
;;; `typebox`):
;;;
;;;   web_search  — structured search via a SELF-HOSTED SearxNG (JSON
;;;                 API).  Queries stay on the user's infrastructure;
;;;                 no third-party search API, no key.
;;;   web_fetch   — GET a URL, strip HTML to readable text, size-capped.
;;;
;;; The SearxNG base URL is baked into the extension at build time
;;; (deterministic, no env plumbing through the sandbox).  This
;;; capability adds NO sandbox relaxation: it only makes sense for an
;;; agent whose sandbox already has `(network 'open)` — compose-time we
;;; cannot check that, so `with-web` documents rather than enforces it.
;;;
;;; Relation to foraging: web_search/web_fetch are INLINE lookups (the
;;; agent's own context, its own judgement); `dispatch forager` remains
;;; the path for bounded DEEP web tasks that deserve an isolated,
;;; cheaper worker.  The steer spells that split out.

(define-module (guix-agentic capabilities web)
  #:use-module (guix gexp)
  #:use-module (guix-agentic packages extensions)  ; make-pi-extension
  #:use-module (guix-agentic packages personas)    ; make-pi-fragment
  #:use-module (guix-agentic agents core)
  #:export (make-web-extension
            web-steer
            with-web))

;;; --- the extension ----------------------------------------------------------

(define (make-web-extension searxng-url)
  "A pi extension package registering web_search (SearxNG JSON at
SEARXNG-URL) and web_fetch.  The URL is substituted into the TypeScript
at build time."
  (make-pi-extension
   #:name "web"
   #:index-ts
   (computed-file
    "web-index.ts"
    (with-imported-modules '((guix build utils))
      #~(begin
          (use-modules (guix build utils))
          (copy-file #$(local-file "web/index.ts") #$output)
          (make-file-writable #$output)
          (substitute* #$output
            (("@SEARXNG_URL@") #$searxng-url)))))
   #:synopsis "web_search (self-hosted SearxNG) + web_fetch tools"
   #:description
   "Claude-style inline web tools for a pi agent: structured search through a
self-hosted SearxNG instance and a size-capped URL fetcher."))

;;; --- the steer --------------------------------------------------------------

(define %web-md
  (plain-file "web.md" "\
# Web tools (web_search / web_fetch)

You have first-class web tools — use them instead of curl for lookups:

- `web_search` — self-hosted SearxNG (private; queries never reach a
  third-party search API).  Reach for it whenever the answer may postdate
  your training, is version/release/pricing-shaped, or the user asks you
  to look something up.
- `web_fetch` — read a specific page (search result, doc link, URL the
  user pasted).  Text only, capped; use bash + curl for binary downloads.

Habits:
- Search first, then fetch the 1-2 most promising results — do not fetch
  every hit.
- Cite the URL for any claim you take from the web.
- If a search errors, the SearxNG instance (tailnet) may be unreachable —
  say so; do not silently fall back to guessing.
- For a bounded DEEP dive (multi-page research, reading a whole repo or
  spec), prefer dispatching a forager if you have one — inline web tools
  are for lookups that inform the work at hand.
"))

(define web-steer
  (make-pi-fragment
   #:name "web"
   #:kind "append-system"
   #:content %web-md
   #:synopsis "When and how to use web_search/web_fetch"))

;;; --- composition ------------------------------------------------------------

(define* (with-web a #:key searxng-url)
  "Return agent A with the web_search/web_fetch extension (SearxNG at
SEARXNG-URL) and its usage steer.  A's sandbox must already have
`(network 'open)' — this capability adds tools, not egress."
  (unless (and (string? searxng-url) (string-prefix? "http" searxng-url))
    (error "with-web: #:searxng-url must be an http(s) URL" searxng-url))
  (agent
   (inherit a)
   (extensions (cons (make-web-extension searxng-url) (agent-extensions a)))
   (append-system (cons web-steer (agent-append-system a)))))
