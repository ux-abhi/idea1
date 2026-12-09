-- Blink Cloud, step 2 (ADR-0001 §1–2): one server for many people. A server is "self" (one owner, as before) unless
-- server_info says mode = cloud; only Pexilim sets that, on the cloud project, with the service key. In cloud mode
-- nobody is the server's owner (so nobody can change Pexilim's own keys), anyone who signs up gets a profile, and keys
-- and mail passwords are each person's own, in user_key.

alter table public.server_info drop constraint server_info_key_check;
alter table public.server_info add constraint server_info_key_check check (key in ('package', 'mode'));
alter table public.server_info add constraint server_info_mode_check check (key <> 'mode' or value in ('self', 'cloud'));

create function public.cloud_mode() returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.server_info where key = 'mode' and value = 'cloud');
$$;
revoke all on function public.cloud_mode() from public, anon;
grant execute on function public.cloud_mode() to authenticated, service_role;

-- A cloud server has no owner: the first person to sign up must not be able to read or replace the pooled keys.
create or replace function public.is_server_owner() returns boolean
language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and not public.cloud_mode() and (select count(*) from public.profile) = 1
     and exists (select 1 from public.profile where owner_id = auth.uid());
$$;

-- One profile per server stays the rule for self-hosted servers only.
create or replace function public.guard_one_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not public.cloud_mode() and exists (select 1 from public.profile where owner_id <> new.owner_id) then
    raise exception 'this server already has an owner';
  end if;
  return new;
end $$;

-- The keys a person may bring: their AI and their mailboxes. Never the Google sign-in client, which is the app's.
create domain public.user_key_name as text check (value in (
  'ANTHROPIC_API_KEY', 'ANTHROPIC_WORKSPACE_ID', 'GROQ_API_KEY', 'OPENROUTER_API_KEY',
  'CLOUDFLARE_API_TOKEN', 'CLOUDFLARE_ACCOUNT_ID',
  'GMAIL_ADDRESS', 'GMAIL_APP_PASSWORD', 'ICLOUD_ADDRESS', 'ICLOUD_APP_PASSWORD',
  'UNI_ADDRESS', 'UNI_PASSWORD', 'UNI_IMAP_HOST', 'UNI_SMTP_HOST',
  'CUSTOM_AI_NAME', 'CUSTOM_AI_URL', 'CUSTOM_AI_MODEL', 'CUSTOM_AI_KEY'));

create table public.user_key (
  owner_id    uuid not null default auth.uid() references auth.users on delete cascade,
  name        public.user_key_name not null,
  secret_id   uuid not null,                         -- the vault.secrets row holding the value
  updated_at  timestamptz not null default now(),
  primary key (owner_id, name)
);
-- Each person sees which of their own keys are saved (names only, never values); only the functions below write.
alter table public.user_key enable row level security;
create policy owner_reads on public.user_key for select to authenticated using (owner_id = (select auth.uid()));
revoke insert, update, delete on public.user_key from authenticated, anon;

-- Vault secrets of a deleted account go with it (the user_key rows cascade from auth.users; their values don't).
create function public.drop_user_key_secret() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from vault.secrets where id = old.secret_id;
  return old;
end $$;
create trigger drop_secret after delete on public.user_key for each row execute function public.drop_user_key_secret();

-- Adds or replaces one of the caller's keys. Only someone who finished sign-up (has a profile) on a cloud server.
create function public.set_user_key(key_name text, key_value text) returns void
language plpgsql security definer set search_path = '' as $$
declare sid uuid; v text := btrim(key_value); me uuid := auth.uid(); vault_name text;
begin
  if me is null or not public.cloud_mode() or not exists (select 1 from public.profile where owner_id = me) then
    raise exception 'only a signed-up Blink Cloud account can save its keys' using errcode = '42501';
  end if;
  perform key_name::public.user_key_name;     -- unknown names fail here, before anything touches Vault
  if v = '' or length(v) > 4096 then raise exception 'a key is 1 to 4096 characters' using errcode = '22023'; end if;
  vault_name := 'blink-user-key:' || me || ':' || key_name;
  perform pg_advisory_xact_lock(hashtext(vault_name));   -- two first saves at once: one waits
  select secret_id into sid from public.user_key where owner_id = me and name = key_name;
  if sid is null then
    select id into sid from vault.secrets where name = vault_name;
    if sid is null then
      sid := vault.create_secret(v, vault_name, 'Added in Blink › Settings › Connections');
    else
      perform vault.update_secret(sid, v);
    end if;
    insert into public.user_key (owner_id, name, secret_id) values (me, key_name, sid);
  else
    perform vault.update_secret(sid, v);
    update public.user_key set updated_at = now() where owner_id = me and name = key_name;
  end if;
end $$;

-- Removes one of the caller's keys (its Vault value goes with it, through the trigger above).
create function public.remove_user_key(key_name text) returns void
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.user_key where owner_id = auth.uid() and name = key_name;
end $$;

-- One person's keys with their values, for the server's functions only.
create function public.user_keys(owner uuid) returns table (name text, value text)
language plpgsql stable security definer set search_path = '' as $$
begin
  return query select k.name::text, s.decrypted_secret::text
    from public.user_key k join vault.decrypted_secrets s on s.id = k.secret_id where k.owner_id = owner;
end $$;

revoke all on function public.set_user_key(text, text) from public, anon;
revoke all on function public.remove_user_key(text) from public, anon;
revoke all on function public.user_keys(uuid) from public, anon, authenticated;
revoke all on function public.drop_user_key_secret() from public, anon, authenticated;
grant execute on function public.set_user_key(text, text) to authenticated;
grant execute on function public.remove_user_key(text) to authenticated;
grant execute on function public.user_keys(uuid) to service_role;
