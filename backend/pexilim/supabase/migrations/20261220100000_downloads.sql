-- Downloads (2026-12-20): every early-access signup on the site starts the Blink download, so the waitlist row records
-- it: how many times that email started a download and when first. Only the waitlist function (service role) writes it.
alter table public.waitlist add column download_count integer not null default 0;
alter table public.waitlist add column downloaded_at timestamptz;   -- first download

create function public.note_download(p_email text) returns void
language sql security definer set search_path = '' as $$
  update public.waitlist set download_count = download_count + 1, downloaded_at = coalesce(downloaded_at, now())
  where email = lower(trim(p_email));
$$;
revoke all on function public.note_download(text) from public, anon, authenticated;
grant execute on function public.note_download(text) to service_role;

-- Signups since the early-access form went live (2026-12-18) came through it: the form only sends when both boxes are
-- ticked, and the download started on success. The function deployed then didn't store that, so it is filled in from
-- each signup's own time; a confirmed one holds a spot from its confirmation, as confirm_signup would have given it.
update public.waitlist
set wants_early = true, feedback_consent_at = created_at, download_count = greatest(download_count, 1),
    downloaded_at = coalesce(downloaded_at, created_at),
    early_access_at = case when confirmed_at is not null then confirmed_at end
where created_at >= '2026-12-18 11:47:26+01';
