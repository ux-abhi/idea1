// © Pexilim
// The Support Blink thank-you once Blink starts downloading (coffee.js opens it): a card, never a gate.
export default function SupportCard() {
  return (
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
  );
}
