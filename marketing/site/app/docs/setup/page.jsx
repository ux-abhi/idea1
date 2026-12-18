// © Pexilim
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";
import DocsShell from "@/components/DocsShell";

export const metadata = {
  title: "Set up Blink",
  description: "How to set up Blink, the free notch app for Mac, from the first launch: sign in, your calendars, an optional free AI key, your shortcuts, and the first things to try.",
  alternates: { canonical: "/docs/setup" },
};

// Screenshots are Blink for Users' real setup screens with sample data (the Debug build's -BlinkSample launch
// argument, plus the user.onboarding.* flags to pick the step). Retake them when a screen changes.
function Shot({ n, name, width, height, alt }) {
  return (
    <figure className="shot">
      <img src={`/assets/docs/setup-${n}-${name}.png`} alt={alt} width={width} height={height} loading={n > 1 ? "lazy" : undefined} />
    </figure>
  );
}

export default function SetupPage() {
  return (
    <>
      <SiteHeader current="docs" />
      <DocsShell current="/docs/setup">
        <h1>Set up Blink.</h1>
        <p className="lede">From the first launch to your day in the notch. It takes about two minutes.</p>

        <h2>Before you start</h2>
        <ul>
          <li>A MacBook with a notch, on macOS 26 or later.</li>
          <li>Blink in your Applications folder. Not there yet? Follow the <a href="/install">install guide</a> first.</li>
        </ul>

        <h2>1. Welcome</h2>
        <p>Open Blink. A pair of eyes says hello. Click <span className="path">Get Started</span>.</p>
        <Shot n={1} name="welcome" width={480} height={300} alt="Blink's welcome screen: the Blink eyes, “Hi, I'm Blink”, three short promises and a Get Started button." />

        <h2>2. Sign in</h2>
        <p>Click <span className="path">Continue with Apple</span>. Blink gets only your email, and Apple lets you hide it. The account tells us someone uses Blink and holds nothing else: your notes, to-dos and habits stay on your Mac.</p>

        <h2>3. Your calendars</h2>
        <p>Click <span className="path">Allow</span> next to Apple Calendar, and macOS asks about your calendars and reminders. Use Google Calendar? Click <span className="path">Connect</span>: Google opens in your browser and Blink asks only for your calendar. With Google connected, <code>/meet</code> books Google Meet calls. Blink brings up each meeting in the notch 10 minutes before it starts.</p>
        <Shot n={3} name="calendar" width={600} height={375} alt="The Your calendars step with Allow for Apple Calendar and Connect for Google Calendar." />

        <h2>4. Your AI</h2>
        <p>Optional. Paste a free Groq key for stronger answers and dictation, then click <span className="path">Save Key</span>. The <a href="/docs/groq">Groq guide</a> shows how to get one in two minutes. Or click <span className="path">Skip for now</span>: Blink then uses Apple's model on your Mac.</p>
        <Shot n={4} name="ai" width={600} height={375} alt="The Your AI step with a field for a Groq key, Save Key and Skip for now." />

        <h2>5. Your shortcuts</h2>
        <p>Four keys work from any app. Click <span className="path">Continue</span>; you can change them later in <span className="path">Settings › Shortcuts</span>.</p>
        <Shot n={5} name="shortcuts" width={600} height={375} alt="The Your shortcuts step: ⌃⌥Space to ask, ⌃⌥V for Pocket, ⌃⌥K to find, ⌃⌥D to dictate." />

        <h2>6. You're all set</h2>
        <p>Click <span className="path">Continue</span>. Blink now lives in the notch and opens by itself when you log in.</p>
        <Shot n={6} name="done" width={600} height={375} alt="“You're all set” with happy Blink eyes and a Continue button." />

        <h2>Find your way around the notch</h2>
        <p>Move the pointer onto the notch to peek at your next meeting; click it to open. Click anywhere outside to close it again. The open notch has six tabs:</p>
        <ul>
          <li><b>Today:</b> your meetings and widgets, such as weather, music and your next reminder.</li>
          <li><b>To-do:</b> your to-dos, saved in Apple Reminders.</li>
          <li><b>Notes:</b> quick notes, saved in Apple Notes in a folder called Blink.</li>
          <li><b>Habits:</b> tick off each day, or mark a day skipped or missed.</li>
          <li><b>Timer:</b> type minutes or start a 25-minute focus round.</li>
          <li><b>Pocket:</b> everything you copied, and files you drop on the notch.</li>
        </ul>

        <h2>First things to try</h2>
        <ul>
          <li>Type in the notch's bar: <code>/remind call Sam at 4pm</code>, <code>/task pay rent friday</code>, <code>/note</code>, <code>/timer 10</code> or <code>/meet</code>.</li>
          <li><kbd>⌃⌥Space</kbd> asks Blink anything: “What's left today?”</li>
          <li><kbd>⌃⌥D</kbd> dictates into any app: speak, then press it again to type it where your cursor is.</li>
          <li><kbd>⌃⌥V</kbd> opens Pocket, and <kbd>⌃⌥K</kbd> finds any note, task or reminder.</li>
        </ul>
        <p>Every key is on the <a href="/shortcuts">keyboard shortcuts</a> page.</p>

        <h2>Make it yours</h2>
        <p>Hover the open notch and click the gear for Settings.</p>
        <ul>
          <li><b>Customize:</b> the eyes' style, the notch, and which widgets show on Today.</li>
          <li><b>Calendar:</b> connect or disconnect Google.</li>
          <li><b>AI:</b> add or remove your Groq key.</li>
          <li><b>General:</b> open at login and sounds.</li>
          <li><b>Account:</b> your sign-in, the version, and automatic updates.</li>
        </ul>

        <h2>If something goes wrong</h2>
        <ul>
          <li><b>No meetings or reminders show:</b> allow Blink in System Settings › Privacy &amp; Security › Calendars and Reminders.</li>
          <li><b>Dictation doesn't type:</b> allow Blink in System Settings › Privacy &amp; Security › Accessibility and Microphone.</li>
          <li><b>Weather says it isn't available:</b> allow Blink in System Settings › Privacy &amp; Security › Location Services.</li>
          <li><b>The notch doesn't open:</b> Blink needs a MacBook with a notch. Check that Blink is running: its eyes sit in the notch.</li>
        </ul>

        <h2>Need help?</h2>
        <p>Write to <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>.</p>
      </DocsShell>
      <SiteFooter current="docs" />
    </>
  );
}
