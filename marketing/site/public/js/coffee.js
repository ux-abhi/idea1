// Buy Me a Coffee, loaded only on a click: nothing comes from them until someone presses a ☕ button (the floating one,
// the header's or the download thank-you's). Then their widget loads and its panel opens on this page; their own
// floating button takes the place of ours. Without JavaScript the buttons are plain links to the coffee page.
const BMC = {
  src: "https://cdnjs.buymeacoffee.com/1.0.0/widget.prod.min.js",
  data: { name: "BMC-Widget", cfasync: "false", id: "uxabhi", description: "Support me on Buy me a coffee!", message: "",
          color: "#5F7FFF", position: "Right", x_margin: "18", y_margin: "18" },
};
let loading = null;

function load() {
  loading ??= new Promise((resolve, reject) => {
    const s = document.createElement("script");
    s.src = BMC.src;
    for (const [k, v] of Object.entries(BMC.data)) s.dataset[k] = v;
    // The widget sets itself up on window's DOMContentLoaded, which has long passed. Catch that one listener while its
    // script runs and call it directly: firing the event again would re-run this site's own scripts and blank the page.
    const add = window.addEventListener, setups = [];
    window.addEventListener = function (type, fn, ...rest) {
      if (type === "DOMContentLoaded") { setups.push(fn); return; }
      return add.call(this, type, fn, ...rest);
    };
    const restore = () => { window.addEventListener = add; };
    s.onload = () => {
      restore();
      for (const fn of setups) fn.call(window, new Event("DOMContentLoaded"));
      resolve();
    };
    s.onerror = () => { restore(); loading = null; reject(new Error("Buy Me a Coffee didn't load")); };
    document.body.append(s);
  });
  return loading;
}

async function open(fallback) {
  try {
    await load();
    for (let i = 0; i < 40; i++) { // its button appears a moment after the script runs
      const btn = document.querySelector("#bmc-wbtn");
      if (btn) { document.querySelector("#coffee-fab")?.remove(); btn.click(); return; }
      await new Promise((r) => setTimeout(r, 100));
    }
    throw new Error("no widget");
  } catch {
    window.open(fallback, "_blank", "noopener"); // blocked or offline: the coffee page itself
  }
}

for (const el of document.querySelectorAll("[data-coffee]")) {
  el.addEventListener("click", (e) => {
    e.preventDefault();
    document.querySelector("#coffee-dialog")?.close();
    open(el.getAttribute("href") || "https://buymeacoffee.com/uxabhi");
  });
}

// The thank-you once Blink starts downloading (waitlist.js, waitlist-link.js): a card, never a gate. Closes on its
// button, Esc, or a click outside it.
document.addEventListener("blink:downloaded", () => {
  const card = document.querySelector("#coffee-dialog");
  if (!card?.showModal) return;
  card.querySelector("#coffee-close")?.addEventListener("click", () => card.close());
  card.addEventListener("click", (e) => { if (e.target === card) card.close(); });
  setTimeout(() => card.showModal(), 1200); // once the browser's download bar is showing
});
