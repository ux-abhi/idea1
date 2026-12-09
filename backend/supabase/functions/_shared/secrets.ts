// © Pexilim
// Keys and mail passwords (ADR-0001 §2). On a self-hosted server ("self" mode) the one owner's keys are server-wide:
// the ones added in the app (Settings › Connections, kept in Vault) win, Edge Function secrets are the fallback.
// On Blink Cloud ("cloud" mode) many people share the server, so a key is looked up for the person the request acts
// for: their own key, never another user's. The acting person is set per request with actAs() (mayUse() does it).
// With nobody set, cloud mode returns only the app's own keys (Google sign-in), so a forgotten actAs() fails closed.
import { AsyncLocalStorage } from "node:async_hooks";
import { createClient } from "npm:@supabase/supabase-js@2.118.0";

export type Mode = "self" | "cloud";

/** Keys that belong to the app, not to a person (the Google sign-in client): the server's own in both modes. */
const APP_KEYS = new Set(["GOOGLE_CLIENT_ID", "GOOGLE_CLIENT_SECRET", "GOOGLE_DESKTOP_CLIENT_ID", "GOOGLE_DESKTOP_CLIENT_SECRET"]);

/** Which value a name resolves to. Pure, for tests. In cloud mode a person's key comes only from their own keys;
 *  Pexilim's pooled AI keys arrive with plans (ADR-0001 §3, step 3), so until then nothing else is shared. */
export function pick(name: string, mode: Mode, own: Record<string, string> | null, server: Record<string, string>,
  env: (name: string) => string | undefined): string | undefined {
  if (mode === "self" || APP_KEYS.has(name)) return server[name] || env(name) || undefined;
  return own?.[name] || undefined;
}

const admin = () => createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

// Each request runs in its own store (serve() below), so two people's requests in one instance never share an owner.
const request = new AsyncLocalStorage<{ owner?: string }>();

/** Deno.serve with a fresh per-request store; every function's entry point uses it. */
export function serve(handler: (req: Request) => Response | Promise<Response>) {
  return Deno.serve((req) => request.run({}, () => handler(req)));
}

/** From here on, this request reads keys for this person. Call only after their login or token was checked. */
export function actAs(owner: string) {
  const store = request.getStore();
  if (!store) throw new Error("actAs outside serve()");
  if (store.owner && store.owner !== owner) throw new Error("a request acts for one person only");
  store.owner = owner;
}

// 15 s caches, so a key just saved in the app applies within moments.
let serverCache: { at: number; keys: Promise<Record<string, string>> } | null = null;
let modeCache: { at: number; mode: Promise<Mode> } | null = null;
const ownCache = new Map<string, { at: number; keys: Promise<Record<string, string>> }>();

async function rows(rpc: string, args?: Record<string, unknown>): Promise<Record<string, string>> {
  const { data, error } = await admin().rpc(rpc, args);
  if (error) throw new Error(`couldn't read saved keys: ${error.message}`);
  return Object.fromEntries((data as { name: string; value: string }[]).map((k) => [k.name, k.value]));
}

/** "self" unless server_info says "cloud". A failed read counts as cloud, the stricter mode. */
export function serverMode(): Promise<Mode> {
  if (!modeCache || Date.now() - modeCache.at > 15_000) {
    modeCache = {
      at: Date.now(),
      mode: (async () => {
        const { data, error } = await admin().from("server_info").select("value").eq("key", "mode").maybeSingle();
        if (error) { modeCache = null; return "cloud" as Mode; }
        return data?.value === "cloud" ? "cloud" : "self";
      })(),
    };
  }
  return modeCache.mode;
}

function cached(entry: { at: number; keys: Promise<Record<string, string>> } | null | undefined, load: () => Promise<Record<string, string>>,
  store: (e: { at: number; keys: Promise<Record<string, string>> } | null) => void) {
  if (entry && Date.now() - entry.at <= 15_000) return entry.keys;
  const fresh = { at: Date.now(), keys: load().catch((e) => { console.error(e.message); store(null); return {}; }) };
  store(fresh);
  return fresh.keys;
}

/** A key by its secret name, for the person this request acts for (see the top of this file). */
export async function secret(name: string): Promise<string | undefined> {
  const mode = await serverMode();
  const server = await cached(serverCache, () => rows("server_keys"), (e) => { serverCache = e; });
  const owner = request.getStore()?.owner;
  let own: Record<string, string> | null = null;
  if (mode === "cloud" && owner && !APP_KEYS.has(name)) {
    if (ownCache.size > 1000) for (const [k, v] of ownCache) if (Date.now() - v.at > 15_000) ownCache.delete(k);
    own = await cached(ownCache.get(owner), () => rows("user_keys", { owner }), (e) => { e ? ownCache.set(owner, e) : ownCache.delete(owner); });
  }
  return pick(name, mode, own, server, (n) => Deno.env.get(n));
}

/** Forget the caches (after the app saves or removes a key, so the check that follows sees it). */
export const forgetSecrets = () => { serverCache = null; ownCache.clear(); };
