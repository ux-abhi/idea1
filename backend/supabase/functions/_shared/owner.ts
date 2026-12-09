// © Pexilim
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2.118.0";
import { actAs, serverMode } from "./secrets.ts";

/** True when this login is the server's one and only owner (the same rule as is_server_owner() in SQL). Only for
 *  self-hosted servers; cloud mode never has a server owner. */
export async function isServerOwner(admin: SupabaseClient, userId: string): Promise<boolean> {
  const { data, error } = await admin.from("profile").select("owner_id").limit(2);
  return !error && data?.length === 1 && data[0].owner_id === userId;
}

/** May this login use the server's functions (ADR-0001 §1)? Self-hosted: only its one owner, so a second account
 *  can't read the owner's mail, use their Google link or run up their AI bill. Blink Cloud: anyone who finished
 *  sign-up (has a profile); every function then reads and writes only their rows and their own keys.
 *  On yes, the request acts for this person from here on (their keys, see secrets.ts). */
export async function mayUse(userId: string, admin?: SupabaseClient): Promise<boolean> {
  const db = admin ?? createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  let allowed: boolean;
  if ((await serverMode()) === "cloud") {
    const { data, error } = await db.from("profile").select("owner_id").eq("owner_id", userId).maybeSingle();
    allowed = !error && data !== null;
  } else {
    allowed = await isServerOwner(db, userId);
  }
  if (allowed) actAs(userId);
  return allowed;
}
