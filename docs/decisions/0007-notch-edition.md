# ADR-0007: Blink for users is a notch-only app with no server

- Status: accepted
- Date: 2026-12-18
- Replaces, for the user app: ADR-0006 §5 (Blink Cloud, Sign in with Apple, Pro subscription). The owner's own Blink keeps everything as it is.

## Context
The owner wants to make Blink once and sell it, with no bill that grows with every user. Blink Cloud (a shared Supabase
project) costs money per user for as long as they use it, needs a 6-month Apple secret, and holds people's data. The
owner also wants a simpler product: Blink in the notch, customised there, without a big main window. The first 100
early-access users are to get it as soon as possible.

## Decision
1. **Two apps from one project.** "Blink" (the owner's, unchanged) and "Blink for users" (the notch edition). They share
   BlinkKit and the notch code; the edition is a build setting, so nothing in the owner's app changes.
2. **The notch is the app.** No main window. The open notch gets a new look with tabs (Today, To-do, Notes, Habits,
   Timer, Pocket; *amended 2026-12-18:* Tasks and Reminders merged into To-do, saved as Apple Reminders, with today's
   calendar events on top), each with its own add, and the settings gear. The typing bar (Task, Remind, Note, Timer, Meet, Ask)
   and the small pop when an event comes stay as they are. Dictation into any app and Meet booking stay too.
3. **One dashboard.** Hovering Blink shows a gear that opens a single window: customise the notch (and the Dock, later),
   add the AI key, permissions, feedback.
4. **No server, no account.** Reminders and calendar are Apple's (EventKit, synced by the user's iCloud). Notes are saved
   on the Mac. AI and dictation call Groq directly with the user's key from the Keychain, with Apple's on-device model as
   the fallback. Google Meet signs in on the Mac (Google's desktop flow) and keeps the token in the Keychain.
5. **Removed from the user app:** Mail, Bulk Mail, Spaces, the AI agent (for now), and Blink Cloud for data.
   *Amended 2026-12-18:* Settings › Account offers Sign in with Apple (through Blink Cloud's existing Apple sign-in) so
   the trial and the licence belong to the person, not the Mac (no trial or licence since item 6 was replaced). The account holds nothing else: notes, tasks, habits,
   chat and sync never go to Blink Cloud.
6. ~~**Selling, after early access:** no free plan. A 7-day trial of every feature (no card), counted from the Apple sign-in, then Yearly or Lifetime with a Paddle licence key.~~
   *Replaced 2026-12-18:* Blink for Users is **free**, every feature, no trial. It exists to bring users and credibility
   to Blinkk; the paid product will be Blinkk Money. The Apple sign-in stays, to know who uses Blink and to reach them
   about Blink itself; promotional email (e.g. about Blinkk Money) only with opt-in. If Blink for Users is ever
   charged for, users get 30 days' notice by email and today's features stay free (terms, "Price").
7. **Widgets in the notch first:** the Today tab shows widgets the user picks in Settings › Widgets (now playing,
   memory ring, CPU and battery, tasks today, next reminder; weather, disk space, network speed optional).
   The Blink Dock (a widget bar beside the Mac's Dock, not a replacement) is on hold until after launch.
8. **Look:** Apple Liquid Glass wherever it fits (typing bar, settings window, buttons, cards); the notch itself stays
   black to blend with the camera, and nothing is drawn behind the camera. Users can customise Blink's eyes (shape,
   colour or mood colours, size, blinking, follow the pointer, sleep at night) in Settings.

## Consequences
- Easier: almost no server cost per user (one account row), no user data held by Pexilim (a simple privacy story), nothing to keep alive.
- Harder: no cross-device sync for Blink's own notes until iCloud (CloudKit) is added; Apple Notes can't be read by apps,
  so notes stay Blink's own. Two apps to build and test.
- The Blink Cloud work (Sign in with Apple, feedback table, Pro trial) stays in the owner's app and on the server; the
  pexilim project can be scaled back once no user app depends on it.
- Revisit when the Dock ships, or if users ask for notes on iPhone (then CloudKit).
