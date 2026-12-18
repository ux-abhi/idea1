// © Pexilim
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";

export const metadata = {
  title: "Blink terms",
  description: "The terms for using Blink, the notch assistant for Mac by Pexilim.",
  alternates: { canonical: "/terms" },
};

export default function TermsPage() {
  return (
    <>
      <SiteHeader />

      <main id="main" className="doc light">
        <h1>Terms</h1>
        <p className="lede">The rules for using Blink, in plain words.</p>
        <p className="updated">Last updated 18 December 2026</p>

        <h2>Using Blink</h2>
        <p>Blink is made by Abhishek Jha, trading as Pexilim (“Pexilim”). You may use Blink on your own Macs, for yourself or your work. Blink stays Pexilim's software: please don't copy, sell or redistribute it, or pass off changed versions as Blink.</p>

        <h2>Trial and licence</h2>
        <p>You can try every feature free for 7 days after you sign in with Apple, with no card. To keep using Blink after that, you buy a yearly plan or a lifetime licence. Prices and the terms of each are shown before you buy. People with early access may get other terms, which we tell them by email.</p>

        <h2>Your accounts and costs</h2>
        <p>Blink works with services you choose yourself: Apple's Reminders, Notes and Calendar, and, if you add them, Groq and Google Calendar. Those accounts, their terms and any charges are between you and each provider.</p>

        <h2>Your data</h2>
        <p>Your to-dos and notes are kept in Apple Reminders and Notes, and the rest on your Mac, so you're responsible for keeping them backed up, for example with iCloud or Time Machine. See the <a href="/privacy">privacy policy</a> for where everything is kept.</p>

        <h2>AI can be wrong</h2>
        <p>Blink uses AI to answer questions and to turn speech into text, and AI makes mistakes. Read what it writes before you send or rely on it. You're responsible for what you do with it.</p>

        <h2>Fair use</h2>
        <p>Don't use Blink to break the law, get into accounts that aren't yours, or break the terms of the services you connect.</p>

        <h2>Provided as is</h2>
        <p>Blink is provided “as is”, without any warranty. It may have bugs, and features may change. As far as the law allows, Pexilim isn't liable for losses that come from using Blink, including lost data, missed reminders or charges from services you connect. Nothing here limits rights you have by law that can't be limited.</p>

        <h2>Updates and ending</h2>
        <p>We may update Blink and these terms. If the terms change, we'll update this page and the date at the top. You can stop using Blink at any time by deleting it; your reminders, notes and calendars stay yours.</p>

        <h2>Contact</h2>
        <p><a href="mailto:hello@blinkk.app">hello@blinkk.app</a></p>
      </main>

      <SiteFooter current="terms" />

    </>
  );
}
