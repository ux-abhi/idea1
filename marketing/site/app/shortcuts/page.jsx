// © Pexilim
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";
import DocsShell from "@/components/DocsShell";
// The same list the app shows in Help › Keyboard Shortcuts (design/shortcuts.json; tests/shortcuts.test.mjs keeps this copy equal).
import shortcuts from "@/lib/shortcuts.json";

export const metadata = {
  title: "Blink keyboard shortcuts for the Mac notch",
  description: "Every keyboard shortcut in Blink, the free notch app for Mac: from any app, in the notch, and the commands you can type.",
  alternates: { canonical: "/shortcuts" },
};

// Blink for Users has no main window, so the page shows only the groups it has, in its own words for Pocket and find.
// shortcut: filters the shared list by group name, upgrade when the app keeps a separate list for Blink for Users.
const GROUPS = ["Anywhere on your Mac", "In the notch", "Type instead of clicking"];
const WORDS = { "Clipboard history": "Open Pocket: everything you copied or dropped", "Search everything, in the notch": "Find any note, task or reminder" };
const shown = shortcuts.groups.filter((g) => GROUPS.includes(g.name));

export default function ShortcutsPage() {
  return (
    <>
      <SiteHeader current="docs" />
      <DocsShell current="/shortcuts">
        <h1>Keyboard shortcuts</h1>
        <p className="lede">Blink is one key away from any app. Change any of these keys in <span className="path">Settings › Shortcuts</span>.</p>
        {shown.map((group) => (
          <div key={group.name}>
            <h2>{group.name}</h2>
            <dl className="shortcut-list">
              {group.items.map((item) => (
                <div key={item.keys + item.what}>
                  <dt><kbd>{item.keys}</kbd></dt>
                  <dd>{WORDS[item.what] ?? item.what}</dd>
                </div>
              ))}
            </dl>
          </div>
        ))}
      </DocsShell>
      <SiteFooter current="shortcuts" />
    </>
  );
}
