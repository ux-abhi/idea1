-- Feedback from inside Blink (2026-12-18): the "How's Blink so far?" card and Send Feedback…. Each person may only add
-- their own; nobody reads it through the API (Pexilim reads it in the dashboard). At most 20 a day per person.

create table public.feedback (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null default auth.uid() references auth.users on delete cascade,
  rating      smallint check (rating between 1 and 3),          -- 1 not great, 2 okay, 3 love it; null: a note only
  message     text check (length(message) <= 2000),
  app_version text check (length(app_version) <= 40),
  os_version  text check (length(os_version) <= 40),
  created_at  timestamptz not null default now(),
  check (rating is not null or length(trim(message)) > 0)
);

alter table public.feedback enable row level security;
create policy add_own on public.feedback for insert to authenticated with check (owner_id = (select auth.uid()));
revoke select, update, delete on public.feedback from authenticated, anon;

create function public.limit_feedback() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.feedback where owner_id = new.owner_id and created_at > now() - interval '1 day') >= 20 then
    raise exception 'too much feedback today' using errcode = 'P0001';
  end if;
  new.created_at := now();
  return new;
end $$;
create trigger limit_feedback before insert on public.feedback for each row execute function public.limit_feedback();
create index on public.feedback (owner_id, created_at);
