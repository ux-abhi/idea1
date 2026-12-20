// © Pexilim
// The Blink waitlist (www.blinkk.app). Double opt-in: the site's own function (Vercel, marketing/site/api/waitlist.mjs,
// where the Resend key lives) stores a signup here and gets back the new row's confirm and leave links to email; the
// person confirms on the site's confirm page, and can leave from any email. Only that function, holding MAILER_SECRET,
// ever sees the links, so nobody can confirm someone else's address. Answers the same whether an email is new or already
// listed (no way to probe who signed up); a filled honeypot is quietly dropped. Public, so JWT checks are off.
import { createClient } from "npm:@supabase/supabase-js@2.118.0";
import { corsFor, parseAction, parseAnswer, parseSignup, sameSecret } from "./input.ts";

const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
const SITE = "https://www.blinkk.app";
// shortcut: one global limit (signups in the last 10 minutes) instead of per-visitor; add a per-IP hash if it's ever hit.
const BURST = 100;
// Someone who is "in": confirmed their email, or got an early-access spot (which needs no confirm step).
const IN = "confirmed_at.not.is.null,early_access_at.not.is.null";

/** Counts a download on the person's row. The first time, returns who gets the welcome email with the download link,
 *  but only to the site's mailer (it alone holds MAILER_SECRET and sends mail). */
// shortcut: two requests at the same instant could both get the welcome; fine at this size, use update…returning if seen.
async function downloaded(value: string, by: "email" | "confirm_token", mailer: boolean) {
  const { data: person } = await admin.from("waitlist").select("email, unsubscribe, downloaded_at").eq(by, value).maybeSingle();
  if (!person) return null;
  await admin.rpc("note_download", { p_email: person.email });
  return mailer && !person.downloaded_at ? { to: person.email, leave: `${SITE}/leave.html?u=${person.unsubscribe}` } : null;
}

