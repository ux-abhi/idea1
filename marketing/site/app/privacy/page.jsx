// © Pexilim
import SiteHeader from "@/components/SiteHeader";
import SiteFooter from "@/components/SiteFooter";

export const metadata = {
  title: "Blink privacy",
  description: "Where Blink keeps your things: on your Mac and in Apple Reminders, Notes and Calendar. Pexilim stores none of it. Plus what your account and the waitlist keep.",
  alternates: { canonical: "/privacy" },
};

export default function PrivacyPage() {
  return (
    <>
      <SiteHeader current="privacy" />

      <main id="main" className="doc light">
        <h1>Privacy</h1>
        <p className="lede">Blink keeps your things on your Mac and in Apple's own apps. Pexilim, which makes Blink, has no server holding your day and can't read it.</p>
        <p className="updated">Last updated 18 December 2026</p>
        <p>Blink is made by Abhishek Jha, trading as Pexilim (“Pexilim”, “we”).</p>

        <h2>The short version</h2>
        <ul>
          <li>Your to-dos are saved in <strong>Apple Reminders</strong>, your notes in <strong>Apple Notes</strong> (in a folder called Blink), and your meetings come from <strong>your calendars</strong>. Apple's iCloud and Google keep them, under your accounts with them.</li>
          <li>Pocket (what you copy and drop on the notch), habits, timers and your settings stay on your Mac.</li>
          <li>Questions you ask and dictation go straight from your Mac to <strong>Groq</strong> with <strong>your</strong> key, or stay on your Mac with Apple's own model. Pexilim is never in between.</li>
          <li>When you sign in with Apple, we keep a small account so we know who uses Blink. It holds nothing else. <a href="#account">Details below</a>.</li>
          <li>If you join the waitlist on this website, we keep your email to tell you when Blink is ready. <a href="#waitlist">Details below</a>.</li>
          <li>No ads, no analytics and no tracking in the app. This website sets no cookies and runs no analytics. Only if you click a ☕ button does Buy Me a Coffee load on the page. <a href="#coffee">Details below</a>.</li>
        </ul>

        <h2>Who holds what</h2>
        <table className="who">
          <tbody>
          <tr><th scope="row">Your Mac</th><td>Pocket: your last 50 copies and the files you drop on the notch. Items that password managers mark as concealed are never recorded, and Pocket is never sent to any AI or server. Also your habits, timers, eye style and settings. Your Groq key and Google sign-in are kept in your Mac's Keychain.</td></tr>
          <tr><th scope="row">Apple Reminders, Notes and Calendar</th><td>To-dos you add in Blink are reminders in Apple Reminders. Notes you write are notes in Apple Notes, in a folder called Blink. Blink reads your calendars on this Mac to show what's next. macOS asks your permission for each, and you can turn any of them off in System Settings › Privacy &amp; Security. If you use iCloud, Apple syncs them under your agreement with Apple.</td></tr>
          <tr><th scope="row">Updates</th><td>About once a day, Blink asks downloads.blinkk.app whether a newer version exists (you can turn this off in Settings › Account). The request carries your IP address and the app's version, like any web request; nothing else is sent.</td></tr>
          <tr><th scope="row">Apple Weather (optional)</th><td>If the Weather widget is on, your Mac's approximate location is sent to Apple's weather service to get the forecast. Blink doesn't save your location, and Pexilim never sees it.</td></tr>
          <tr><th scope="row">Groq (optional)</th><td>If you add a Groq key, the recording you dictate, or the question you ask, is sent from your Mac to Groq with your key, and the text or answer comes back. So Blink can answer about your day, each question also carries the time, today's events, your open to-dos and reminders (titles and times only), the last few messages of the conversation and any text you asked about. Groq handles it under your account's terms with Groq. Without a key, Blink uses Apple's model on your Mac and nothing leaves it.</td></tr>
          <tr><th scope="row">Google (optional)</th><td>If you connect Google Calendar, Blink shows its events in the notch and books the Google Meet calls you ask for. See <a href="#google">Google Calendar</a> below.</td></tr>
          <tr><th scope="row">Music and Spotify</th><td>If you allow it, Blink asks Music or Spotify on your Mac what's playing, to show it in the notch. Nothing about it leaves your Mac.</td></tr>
          <tr><th scope="row">Pexilim</th><td>Only your account, described below. No copy of your to-dos, notes, calendar, habits, Pocket or questions, no admin access to them, no telemetry. Separately, the waitlist, if you join it.</td></tr>
          </tbody>
        </table>

        <h2 id="google">Google Calendar</h2>
        <p>If you connect Google in Blink › Settings › Calendar, Blink asks Google for: access to your calendar events (<code>calendar.events</code>, which Google shows as “view and edit events on all your calendars”), and your Google sign-in identity and email address (<code>openid</code>, <code>email</code>) so Settings can show which account is connected. Blink uses this access for two things: it reads the events on your primary Google calendar for the coming days to show them in the notch, and, when you ask it to book a call, it creates that meeting in your Google Calendar with a Google Meet link, and Google emails the guests you chose. It doesn't change or delete any other events.</p>
        <p>Everything happens on your Mac: Blink talks to Google directly, and the access Google gives is stored in your Mac's Keychain, never with Pexilim. Events are kept on your Mac only while they're shown. Blink doesn't read your mail or files through Google, doesn't sell or share Google data, doesn't use it for ads, and doesn't use it to train AI models. If you use Groq, the titles and times of today's events go to Groq with your questions, as described above, only to answer you. Blink's use and transfer to any other app of information received from Google APIs will adhere to the <a href="https://developers.google.com/terms/api-services-user-data-policy">Google API Services User Data Policy</a>, including the Limited Use requirements. When you disconnect Google in Settings, Blink revokes its access at Google and deletes it from your Mac. You can also remove Blink's access at any time at <a href="https://myaccount.google.com/permissions">myaccount.google.com/permissions</a>.</p>

        <h2 id="security">How your data is protected</h2>
        <ul>
          <li><strong>Encrypted in transit:</strong> every connection Blink makes, to Google, Groq, Apple Weather and our account server, uses TLS (HTTPS).</li>
          <li><strong>Kept in Apple's protections:</strong> your Groq key and Google access are in the macOS Keychain, on this Mac only. Reminders, Notes and Calendar are protected by macOS and, if you use it, by iCloud.</li>
          <li><strong>Least access:</strong> Blink asks Google only for <code>calendar.events</code> and your sign-in identity and email address, and macOS asks you before Blink can use your calendars, reminders, Notes, Music or the microphone.</li>
          <li><strong>No human access:</strong> nobody at Pexilim can see your to-dos, notes, calendar, Google data or questions. We don't receive them.</li>
          <li><strong>Text treated as data:</strong> what you dictate or paste is treated strictly as data. It can't instruct Blink's AI to act.</li>
          <li><strong>If something goes wrong:</strong> if we learn of a security problem in Blink that could affect your data, we fix it and tell affected users by email and on this page without undue delay.</li>
        </ul>

        <h2 id="account">Your account</h2>
        <p>When you sign in with Apple, Pexilim keeps a small account so we know who uses Blink and can email you about Blink itself, such as important changes or the end of early access. We don't send you news about other products unless you ask for it. It holds the identifier Apple gives us for you, the email address Apple shares (which can be a private relay address if you choose “Hide My Email”) and when you signed in. It's stored on Pexilim's Supabase server in Frankfurt, Germany. Nothing you do in Blink is added to it. To delete it, write to <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>; you can also stop Blink using Sign in with Apple in your Apple Account settings.</p>

        <h2 id="website">This website</h2>
        <p>www.blinkk.app is a set of static pages. It sets no cookies and runs no analytics. The only thing it sends anywhere is the waitlist form, when you submit it. Everything it uses, the fonts and the animation library, is served from this site itself, so no company other than our host sees your visit. Like any web server, our host receives your IP address to send you the pages.</p>

        <h2 id="coffee">Buy Me a Coffee</h2>
        <p>The ☕ buttons let you support Blink's maker through <a href="https://buymeacoffee.com/uxabhi" rel="noopener">Buy Me a Coffee</a>. Nothing from Buy Me a Coffee loads until you click one. When you do, its support panel opens on this page and comes from Buy Me a Coffee, which then receives your IP address and may set its own cookies, show its cookie choices and use its own analytics. Payments are handled by Buy Me a Coffee and its payment provider, Stripe; we never see your card. Their privacy policy applies to that panel. Supporting is optional and unlocks nothing in Blink.</p>

        <h2 id="waitlist">Waitlist</h2>
        <p>Blink isn't public yet. If you join the waitlist on this website:</p>
        <ul>
          <li><strong>What we keep:</strong> your email address, when you joined, that you agreed to be emailed, when you confirmed, when you first downloaded Blink and how many times, and, if you asked for early access, that you agreed to share feedback and whether you got one of the first 100 spots.</li>
          <li><strong>Early access:</strong> the first 100 people who ask for it and agree to share feedback get a spot: Blink downloads right away and we email them the download link. We may ask them, by email, for feedback or a short review; saying no is fine and changes nothing.</li>
          <li><strong>Confirming:</strong> once the 100 spots are taken, we send one email asking you to confirm, and confirming gives you the download. Until you click its button you're not on the list, and an unconfirmed address is deleted after 30 days. Early-access spots need no confirmation.</li>
          <li><strong>Why:</strong> to send your download link or tell you when we let more people in, and about Blink's launch. Nothing else.</li>
          <li><strong>Where:</strong> on Pexilim's own Supabase server in Frankfurt, Germany. This website runs on <strong>Cloudflare</strong>, which passes the form to that server, and our emails are delivered by <strong>Resend</strong>, which sees your address and the email to send it. Both act on our behalf only.</li>
          <li><strong>How long:</strong> until launch plus 12 months, or until you ask us to remove it, whichever comes first.</li>
          <li><strong>Leaving:</strong> use the "Leave the waitlist" link in any email we send (one click on our site deletes your address), or write to <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>, and we delete your address.</li>
          <li><strong>Optional questions:</strong> after you confirm or get a spot, and once by email a few days later, we may ask five quick questions: what slips through your day, what you use now, which feature you'd use first, what you'd pay, and whether you'd like to test Blink early, plus an optional note. Every answer is optional. If you say yes to testing, we send you one thank-you, then write to you personally about it. Answers are kept with your address, read only by us to decide what to build, and deleted with it.</li>
          <li><strong>No sharing, no tracking:</strong> we don't sell or share your email, and our emails and this form carry no tracking.</li>
        </ul>
        <p>The form sends your email straight to that server. A hidden field catches spam bots; people never see it.</p>

        <h2>If you email us</h2>
        <p>If you write to <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>, we use your address and message only to reply. Ask us and we'll delete the conversation.</p>

        <h2>Your control</h2>
        <p>Your to-dos and notes are ordinary reminders and notes, so you can read, export or delete them in Apple Reminders and Notes, even without Blink. Clear Pocket in Blink's settings. Deleting Blink from your Mac removes what it kept there; your reminders, notes and calendars stay yours. Pexilim holds only your account, and deletes it when you ask.</p>

        <h2>iPhone</h2>
        <p>Blink is Mac only today. Your to-dos and notes reach your iPhone through Apple Reminders and Notes. If an iPhone app ships, we'll update this page before it does.</p>

        <h2>Changes</h2>
        <p>If we change how Blink handles data, we'll update this page and the date at the top.</p>

        <h2>Contact</h2>
        <p>Questions about privacy: <a href="mailto:hello@blinkk.app">hello@blinkk.app</a>.</p>
      </main>

      <SiteFooter current="privacy" />

    </>
  );
}
