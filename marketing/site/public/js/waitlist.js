// Early access and waitlist form: POSTs {email, website, source, consent, early, feedback} as JSON to
// window.BLINK_WAITLIST_URL (js/config.js). While any of the 100 early spots are left the form asks for early access,
// which needs the feedback box too; after that it's the plain waitlist. Success only after a 200 with {ok: true}.

const EMAIL = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

// What the form says, given the server's reply. body is the parsed JSON, or null.
export function waitlistResult(status, body) {
  if (status === 200 && body?.ok === true) return { ok: true };
  const said = typeof body?.error === "string" && body.error.length <= 160 ? body.error : "";
  if (status === 429) return { ok: false, text: said || "Too many tries. Wait a minute, then try again." };
  if (status === 400) return { ok: false, text: said || "Check your email address and try again." };
  return { ok: false, text: "Couldn't reach the waitlist. Try again, or email hello@blinkk.app." };
}

// The download an early-access signup starts at once: only an https link, and never for the plain waitlist.
export function downloadFor(early, url) {
  return early && typeof url === "string" && url.startsWith("https://") ? url : null;
}

// Checks before sending. Returns the field to fix and what to say, or null.
export function checkInput(email, consent, early = false, feedback = false) {
  if (!EMAIL.test(email)) return { field: "email", text: email ? "Enter an email address like you@example.com." : "Enter your email address." };
  if (!consent) return { field: "consent", text: "Tick the box so we can email you." };
  if (early && !feedback) return { field: "feedback", text: "Tick the feedback box to get early access." };
  return null;
}

const form = typeof document !== "undefined" && document.querySelector("#waitlist-form");
if (form) {
  const email = form.querySelector("#wl-email"), consent = form.querySelector("#wl-consent");
  const website = form.querySelector("#wl-website"), submit = form.querySelector("#wl-submit");
  const status = form.querySelector("#wl-status");
  const feedback = form.querySelector("#wl-feedback"), feedbackRow = form.querySelector("#wl-feedback-row");
  const sub = document.querySelector("#wl-sub"), spots = document.querySelector("#wl-spots");
  // Early access until the count says the 100 spots are gone; if the count can't load, the server still decides.
  let early = true;
  const label = () => (early ? "Get early access" : "Join the waitlist");
  const actions = window.BLINK_WAITLIST_ACTIONS_URL;
  if (actions) {
    fetch(actions, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify({ action: "spots" }),
                     signal: AbortSignal.timeout(8000) })
      .then((res) => res.json())
      .then((body) => {
        if (!body?.ok || typeof body.left !== "number") return;
        if (body.left > 0) { spots.textContent = `${body.left} of 100 spots left`; return; }
        early = false;
        sub.textContent = sub.dataset.full;
        feedbackRow.hidden = true;
        if (form.getAttribute("aria-busy") !== "true") submit.textContent = label();
      })
      .catch(() => {});
  }

  const say = (text, kind) => {
    status.textContent = text;
    status.className = `wl-status ${kind}`;
  };
  const busy = (on) => {
    for (const el of [email, consent, submit]) el.disabled = on;
    submit.textContent = on ? "Sending…" : label();
    form.setAttribute("aria-busy", String(on));
  };
  for (const el of [email, consent, feedback]) el.addEventListener("input", () => el.removeAttribute("aria-invalid"));

  form.addEventListener("submit", async (e) => {
    e.preventDefault();
    if (form.getAttribute("aria-busy") === "true") return;
    const url = window.BLINK_WAITLIST_URL;
    if (!url) {
      status.innerHTML = 'The waitlist opens soon — email <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>';
      status.className = "wl-status";
      return;
    }
    const address = email.value.trim();
    const problem = checkInput(address, consent.checked, early, feedback.checked);
    if (problem) {
      const field = { email, consent, feedback }[problem.field];
      field.setAttribute("aria-invalid", "true");
      say(problem.text, "error");
      field.focus();
      return;
    }

    busy(true);
    say("Sending…", "");
    let result;
    try {
      const res = await fetch(url, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ email: address, website: website.value, source: "site", consent: true, early, feedback: early && feedback.checked }),
        signal: AbortSignal.timeout(15000),
      });
      const body = await res.json().catch(() => null);
      result = waitlistResult(res.status, body);
    } catch {
      result = waitlistResult(0, null); // offline, blocked or timed out
    }
    busy(false);

    if (result.ok) {
      form.classList.add("done");
      const dl = downloadFor(early, window.BLINK_DOWNLOAD_URL);
      if (dl) {
        // The browser keeps this page and saves the file (the server sends it as an attachment).
        const a = Object.assign(document.createElement("a"), { href: dl, download: "" });
        document.body.append(a);
        a.click();
        a.remove();
        status.className = "wl-status ok";
        status.replaceChildren(`Your download has started. Then confirm ${address} to keep your spot. Didn't start? `,
          Object.assign(document.createElement("a"), { href: dl, textContent: "Download Blink for Users" }), ".");
        const coffee = document.querySelector("#coffee-dialog");
        if (coffee?.showModal) setTimeout(() => coffee.showModal(), 1200); // once the download bar is showing
      } else {
        say(`Almost there. Check ${address} and confirm your email${early ? " to claim your spot" : ""}.`, "ok");
      }
      status.tabIndex = -1;
      status.focus(); // the button it replaced is gone
    } else {
      say(result.text, "error");
    }
  });
}

// The thank-you after a download: closes on its button, Esc, or a click outside the card.
const coffee = typeof document !== "undefined" && document.querySelector("#coffee-dialog");
if (coffee) {
  coffee.querySelector("#coffee-close")?.addEventListener("click", () => coffee.close());
  coffee.addEventListener("click", (e) => { if (e.target === coffee) coffee.close(); });
}