Deno.serve(async (req) => {
  const cors = corsFor(req.headers.get("Origin"));
  const json = (status: number, body: Record<string, unknown>) =>
    new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers: cors });
  if (req.method !== "POST") return json(405, { error: "POST only" });
  const body = await req.json().catch(() => null);

  // The five quick questions (survey.html), with the code from the person's own confirm link; only once confirmed.
  const answer = parseAnswer(body);
  const expired = () => json(404, { error: "This link has expired. Confirm your email first, or join again on the site." });
  if (!answer && (body as Record<string, unknown> | null)?.action === "answer") return expired();
  if (answer) {
    // Only what was answered: reopening the page later never blanks earlier answers, and skipping everything stores nothing.
    const given = Object.fromEntries(Object.entries(answer.answers).filter(([, v]) => v !== null && !(Array.isArray(v) && !v.length)));
    if (!Object.keys(given).length) return json(200, { ok: true });
    const { data: person, error: findError } = await admin.from("waitlist").select("id")
      .eq("confirm_token", answer.token).or(IN).maybeSingle();
    if (findError) return json(502, { error: "Something went wrong. Try again in a minute." });
    if (!person) return expired();
    const { error } = await admin.from("waitlist_answer")
      .upsert({ waitlist_id: person.id, ...given, updated_at: new Date().toISOString() });
    return error ? json(502, { error: "Something went wrong. Try again in a minute." }) : json(200, { ok: true });
  }

  // The site's daily mailer: people who are in (confirmed or holding a spot) and joined 2 to 30 days ago, haven't answered and haven't been asked yet get one
  // email asking for the five questions. Marked as asked here, so nobody is ever asked twice.
  if ((body as Record<string, unknown> | null)?.action === "followups") {
    if (!sameSecret(req.headers.get("x-blink-mailer"), Deno.env.get("MAILER_SECRET"))) return json(401, { error: "Not allowed" });
    const day = 86_400_000;
    const { data: due, error } = await admin.from("waitlist").select("id, email, confirm_token, unsubscribe")
      .is("followup_at", null).or(IN)
      .lt("created_at", new Date(Date.now() - 2 * day).toISOString()).gt("created_at", new Date(Date.now() - 30 * day).toISOString())
      .limit(50);
    if (error) return json(502, { error: "Couldn't read the waitlist." });
    const ids = (due ?? []).map((p) => p.id);
    if (!ids.length) return json(200, { ok: true, mail: [] });
    const { data: answered, error: readError } = await admin.from("waitlist_answer").select("waitlist_id").in("waitlist_id", ids);
    // Marked as asked before the site sends: if marking fails, nobody is mailed (else they'd get it again every day).
    const { error: markError } = readError ? { error: readError }
      : await admin.from("waitlist").update({ followup_at: new Date().toISOString() }).in("id", ids);
    if (markError) return json(502, { error: "Couldn't update the waitlist." });
    const done = new Set((answered ?? []).map((a) => a.waitlist_id));
    const ask = (due ?? []).filter((p) => !done.has(p.id));
    return json(200, { ok: true, mail: ask.map((p) => ({
      to: p.email, survey: `${SITE}/survey.html?t=${p.confirm_token}`, leave: `${SITE}/leave.html?u=${p.unsubscribe}`,
    })) });
  }

  // How many early-access spots are left, for the site's form. Public: it's one number.
  if ((body as Record<string, unknown> | null)?.action === "spots") {
    const { data, error } = await admin.rpc("early_spots_left");
    return error ? json(502, { error: "Something went wrong." }) : json(200, { ok: true, left: data });
  }

  // From the site's confirm and leave pages (a real click, not a link scanner opening the email's link).
  const action = parseAction(body);
  // The site's survey mailer, once someone presses Send: their answers and address, the first time only, so the site
  // can thank a beta "yes" and tell the owner. Later sends of the same survey get nothing (no repeat emails).
  if (action?.kind === "finished") {
    if (!sameSecret(req.headers.get("x-blink-mailer"), Deno.env.get("MAILER_SECRET"))) return json(401, { error: "Not allowed" });
    const { data: person, error: findError } = await admin.from("waitlist").select("id, email, unsubscribe")
      .eq("confirm_token", action.token).or(IN).maybeSingle();
    if (findError) return json(502, { error: "Something went wrong. Try again in a minute." });
    if (!person) return expired();
    // shortcut: only the first Send mails, so a "maybe" changed to "yes" later gets no thank-you (it shows in the table);
    // add a separate beta_mailed_at if that happens.
    const { data: answers, error } = await admin.from("waitlist_answer").update({ finished_at: new Date().toISOString() })
      .eq("waitlist_id", person.id).is("finished_at", null)
      .select("slips, uses, first_feature, pay, beta, notch, note").maybeSingle();
    if (error) return json(502, { error: "Something went wrong. Try again in a minute." });
    return json(200, { ok: true, mail: answers ? { to: person.email, leave: `${SITE}/leave.html?u=${person.unsubscribe}`, answers } : null });
  }
  if (action) {
    if (action.kind === "confirm") {
      // Confirms once (a later click never moves the date) and gives an early-access spot if one was asked for and is free.
      const { data: spot, error } = await admin.rpc("confirm_signup", { p_token: action.token });
      if (error) return json(502, { error: "Something went wrong. Try again in a minute." });
      if (!spot) return json(404, { error: "This link has expired. Join again on the site." });
      // Confirmed: Blink downloads on the confirm page whether or not a spot was free (the 100 is a counter, not a gate).
      const welcome = await downloaded(action.token, "confirm_token", sameSecret(req.headers.get("x-blink-mailer"), Deno.env.get("MAILER_SECRET")));
      return json(200, { ok: true, spot, welcome });
    }
    const { error } = await admin.from("waitlist").delete().eq("unsubscribe", action.token);
    return error ? json(502, { error: "Something went wrong. Try again in a minute." }) : json(200, { ok: true });
  }

  const signup = parseSignup(body);
  if (signup === "bot") return json(200, { ok: true });
  if (typeof signup === "string") return json(400, { error: signup });
  // Signups come only through the site's mailer (api/waitlist.mjs). A script calling this URL directly could otherwise
  // fill the global limit below and turn every real visitor away; a wrong secret is a loud error, not a silent "ok".
  const mailer = sameSecret(req.headers.get("x-blink-mailer"), Deno.env.get("MAILER_SECRET"));
  if (!mailer) return json(401, { error: "Join on www.blinkk.app." });

  const since = new Date(Date.now() - 10 * 60_000).toISOString();
  const { count, error: countError } = await admin.from("waitlist").select("id", { count: "exact", head: true }).gte("created_at", since);
  if (countError) return json(502, { error: "Something went wrong. Try again in a minute." });
  if ((count ?? 0) >= BURST) return json(429, { error: "Lots of people are joining right now. Try again in a few minutes." });

  // Unconfirmed waitlist signups don't linger: a month after joining without confirming, they're gone. Spot holders stay.
  await admin.from("waitlist").delete().is("confirmed_at", null).is("early_access_at", null).lt("created_at", new Date(Date.now() - 30 * 86_400_000).toISOString());

  const consented = signup.wants_early ? { feedback_consent_at: new Date().toISOString() } : {};
  const { data: row, error } = await admin.from("waitlist").insert({ ...signup, ...consented }).select("confirm_token, unsubscribe").maybeSingle();
  if (error && error.code !== "23505") return json(502, { error: "Something went wrong. Try again in a minute." });
  // Early access while spots are left: the spot, the download and a welcome email at once, no confirm step.
  if (signup.wants_early) {
    // Already listed (the waitlist, before early access): now they asked for it and ticked the feedback box too.
    if (!row) {
      await admin.from("waitlist").update({ wants_early: true }).eq("email", signup.email);
      await admin.from("waitlist").update(consented).eq("email", signup.email).is("feedback_consent_at", null);
    }
    const { data: spot, error: spotError } = await admin.rpc("claim_spot", { p_email: signup.email });
    if (spotError) return json(502, { error: "Something went wrong. Try again in a minute." });
    if (spot) return json(200, { ok: true, download: true, welcome: await downloaded(signup.email, "email", mailer) });
  }
  // The waitlist (no spot left, or didn't ask): the confirm email; confirming gives the download.
  // A new row: hand the mailer the links to email.
  const links = (r: { confirm_token: string; unsubscribe: string }) =>
    ({ to: signup.email, confirm: `${SITE}/confirm.html?t=${r.confirm_token}`, leave: `${SITE}/leave.html?u=${r.unsubscribe}` });
  if (row && mailer) return json(200, { ok: true, mail: links(row) });
  // Already on the list: same answer. Not confirmed yet (the first email may never have arrived): the links again, at
  // most once an hour, so a stranger can't make us mail someone over and over.
  if (!row && mailer) {
    const hourAgo = new Date(Date.now() - 3_600_000).toISOString();
    const { data: again } = await admin.from("waitlist").update({ mailed_at: new Date().toISOString() })
      .eq("email", signup.email).is("confirmed_at", null).or(`mailed_at.is.null,mailed_at.lt.${hourAgo}`).lt("created_at", hourAgo)
      .select("confirm_token, unsubscribe").maybeSingle();
    if (again) return json(200, { ok: true, mail: links(again) });
  }
  return json(200, { ok: true });
});
