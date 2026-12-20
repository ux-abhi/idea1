-- Early access, as the owner set it on 2026-12-20: the first 100 early-access signups get a spot, the download and a
-- welcome email at once, with no confirm step. After that people join the waitlist, confirm their email, and then get
-- Blink too: the 100 is a counter on the site, not a gate.

-- Gives the person a spot if they asked for early access, agreed to share feedback and one is free. The lock makes two
-- signups at the 100th spot take turns. True when they hold a spot (now or from before).
create function public.claim_spot(p_email text) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtext('blink-early-access'));
  update public.waitlist set early_access_at = now()
  where email = lower(trim(p_email)) and early_access_at is null and wants_early and feedback_consent_at is not null
    and public.early_spots_left() > 0;
  return exists (select 1 from public.waitlist where email = lower(trim(p_email)) and early_access_at is not null);
end $$;
revoke all on function public.claim_spot(text) from public, anon, authenticated;
grant execute on function public.claim_spot(text) to service_role;

-- Everyone who already downloaded through early access took a spot when they did.
update public.waitlist set early_access_at = coalesce(early_access_at, downloaded_at)
where wants_early and feedback_consent_at is not null and downloaded_at is not null;
