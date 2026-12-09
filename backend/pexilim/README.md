# Pexilim's own server (Supabase project `pexilim`, eu-central-1)

Not part of Blink: nothing here is installed on owners' servers. It holds what Pexilim itself runs:
- **waitlist**: emails from www.blinkk.app (table `waitlist`, function `waitlist`).
- **signin**: the sign-in helper for one-click setup (see docs/LAUNCH.md §2).
- **Blink Cloud** (ADR-0001, since 2026-12-09): Blink's whole database (`backend/supabase/migrations`) in cloud mode
  (`server_info.mode = cloud`). Its migrations share this project's history with the waitlist ones, so never run
  `supabase db push` here: apply Blink's new migrations one by one like the app's Update Server does (each in a
  transaction, then a row in `supabase_migrations.schema_migrations`).
- Sign-in for Blink Cloud: Google through Blink's Desktop client (the app gets a Google ID token, Supabase checks it),
  and email codes sent through Resend SMTP. Apple follows.

Deploy from this folder: `npx supabase functions deploy waitlist --project-ref wjhvqnynjkljiqdmnyhw --no-verify-jwt --use-api`.
