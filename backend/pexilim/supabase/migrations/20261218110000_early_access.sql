-- Early access (2026-12-18): the first 100 people who ask for it, agree to share honest feedback and confirm their
-- email get a spot; everyone after that is on the waitlist until more spots open. A spot is given at confirmation, so
-- mistyped or fake addresses never hold one. Only the waitlist function (service role) calls these.
alter table public.waitlist add column wants_early boolean not null default false;
alter table public.waitlist add column feedback_consent_at timestamptz;   -- ticked "I'll share honest feedback"
alter table public.waitlist add column early_access_at timestamptz;       -- given one of the spots
alter table public.waitlist add constraint early_needs_consent check (early_access_at is null or feedback_consent_at is not null);

create function public.early_spots_left() returns integer
language sql stable security definer set search_path = '' as $$
  select greatest(0, 100 - (select count(*) from public.waitlist where early_access_at is not null))::integer;
$$;

-- Confirms the person behind the token and, if they asked for early access and a spot is free, gives them one. The
-- lock makes two confirmations at the 100th spot take turns. Returns 'early', 'waitlist' or null for an unknown token.
create function public.confirm_signup(p_token uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  person public.waitlist;
begin
  perform pg_advisory_xact_lock(hashtext('blink-early-access'));
  update public.waitlist set confirmed_at = coalesce(confirmed_at, now()) where confirm_token = p_token returning * into person;
  if person.id is null then return null; end if;
  if person.early_access_at is null and person.wants_early and person.feedback_consent_at is not null
     and public.early_spots_left() > 0 then
    update public.waitlist set early_access_at = now() where id = person.id;
    return 'early';
  end if;
  return case when person.early_access_at is not null then 'early' else 'waitlist' end;
end $$;

revoke all on function public.early_spots_left() from public, anon, authenticated;
revoke all on function public.confirm_signup(uuid) from public, anon, authenticated;
grant execute on function public.early_spots_left() to service_role;
grant execute on function public.confirm_signup(uuid) to service_role;
