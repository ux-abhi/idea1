// © Pexilim
import assert from "node:assert/strict";
import { test } from "node:test";

process.env.MAILER_SECRET = "m".repeat(64);
process.env.RESEND_KEY = "re_test";
process.env.RESEND_FROM = "Blink <hello@blinkk.app>";
const { POST } = await import("../lib/waitlist.mjs");

function fakeNetwork(upstream) {
  const calls = [];
  globalThis.fetch = async (url, init) => {
    calls.push({ url: String(url), init });
    if (String(url).includes("resend.com")) return new Response("{}", { status: 200 });
    return Response.json(upstream.body, { status: upstream.status });
  };
  return calls;
}
const post = (body) => POST(new Request("https://www.blinkk.app/api/waitlist", { method: "POST", body: JSON.stringify(body) }));

test("a new signup is emailed, and the browser never sees the links", async () => {
  const calls = fakeNetwork({ status: 200, body: { ok: true, mail: { to: "sam@example.com", confirm: "https://www.blinkk.app/confirm.html?t=abc", leave: "https://www.blinkk.app/leave.html?u=def" } } });
  const res = await post({ email: "sam@example.com", consent: true, website: "", source: "site", extra: "dropped" });
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { ok: true });
  assert.equal(calls[0].init.headers["x-blink-mailer"], "m".repeat(64));
  assert.deepEqual(JSON.parse(calls[0].init.body), { email: "sam@example.com", consent: true, website: "", source: "site" });
  const [sent] = JSON.parse(calls[1].init.body);
  assert.equal(sent.to, "sam@example.com");
  assert.ok(sent.html.includes("confirm.html?t=abc") && sent.text.includes("leave.html?u=def"));
});

test("already listed: no email; errors pass through without detail", async () => {
  let calls = fakeNetwork({ status: 200, body: { ok: true } });
  assert.equal((await post({ email: "sam@example.com", consent: true })).status, 200);
  assert.equal(calls.length, 1);
  fakeNetwork({ status: 400, body: { error: "Please tick the box so we may email you." } });
  const bad = await post({ email: "sam@example.com" });
  assert.equal(bad.status, 400);
  assert.equal((await bad.json()).error, "Please tick the box so we may email you.");
  fakeNetwork({ status: 500, body: {} });
  assert.equal((await post({ email: "x@example.com", consent: true })).status, 502);
});

test("when the confirmation email can't be sent, the visitor is told to try again", async () => {
  globalThis.fetch = async (url) => String(url).includes("resend.com")
    ? new Response("down", { status: 500 })
    : Response.json({ ok: true, mail: { to: "sam@example.com", confirm: "https://www.blinkk.app/confirm.html?t=a", leave: "https://www.blinkk.app/leave.html?u=b" } });
  const res = await post({ email: "sam@example.com", consent: true, website: "", source: "site" });
  assert.equal(res.status, 502);
});

const TOKEN = "123e4567-e89b-42d3-a456-426614174000";

test("confirming with a spot: the welcome email carries the download, and the page gets the link to start it", async () => {
  const calls = fakeNetwork({ status: 200, body: { ok: true, spot: "early", welcome: { to: "sam@example.com", leave: "https://www.blinkk.app/leave.html?u=def" } } });
  const res = await post({ action: "confirm", token: TOKEN });
  const { DOWNLOAD } = await import("../lib/waitlist.mjs");
  assert.deepEqual(await res.json(), { ok: true, spot: "early", download: DOWNLOAD });
  assert.equal(calls[0].init.headers["x-blink-mailer"], "m".repeat(64));
  assert.deepEqual(JSON.parse(calls[0].init.body), { action: "confirm", token: TOKEN });
  const [sent] = JSON.parse(calls[1].init.body);
  assert.equal(sent.to, "sam@example.com");
  assert.ok(sent.subject.includes("Welcome") && sent.html.includes(DOWNLOAD));
});

test("confirming from the waitlist downloads too; a repeat click sends no second welcome; a bad code never reaches the server", async () => {
  const { DOWNLOAD } = await import("../lib/waitlist.mjs");
  let calls = fakeNetwork({ status: 200, body: { ok: true, spot: "waitlist", welcome: null } });
  assert.deepEqual(await (await post({ action: "confirm", token: TOKEN })).json(), { ok: true, spot: "waitlist", download: DOWNLOAD });
  assert.equal(calls.length, 1);
  calls = fakeNetwork({ status: 200, body: {} });
  assert.equal((await post({ action: "confirm", token: "nope" })).status, 404);
  assert.equal(calls.length, 0);
});

test("one of the first 100: the download starts at once with a welcome email, and no confirm email", async () => {
  const { DOWNLOAD } = await import("../lib/waitlist.mjs");
  const calls = fakeNetwork({ status: 200, body: { ok: true, download: true, welcome: { to: "sam@example.com", leave: "https://www.blinkk.app/leave.html?u=def" } } });
  const res = await post({ email: "sam@example.com", consent: true, early: true, feedback: true, website: "", source: "site" });
  assert.deepEqual(await res.json(), { ok: true, download: DOWNLOAD });
  assert.equal(calls.length, 2);
  const [sent] = JSON.parse(calls[1].init.body);
  assert.ok(sent.subject.includes("Welcome") && !sent.subject.includes("Confirm"));
});
