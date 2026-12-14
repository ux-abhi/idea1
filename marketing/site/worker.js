// © Pexilim
// The site as OpenNext builds it, plus the daily follow-up email.
import site from "./.open-next/worker.js";

export default {
  fetch: site.fetch,
  async scheduled(_event, env, ctx) {
    const request = new Request("https://www.blinkk.app/api/followup", { headers: { authorization: `Bearer ${env.CRON_SECRET}` } });
    // Throw on a bad answer so the run shows as failed in Cloudflare's logs.
    ctx.waitUntil(site.fetch(request, env, ctx).then((res) => { if (!res.ok) throw new Error(`followup answered ${res.status}`); }));
  },
};
