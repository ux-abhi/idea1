# ADR-0006: A slimmer, sturdier Blink

- Status: accepted (owner, 2026-12-16: "everything looks good to me"); nothing built yet
- Date: 2026-12-16
- Supersedes: the "Spaces as the main surface" direction in ADR-0005. Its problem ("I planned it, and still didn't do
  it") and its principles still hold.

## Context

Blink grew into a notch assistant, a mail client, a Notion-style workspace (Spaces), a CRM (Bulk Mail), a money app
and an AI agent at once. That is hard to explain, test and sell, and AI on Pexilim's keys costs money per user.

## Decision

### 1. Keep the app as it is, make it sturdier
Blink stays a Mac app with its main window and the notch as they work today (owner, 2026-12-16, after seeing a
notch-only mockup: "the current one is much better"; the mockup stays as a reference). The window leaves room for
features later; the pitch is "everything in one place". The work is removing what goes (§3) and making what stays
solid, not a redesign.

### 2. What stays
- **Notch:** the eyes, hover glow, quick buttons (Task, Remind, Note, Timer, Meet), heads-ups, search (⌃⌥K: notes and
  tasks, and add from the results), app lock with Touch ID, hiding the notch in screenshots.
- **Dictation anywhere** (fn twice), with its tidy-up.
- **Tasks and reminders:** Apple Reminders sync, due and overdue on Today, move unfinished to tomorrow, focus timer.
- **Notes**, with simple text tidy-up (fix, shorter, clearer).
- **Calendar page** (owner, 2026-12-16): Apple and Google calendars together in one calendar, as it works today.
- **Meetings:** book a Google Meet and invite people after Touch ID, from a
  simple form or by asking; connected Apple and Google calendars feed Today and the notch; mark a meeting done.
- **Habits:** the monthly pixel board and streaks, weekly goals, morning brief and evening recap, mood check-ins.
- **Clipboard** history.
- **Setup and system:** first-run setup, one-click server setup, Blink Cloud sign-in, Update Server, keyboard
  shortcuts, start at login. Connections shrink to what's still used: dictation, calendars, Google for Meet.

### 3. Pro only (owner, 2026-12-16)
These stay in the app but only Blink Pro switches them on:
- **Mail:** inbox, AI sorting, replies, reply digest, Later, sending (IMAP and SMTP with app passwords, so no Gmail
  API review is needed).
- **Bulk Mail.**
- **Spaces:** canvas, pages, tables, boards, covers, Turn into Cards.
- **The AI agent:** chat with tools, approvals, the model router, AI on cards.
- **The Blink connector (MCP)** for Claude and ChatGPT: people use their own Claude subscription to read and change
  their schedule, tasks, notes and habits (and in Pro, mail, Spaces and Bulk Mail). It costs Pexilim no AI, but it
  is a cloud service people pay for (owner, 2026-12-16).
- **More storage** than Free.

### 4. What goes
- **Content** (posts and post planning): it was a part of Spaces and is removed.
- **Money:** moves to a separate app, Blink Money. The first DMG only mentions it ("Blink Money, coming soon") on the
  site and in About; the two connect later.
- **Recording meetings** into notes.
- **Voice commands** (open and quit apps, YouTube, search) and **spoken replies**.

### 5. AI runs on the person's own key
Blink never spends Pexilim's AI credits. People connect their own **Groq** account (free to start) for dictation and
AI, with a step-by-step guide on blinkk.app; other providers they already have keep working. Without a key, Blink
falls back to Apple's on-device speech and model, which are free. In Free, AI stays in basic places (dictation,
tidy-up, booking a meeting by asking); Pro adds the AI agent and AI in Mail, Bulk Mail and Spaces.

### 6. Blink Cloud only, Sign in with Apple only
- Everyone's data lives on Blink Cloud. Sign-up and sign-in are **Sign in with Apple** only: no Google or email-code
  sign-in, no "your own server" setup for users (kept hidden for development).
- Google stays only as a connection, for Google Calendar and booking Meet; Apple calendars come through the Mac.
- **Onboarding connects calendars only:** Apple Calendar (through the Mac) and Google Calendar (for Today, heads-ups
  and booking Meet), plus the Groq guide. Mail accounts are asked for only when someone upgrades to Pro and opens Mail.
- **Free:** everything in §2, with its AI on the person's own key. **Pro**, about $6–7 (€6) a month through Paddle,
  with a local price for India: adds §3. A size limit per user; deleted
  items purged after 30 days; no file uploads at first in Free. Clipboard history never leaves the Mac.
- Launch on Supabase's free plan with our own nightly backup; move to Pro at the first paying customers, about
  350 MB, or a few hundred weekly users.

## Consequences

- **Hide, don't delete.** Dropped parts are switched off, not torn out; their data stays on the owner's server, and a
  part can come back if users ask.
- Pexilim now holds users' data: the privacy policy, terms and site ("your own server") are rewritten, with export
  and delete, before anyone signs up. Running costs are only the server; AI is on each person's own key.
- Mail stays a Pro feature, so Blink Cloud still needs the per-user mail worker and stored mail passwords (ADR-0001
  step 3), switched on per Pro account.
- Tasks are grouped with tags (owner, 2026-12-16), like Apple Reminders' tags: a task can have several, and Tasks and
  search filter by them.
- Receipts read from mail stop; that belonged to Money anyway.
- The "Meet Blink" tour, the site and the docs need redoing for the smaller app.

## Order
1. Remove Content; hide the dropped parts; put Mail, Bulk Mail, Spaces and the AI agent behind a Pro switch.
2. Make what stays sturdy: test each kept feature end to end and fix what breaks.
3. Tags on tasks.
4. Sign in with Apple on Blink Cloud; the Groq guide on blinkk.app.
5. Paddle and the Pro switch on the server.
6. Redo the site, tour and docs; then the first DMG.
