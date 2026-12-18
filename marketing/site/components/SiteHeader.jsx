// © Pexilim

// The menu bar with a notch, like the Mac's. On the home page the welcome screen shrinks into it and main.js moves the
// eyes; elsewhere they just blink (css-blink).
export default function SiteHeader({ home = false, current }) {
  return (
    <header className="site-head">
      <div className="inner">
        <a className="brand" href="/" aria-label="Blink home">Blink</a>
        <nav aria-label="Main">
          <a href="/#features">Features</a>
          <a href="/privacy" aria-current={current === "privacy" ? "page" : undefined}>Privacy</a>
          <a href="/#faq">FAQ</a>
          <a href="/docs" aria-current={current === "docs" ? "page" : undefined}>Docs</a>
        </nav>
        <a className="head-coffee" href="https://buymeacoffee.com/uxabhi" target="_blank" rel="noopener" aria-label="Buy me a coffee" title="Buy me a coffee">
          <span aria-hidden="true">☕</span>
        </a>
        <a className="btn small" href="/#waitlist" aria-label="Get early access"><span>Get<span className="wide"> early access</span></span></a>
      </div>
      <span className="head-notch" aria-hidden="true">
        <span className="eyes-look"><img className={home ? undefined : "css-blink"} src="/assets/eyes-idle.png" alt="" width="320" height="160" /></span>
      </span>
    </header>
  );
}
