// © Pexilim
// The waitlist form posts here (same site, so no CORS). This stores the signup on Pexilim's Supabase project, which
// answers this function alone (it holds MAILER_SECRET) with the confirm and leave links, then emails them through Resend
// with the key that lives only in the site's secrets (RESEND_KEY, RESEND_FROM). The browser only ever gets "ok" or an error.
import { confirmEmail, sendMail, welcomeEmail } from "./_email.mjs";

const UPSTREAM = process.env.WAITLIST_URL || "https://wjhvqnynjkljiqdmnyhw.supabase.co/functions/v1/waitlist";
const json = (status, body) => Response.json(body, { status });

const send = (mail) => sendMail([{ to: mail.to, leave: mail.leave, ...confirmEmail(mail.confirm, mail.leave) }]);
// The welcome email with the download link; a failed one is logged, never undoes the spot (the page starts the download).
async function welcome(person) {
  if (person && !(await sendMail([{ to: person.to, leave: person.leave, ...welcomeEmail(DOWNLOAD, person.leave) }])))
    console.error("waitlist: welcome email not sent");
}
// The current release (README: change it with each release). Old files stay on R2, so an old email's link still works
// and that copy updates itself.
export const DOWNLOAD = "https://downloads.blinkk.app/Blink-for-Users-0.5.dmg";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// The confirm page's button (the waitlist, after the 100): confirms through here so the welcome email can go out.
async function confirm(token) {
  if (typeof token !== "string" || !UUID.test(token)) return json(404, { error: "This link has expired. Join again on the site." });
  let upstream;
  try {
    upstream = await fetch(UPSTREAM, { method: "POST",
      headers: { "Content-Type": "application/json", "x-blink-mailer": process.env.MAILER_SECRET ?? "" },
      body: JSON.stringify({ action: "confirm", token }) });
  } catch {
    return json(502, { error: "Something went wrong. Try again in a minute." });
  }
  const answer = await upstream.json().catch(() => ({}));
  if (!upstream.ok) return json(upstream.status === 404 ? 404 : 502, { error: answer.error || "Something went wrong. Try again in a minute." });
  // Confirmed: Blink downloads, spot or not (the 100 is a counter, not a gate).
  await welcome(answer.welcome);
  return json(200, { ok: true, spot: answer.spot, download: DOWNLOAD });
}

export async function POST(request) {
  const body = await request.json().catch(() => null);
  if (!body || typeof body !== "object") return json(400, { error: "That doesn't look like an email address." });
  if (body.action === "confirm") return confirm(body.token);
  let upstream;
  try {
    upstream = await fetch(UPSTREAM, {
      method: "POST",
      headers: { "Content-Type": "application/json", "x-blink-mailer": process.env.MAILER_SECRET ?? "" },
      // Only the fields the waitlist reads; nothing else from the browser goes on.
      body: JSON.stringify({ email: body.email, consent: body.consent, website: body.website, source: body.source, early: body.early, feedback: body.feedback }),
    });
  } catch {
    return json(502, { error: "Something went wrong. Try again in a minute." });
  }
  const answer = await upstream.json().catch(() => ({}));
  // Anything but a bad address or the burst limit is our fault (often a wrong MAILER_SECRET): say so in the logs.
  if (!upstream.ok && upstream.status !== 400 && upstream.status !== 429) console.error("waitlist upstream", upstream.status, answer.error);
  if (!upstream.ok) return json(upstream.status === 429 ? 429 : upstream.status === 400 ? 400 : 502, { error: answer.error || "Something went wrong. Try again in a minute." });
  // No email went out: say so, so the person tries again instead of waiting for a link that never comes.
  if (answer.mail && !(await send(answer.mail))) {
    console.error("waitlist: confirmation email not sent");
    return json(502, { error: "We couldn't send your confirmation email. Try again in a minute." });
  }
  // One of the first 100: the download starts at once and the welcome email keeps the link.
  if (answer.download) {
    await welcome(answer.welcome);
    return json(200, { ok: true, download: DOWNLOAD });
  }
  return json(200, { ok: true });
}
