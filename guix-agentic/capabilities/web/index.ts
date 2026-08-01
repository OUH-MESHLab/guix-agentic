/**
 * guix-agentic — web capability: web_search + web_fetch tools.
 *
 * Self-contained pi extension (no npm deps): `fetch` is the node >= 18
 * global, schema types come from pi-provided `typebox`.  The search
 * backend is a SearxNG instance whose base URL is baked in at build
 * time by `make-web-extension` (see web.scm); "@SEARXNG_URL@" is the
 * substitution placeholder.
 */

import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { Type } from "typebox";

const SEARXNG = "@SEARXNG_URL@";
const MAX_FETCH_CHARS = 50000;
const FETCH_TIMEOUT_MS = 30000;

/** Crude but dependency-free HTML -> readable text. */
function htmlToText(html: string): string {
  return html
    .replace(/<script[\s\S]*?<\/script>/gi, " ")
    .replace(/<style[\s\S]*?<\/style>/gi, " ")
    .replace(/<!--[\s\S]*?-->/g, " ")
    .replace(/<br\s*\/?>/gi, "\n")
    .replace(/<\/(p|div|h[1-6]|li|tr|table|blockquote|pre|section|article)>/gi, "\n")
    .replace(/<[^>]+>/g, " ")
    .replace(/&nbsp;/g, " ")
    .replace(/&amp;/g, "&")
    .replace(/&lt;/g, "<")
    .replace(/&gt;/g, ">")
    .replace(/&quot;/g, '"')
    .replace(/&#0?39;/g, "'")
    .replace(/[ \t]+/g, " ")
    .replace(/\n[ \t]*/g, "\n")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}

function withTimeout(signal: AbortSignal | undefined): AbortSignal {
  const timeout = AbortSignal.timeout(FETCH_TIMEOUT_MS);
  return signal ? AbortSignal.any([signal, timeout]) : timeout;
}

export default function (pi: ExtensionAPI) {
  pi.registerTool({
    name: "web_search",
    label: "Web search",
    description:
      "Search the web (self-hosted SearxNG; private, no third-party API). " +
      "Returns numbered titles, URLs and snippets. Use it for anything you " +
      "do not know, that may have changed since your training, or that the " +
      "user asks you to look up; follow up with web_fetch to read a result.",
    parameters: Type.Object({
      query: Type.String({ description: "Search query" }),
      max_results: Type.Optional(
        Type.Number({ description: "Maximum results to return (default 8)" }),
      ),
      category: Type.Optional(
        Type.String({
          description:
            "SearxNG category: general, it, science, news, files, images",
        }),
      ),
      time_range: Type.Optional(
        Type.String({ description: "Restrict by age: day, month or year" }),
      ),
    }),
    async execute(_toolCallId, params, signal) {
      const u = new URL(SEARXNG.replace(/\/+$/, "") + "/search");
      u.searchParams.set("q", params.query);
      u.searchParams.set("format", "json");
      if (params.category) u.searchParams.set("categories", params.category);
      if (params.time_range) u.searchParams.set("time_range", params.time_range);
      const r = await fetch(u, { signal: withTimeout(signal) });
      if (!r.ok) {
        throw new Error(
          `SearxNG returned HTTP ${r.status} — is the tailnet up? (${SEARXNG})`,
        );
      }
      const j: any = await r.json();
      const n = params.max_results ?? 8;
      const parts: string[] = [];
      for (const a of j.answers ?? []) {
        parts.push(
          `ANSWER: ${typeof a === "string" ? a : (a.answer ?? JSON.stringify(a))}`,
        );
      }
      for (const b of j.infoboxes ?? []) {
        parts.push(`INFO: ${b.infobox ?? ""} — ${htmlToText(b.content ?? "")}`);
      }
      const rs = (j.results ?? []).slice(0, n);
      rs.forEach((x: any, i: number) => {
        parts.push(
          `${i + 1}. ${x.title}\n   ${x.url}\n   ${(x.content ?? "").trim()}`,
        );
      });
      if (parts.length === 0) parts.push("No results.");
      return {
        content: [{ type: "text", text: parts.join("\n\n") }],
        details: {},
      };
    },
  });

  pi.registerTool({
    name: "web_fetch",
    label: "Web fetch",
    description:
      "Fetch a URL and return its readable text (HTML stripped, capped at " +
      "50k chars). Use it to read a web_search result or any URL the user " +
      "gives you. Not for downloads — use bash + curl for binaries.",
    parameters: Type.Object({
      url: Type.String({ description: "Absolute http(s) URL" }),
    }),
    async execute(_toolCallId, params, signal) {
      if (!/^https?:\/\//i.test(params.url)) {
        throw new Error("web_fetch: only absolute http(s) URLs");
      }
      const r = await fetch(params.url, {
        signal: withTimeout(signal),
        redirect: "follow",
        headers: {
          "User-Agent":
            "Mozilla/5.0 (X11; Linux x86_64) pi-agent-web-fetch/1.0",
          Accept:
            "text/html,application/xhtml+xml,text/plain,application/json;q=0.9,*/*;q=0.8",
        },
      });
      const ct = r.headers.get("content-type") ?? "";
      const body = await r.text();
      let text = /html|xml/i.test(ct) ? htmlToText(body) : body;
      let note = "";
      if (text.length > MAX_FETCH_CHARS) {
        text = text.slice(0, MAX_FETCH_CHARS);
        note = `\n\n[truncated at ${MAX_FETCH_CHARS} chars — fetch a more specific page if you need the rest]`;
      }
      return {
        content: [
          { type: "text", text: `HTTP ${r.status} ${ct}\n\n${text}${note}` },
        ],
        details: {},
      };
    },
  });
}
