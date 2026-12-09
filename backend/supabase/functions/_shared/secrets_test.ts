// © Pexilim
import { actAs, pick } from "./secrets.ts";

const server = { GROQ_API_KEY: "pooled", GOOGLE_CLIENT_ID: "app" };
const env = (n: string) => (n === "ANTHROPIC_API_KEY" ? "from-env" : undefined);

Deno.test("self-hosted: the server's keys, then the Edge Function environment", () => {
  if (pick("GROQ_API_KEY", "self", null, server, env) !== "pooled") throw new Error("server key");
  if (pick("ANTHROPIC_API_KEY", "self", null, server, env) !== "from-env") throw new Error("env fallback");
});

Deno.test("cloud: only the person's own keys, never the pooled or environment ones; the Google client is the app's", () => {
  if (pick("GROQ_API_KEY", "cloud", { GROQ_API_KEY: "mine" }, server, env) !== "mine") throw new Error("own key");
  if (pick("GROQ_API_KEY", "cloud", {}, server, env) !== undefined) throw new Error("no pooled key without a plan");
  if (pick("GROQ_API_KEY", "cloud", null, server, env) !== undefined) throw new Error("nobody set: nothing");
  if (pick("ANTHROPIC_API_KEY", "cloud", {}, server, env) !== undefined) throw new Error("no environment key");
  if (pick("GOOGLE_CLIENT_ID", "cloud", null, server, env) !== "app") throw new Error("app key");
});

Deno.test("actAs needs a request", () => {
  let threw = false;
  try { actAs("00000000-0000-0000-0000-00000000000a"); } catch { threw = true; }
  if (!threw) throw new Error("actAs outside serve() must throw");
});
