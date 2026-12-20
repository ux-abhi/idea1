// © Pexilim
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";
import DocsShell from "@/components/DocsShell";

export const metadata = {
  title: "Install Blink, the free notch app for Mac",
  description: "How to download, install and set up Blink, the free notch assistant for Mac.",
  alternates: { canonical: "/install" },
};

export default function InstallPage() {
  return (
    <>
      <SiteHeader current="docs" />

      <DocsShell current="/install">
        <h1>Install Blink.</h1>
        <p className="lede">Free, for MacBooks with a notch running macOS 26. It takes about two minutes.</p>

        <div className="note" id="waitlist-note">
          <p><strong>Get it from the early-access form.</strong> Add your email on the home page, then confirm it from the email we send: Blink downloads as soon as you do, and the email keeps the link.</p>
          <div className="cta-row"><a className="btn" href="/#waitlist">Get early access</a></div>
        </div>

        <h2>Install</h2>
        <ol className="steps-doc">
          <li><b>Download.</b>Blink.dmg lands in your Downloads folder.</li>
          <li><b>Drag it into Applications.</b>Open the file and drag Blink onto the Applications folder. Then eject the disk image.</li>
          <li><b>Open it.</b>Double-click Blink in Applications. It's notarized by Apple, so macOS opens it after one “downloaded from the internet” question.</li>
        </ol>

        <h2>Set up</h2>
        <p>Blink opens with a short setup. You need no code and no terminal.</p>
        <ol className="steps-doc">
          <li><b>Sign in.</b>Sign in with Apple. Blink only learns your email; your notes, tasks and habits stay on your Mac.</li>
          <li><b>Calendar.</b>Allow Calendar access so your next meeting shows in the notch. Google Calendar can be added in <span className="path">Settings › Calendar</span>.</li>
          <li><b>AI.</b>Optional. Paste a free Groq key for faster answers and better dictation, or skip it and Blink uses Apple's model on your Mac.</li>
        </ol>
        <p>Then click the eyes in your notch, or press <kbd>⌃⌥Space</kbd> to ask Blink anything and <kbd>⌃⌥V</kbd> for Pocket.</p>

        <h2>Verify the download</h2>
        <p>To check that your copy is exactly the one we published, open Terminal and run:</p>
        <p><code>shasum -a 256 ~/Downloads/Blink-for-Users.dmg</code></p>
        <p>The result should match this line:</p>
        <p><code id="dmg-sha">5b37972b87a7bc8a91403e49521f0725f9c9e53ec4b0c6c388292a7ee8cc23a6</code></p>

        <h2>Remove Blink</h2>
        <p>Quit Blink and move it from Applications to the Trash. Your to-dos and notes stay in Apple Reminders and Notes.</p>

        <h2>Need help?</h2>
        <p>Write to <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>.</p>
      </DocsShell>

      <SiteFooter current="install" />
    </>
  );
}
