// © Pexilim
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";
import PageScripts from "@/components/PageScripts";

export const metadata = {
  title: "Confirm your email · Blink",
  description: "Confirm your email for Blink early access.",
  alternates: { canonical: "/confirm" },
  robots: { index: false },
};

export default function ConfirmPage() {
  return (
    <>
      <SiteHeader />

      <main id="main" className="doc light">
        <h1>One click and you're in.</h1>
        <p className="lede">Confirm your email. If you asked for early access and a spot is free, it's yours and Blink downloads right away.</p>
        <p><button className="btn" type="button" id="waitlist-link" data-action="confirm" data-param="t" data-done="You're on the waitlist. We'll email you as soon as we let more people in." data-done-early="You're in: one of Blink's first 100. Blink is downloading, and we've emailed you the link for your Mac." data-missing="This link is missing its code. Use the button in your email, or join again on the home page.">Confirm my email</button></p>
        <p id="waitlist-link-status" role="status" aria-live="polite"></p>
        {/* Shown once confirmed: the five quick questions, while the person is here and keen. */}
        <div className="survey-cta" id="survey-cta" hidden>
          <h2>Got one more minute?</h2>
          <p>Five quick taps decide what we build first, and you can sign up to test Blink before anyone else.</p>
          <p><a className="btn" id="survey-cta-link" href="/survey">Help shape Blink</a></p>
        </div>
    {/* Once Blink downloads (waitlist-link.js): a thank-you, never a gate. */}
    <dialog className="coffee" id="coffee-dialog" aria-labelledby="coffee-title">
      <img src="/assets/eyes-done.png" alt="" width="160" height="80" />
      <p className="coffee-title" id="coffee-title" role="heading" aria-level="2">Blink is on its way.</p>
      <p>It's free, built by one designer who loves to build. If you'd like to support the creator, a coffee keeps Blink going.</p>
      <div className="coffee-actions">
        <a className="btn" href="https://buymeacoffee.com/uxabhi" data-coffee>Buy me a coffee</a>
        <button className="btn ghost" type="button" id="coffee-close">Maybe later</button>
      </div>
      <p className="coffee-fine">Blink stays free either way.</p>
    </dialog>
      </main>

      <SiteFooter />

      <PageScripts srcs={["/js/config.js", "/js/waitlist-link.js"]} />
    </>
  );
}
