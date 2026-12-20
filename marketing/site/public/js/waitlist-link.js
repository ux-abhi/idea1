// © Pexilim
// The confirm and leave pages: only a click on the button calls the waitlist (mail scanners open links, they don't click).
(() => {
  const button = document.getElementById("waitlist-link");
  const status = document.getElementById("waitlist-link-status");
  if (!button || !status) return;
  const token = new URLSearchParams(location.search).get(button.dataset.param);
  if (!token) { status.textContent = button.dataset.missing; button.hidden = true; return; }
  button.addEventListener("click", async () => {
    // Confirm goes through the site's own function (it sends the welcome email); leave goes to the waitlist directly.
    const url = button.dataset.action === "confirm" ? "/api/waitlist" : window.BLINK_WAITLIST_ACTIONS_URL;
    if (!url) { status.textContent = "Please email hello@blinkk.app."; return; }
    button.disabled = true;
    status.textContent = "One moment…";
    try {
      const res = await fetch(url, { method: "POST", headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ action: button.dataset.action, token }) });
      const body = await res.json().catch(() => ({}));
      if (res.ok && body.ok) {
        status.textContent = body.spot === "early" && button.dataset.doneEarly ? button.dataset.doneEarly : button.dataset.done;
        button.hidden = true;
        // A spot: Blink downloads now (the server sends it as an attachment, so this page stays).
        if (body.spot === "early" && typeof body.download === "string" && body.download.startsWith("https://")) {
          const a = Object.assign(document.createElement("a"), { href: body.download, download: "" });
          document.body.append(a);
          a.click();
          a.remove();
          status.append(" Didn't start? ", Object.assign(document.createElement("a"), { href: body.download, textContent: "Download Blink" }), ".");
          const coffee = document.querySelector("#coffee-dialog");
          if (coffee?.showModal) {
            coffee.querySelector("#coffee-close")?.addEventListener("click", () => coffee.close());
            coffee.addEventListener("click", (e) => { if (e.target === coffee) coffee.close(); });
            setTimeout(() => coffee.showModal(), 1200); // once the download bar is showing
          }
        }
        // Confirmed: offer the five quick questions, with the same code (it proves who's answering).
        const cta = document.getElementById("survey-cta");
        if (cta && button.dataset.action === "confirm") {
          document.getElementById("survey-cta-link").href = `/survey?t=${encodeURIComponent(token)}`;
          cta.hidden = false;
        }
        return;
      }
      status.textContent = body.error || "That didn't work. Try again in a minute.";
    } catch {
      status.textContent = "Can't reach Blink's server. Check your connection and try again.";
    }
    button.disabled = false;
  });
})();
