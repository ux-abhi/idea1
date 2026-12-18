// © Pexilim
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";

export const metadata = {
  title: "Page not found · Blink",
  robots: { index: false },
};

// Any address the site doesn't have: Blink's notch, looking around for it.
export default function NotFound() {
  return (
    <>
      <SiteHeader />
      <main id="main" className="lost light">
        <div className="lost-notch" aria-hidden="true">
          <span className="lost-eyes"><img src="/assets/eyes-idle.png" alt="" width="320" height="160" /></span>
        </div>
        <p className="lost-code">404</p>
        <h1>We couldn't find that page.</h1>
        <p className="lede">The link may be old, or the address has a typo. Blink looked left and right, and it isn't here.</p>
        <div className="cta-row">
          <a className="btn" href="/">Go to the home page</a>
          <a className="btn ghost" href="/#waitlist">Get early access</a>
        </div>
        <nav className="lost-links" aria-label="Popular pages">
          <a href="/install">Install guide</a>
          <a href="/docs">Docs</a>
          <a href="/shortcuts">Keyboard shortcuts</a>
          <a href="/privacy">Privacy</a>
        </nav>
      </main>
      <SiteFooter />
    </>
  );
}
