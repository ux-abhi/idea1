// © Pexilim
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";
import DocsShell from "@/components/DocsShell";

export const metadata = {
  title: "Connect your free Groq key",
  description: "Give Blink a smarter AI with your own free Groq key: what it's for, how to get one in two minutes, and what happens without it.",
  alternates: { canonical: "/docs/groq" },
};

export default function GroqPage() {
  return (
    <>
      <SiteHeader current="docs" />
      <DocsShell current="/docs/groq">
        <h1>Connect your free Groq key.</h1>
        <p className="lede">Blink's smarter AI runs on your own Groq key. Groq has a free plan, the key takes two minutes to make, and the usage is yours: we never pay for it, see its bill or sell you credits.</p>

        <h2>Why your own key</h2>
        <ul>
          <li><b>It's free.</b> Groq has a free plan, and you don't add a card to use it.</li>
          <li><b>It's yours.</b> The key is saved to your Blink account, and only your requests use it.</li>
          <li><b>It's optional.</b> Without a key, Blink uses Apple's free AI on your Mac (on Macs with Apple Intelligence).</li>
        </ul>

        <h2>Get a key</h2>
        <ol>
          <li>Open <a href="https://console.groq.com/keys" rel="noopener">console.groq.com</a> and sign in. A Google account or an email works.</li>
          <li>Go to <span className="path">API Keys</span> and click <span className="path">Create API Key</span>. Name it “Blink”.</li>
          <li>Copy the key. It starts with <code>gsk_</code>, and Groq shows it only once.</li>
          <li>Paste it in Blink: in the <span className="path">Your AI</span> step of setup, or later in <span className="path">Settings › Connections › Groq</span>. Click <span className="path">Save Key</span>.</li>
        </ol>
        <p>Blink checks the key right away. If Groq refuses it, copy it again and paste it once more.</p>

        <h2>What Blink uses it for</h2>
        <ul>
          <li><b>The notch assistant.</b> Ask “What's left today?” or “remind me to call Sam at 4pm” with <kbd>⌃⌥Space</kbd>.</li>
          <li><b>Dictation.</b> With a key you can pick Groq's Whisper in <span className="path">Settings › Shortcuts</span>: it hears Hindi, Hinglish and accents far better than the Mac.</li>
        </ul>

        <h2>Without a key</h2>
        <p>Blink still works. The notch assistant runs on Apple's on-device AI where Apple Intelligence is on, and dictation uses the Mac's own speech to text. Neither sends anything to an AI service. You can add a key any time.</p>

        <h2>Remove the key</h2>
        <p>Open <span className="path">Settings › Connections</span>, find Groq and click <span className="path">Remove</span>. Blink goes back to Apple's on-device AI. To stop the key for good, delete it in Groq's <span className="path">API Keys</span> page too.</p>

        <h2>Need help?</h2>
        <p>Write to <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>.</p>
      </DocsShell>
      <SiteFooter current="docs" />
    </>
  );
}
