/**
 * context-parachute: OpenCode plugin (V2 plugin API, `@opencode/plugin`).
 *
 * Wires the context-parachute host adapter into OpenCode. The adapter owns all
 * of the logic; this file only maps OpenCode events to its stdin JSON and its
 * stdout to extra system text.
 *
 *   session hook "context"     hooks/parachute-host.sh opencode context   (every model request)
 *   session hook "compaction"  hooks/parachute-host.sh opencode compact   (snapshot, arms the resume card)
 *   event session.step.ended   token usage of the last request, passed on with the next context call
 *
 * Install (the symlink is resolved to the repo file at load time):
 *   ln -s <repo>/integrations/opencode/context-parachute.ts ~/.config/opencode/plugins/context-parachute.ts
 *   (`install-host.sh opencode` does this; OpenCode loads every .ts/.js file or
 *   directory in the `plugins` dir of a config directory, no opencode.json entry.)
 *
 * FAIL-OPEN: every handler swallows its errors and never blocks a request.
 */

import { spawnSync } from "node:child_process";
import { realpathSync } from "node:fs";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { Plugin } from "@opencode/plugin";

// integrations/opencode/context-parachute.ts -> repo root (through the symlink, if any)
const REPO = resolve(dirname(realpathSync(fileURLToPath(import.meta.url))), "..", "..");
const HOST_SH = join(REPO, "hooks", "parachute-host.sh");

// Runs the adapter with a JSON event on stdin and returns its stdout ("" on timeout or spawn failure).
function runHost(event: string, payload: Record<string, unknown>): string {
  const result = spawnSync("bash", [HOST_SH, "opencode", event], {
    input: JSON.stringify(payload),
    encoding: "utf8",
    timeout: 5000,
  });
  return result.error ? "" : (result.stdout ?? "").trim();
}

export default Plugin.define({
  id: "context-parachute",
  setup: async (ctx) => {
    const cwd = String(ctx.location.directory);
    const usage = new Map<string, Record<string, number>>(); // session id -> usage of its last request, sent once
    const requested = new Set<string>(); // sessions that already made a request
    const windows = new Map<string, number>(); // "provider/model" -> context limit
    let windowsLoaded = 0;

    // Model context limit from the model list (refreshed at most once a minute when a model is unknown).
    const windowOf = async (model: { providerID: string; id: string }): Promise<number | undefined> => {
      const key = `${model.providerID}/${model.id}`;
      if (!windows.has(key) && Date.now() - windowsLoaded > 60_000) {
        windowsLoaded = Date.now();
        // bounded: a stalled lookup must not hold up the request (the adapter then uses its default window)
        const listed: any = await Promise.race([ctx.model.list(), new Promise((done) => setTimeout(() => done(undefined), 1000))]);
        for (const m of listed?.data ?? []) if (m?.limit?.context > 0) windows.set(`${m.providerID}/${m.id}`, m.limit.context);
      }
      return windows.get(key);
    };

    await ctx.session.hook("context", async (event) => {
      try {
        // The next request starts within ~35 ms of the step's end, before the event reaches the subscription below:
        // let it through first. Known limit: a slower event is picked up one request later.
        if (requested.has(event.sessionID)) await new Promise((done) => setTimeout(done, 100));
        requested.add(event.sessionID);
        const payload: Record<string, unknown> = { session_id: event.sessionID, cwd, ...usage.get(event.sessionID) };
        usage.delete(event.sessionID);
        const window = await windowOf(event.model).catch(() => undefined);
        if (window) payload.context_window = window;
        const text = runHost("context", payload);
        if (text) event.system.push({ type: "text", text });
      } catch {
        // fail-open
      }
    });

    await ctx.session.hook("compaction", (event) => {
      try {
        runHost("compact", { session_id: event.sessionID, cwd, trigger: "auto" });
      } catch {
        // fail-open: never cancel the compaction
      }
    });

    // The context hook carries no token usage: take it from the finished step and pass it on with the next request.
    const stop = new AbortController();
    void (async () => {
      try {
        for await (const e of ctx.event.subscribe({ types: ["session.step.ended"], signal: stop.signal })) {
          if (e.type !== "session.step.ended") continue;
          // one malformed event must not end usage tracking for the rest of the process
          const d: any = e.data;
          if (typeof d?.sessionID !== "string" || typeof d?.tokens?.input !== "number") continue;
          usage.set(d.sessionID, {
            input_tokens: d.tokens.input,
            cache_read_tokens: d.tokens.cache?.read ?? 0,
            cache_write_tokens: d.tokens.cache?.write ?? 0,
          });
        }
      } catch {
        // fail-open: without usage the adapter simply does not fire
      }
    })();
    return () => stop.abort();
  },
});
