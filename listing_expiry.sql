-- RoomMitra: Auto-Expire & Owner Confirmation
-- Supabase SQL Editor me ek baar run karo (ya migration ki tarah). Dobara run karna safe hai.
--
-- Design (purane flow ko todhe bina):
--  * `status` abhi bhi admin-approval wala hai (draft/pending/approved/rejected/rented/hidden).
--    "Active" = status='approved' AND is_available=true.
--  * "Expired" = status='approved' AND is_available=false AND expires_at <= now()
--    (listing DELETE nahi hoti, sirf public feed se hat jaati hai).
--  * "Expiring Soon" = Active AND expires_at 3 din ke andar (app me calculate hota hai).
--  * "Rented" = status='rented' (purana RPC set_listing_rental_status).

-- 1) Naye columns (sirf agar nahi hain)
alter table public.room_listings
  add column if not exists last_confirmed_at  timestamptz not null default now(),
  add column if not exists expires_at         timestamptz not null default (now() + interval '15 days'),
  add column if not exists reminder_sent_at   timestamptz,
  add column if not exists reminder_pushed_at timestamptz;

create index if not exists room_listings_expiry_idx
  on public.room_listings (expires_at) where status = 'approved';

-- 2) Guard trigger:
--    * admin approve kare to 15 din ka naya window shuru
--    * owner seedha expires_at/last_confirmed_at badal na sake (sirf RPC se)
create or replace function public.guard_listing_expiry()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'UPDATE' then
    if new.status = 'approved' and old.status is distinct from 'approved' then
      new.last_confirmed_at  := now();
      new.expires_at         := now() + interval '15 days';
      new.reminder_sent_at   := null;
      new.reminder_pushed_at := null;
    elsif auth.uid() is not null
          and not public.is_admin()
          and coalesce(current_setting('roommitra.expiry_rpc', true), '') <> 'on' then
      new.last_confirmed_at  := old.last_confirmed_at;
      new.expires_at         := old.expires_at;
      new.reminder_sent_at   := old.reminder_sent_at;
      new.reminder_pushed_at := old.reminder_pushed_at;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists a_guard_listing_expiry on public.room_listings;
create trigger a_guard_listing_expiry
  before update on public.room_listings
  for each row execute function public.guard_listing_expiry();

-- 3) Owner RPC: "Abhi Khali Hai (Keep Active)" aur "Dobara Active Karein" dono yahi.
create or replace function public.confirm_listing_available(p_listing uuid)
returns timestamptz language plpgsql security definer set search_path = '' as $$
declare
  v_owner uuid := auth.uid();
  v_status text;
  v_new timestamptz := now() + interval '15 days';
begin
  if v_owner is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  select status into v_status from public.room_listings
   where id = p_listing and owner_id = v_owner for update;
  if not found then
    raise exception 'Listing not found or not owned by current user' using errcode = '42501';
  end if;
  if v_status <> 'approved' then
    raise exception 'Only approved listings can be kept active';
  end if;
  perform set_config('roommitra.expiry_rpc', 'on', true);
  update public.room_listings
     set last_confirmed_at = now(), expires_at = v_new,
         reminder_sent_at = null, reminder_pushed_at = null,
         is_available = true
   where id = p_listing;
  perform set_config('roommitra.expiry_rpc', 'off', true);
  return v_new;
end $$;
revoke all on function public.confirm_listing_available(uuid) from public, anon;
grant execute on function public.confirm_listing_available(uuid) to authenticated;
-- "Rent pe Lag Gaya (Hide)" ke liye purana public.set_listing_rental_status(id, true) hi use hota hai.

-- 4) Roz ka kaam (pg_cron isse chalata hai)
create or replace function public.run_listing_expiry()
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_expired  int := 0;
  v_reminded int := 0;
begin
  -- Step B: expires_at nikal gaya aur confirm nahi hua -> public feed se hide (delete nahi)
  with e as (
    update public.room_listings
       set is_available = false
     where status = 'approved' and is_available and expires_at <= now()
    returning 1
  )
  select count(*) into v_expired from e;

  -- Step A: last confirm ko 12+ din hue, abhi expire nahi hua -> owner ko ek reminder
  with due as (
    update public.room_listings l
       set reminder_sent_at = now()
     where l.status = 'approved' and l.is_available
       and l.expires_at > now()
       and l.last_confirmed_at <= now() - interval '12 days'
       and (l.reminder_sent_at is null or l.reminder_sent_at < l.last_confirmed_at)
    returning l.id, l.owner_id, l.title, l.expires_at
  ), ins as (
    insert into public.notifications(user_id, kind, title_hi, title_en, body_hi, body_en, listing_id)
    select d.owner_id, 'expiry_reminder',
           'क्या आपका कमरा अभी खाली है?',
           'Is your room still available?',
           '"' || coalesce(d.title, '') || '" की लिस्टिंग ' || n.days || ' दिन में अपने-आप छिप जाएगी। अभी कन्फ़र्म करें।',
           '"' || coalesce(d.title, '') || '" will auto-hide in ' || n.days || ' day(s). Please confirm now.',
           d.id
      from due d
     cross join lateral (
       select greatest(1, ceil(extract(epoch from (d.expires_at - now())) / 86400))::int as days
     ) n
    returning 1
  )
  select count(*) into v_reminded from ins;

  -- Push: edge function khud dekhti hai kis ko bhejna baaki hai (dobara bhejne se bachti hai).
  -- Fail ho to bhi expiry ka kaam na ruke.
  begin
    perform net.http_post(
      url     := 'https://ckaycemogddeyfpfeqes.supabase.co/functions/v1/expiry-reminder-push',
      headers := '{"Content-Type":"application/json"}'::jsonb,
      body    := '{}'::jsonb
    );
  exception when others then
    null;
  end;

  return jsonb_build_object('expired', v_expired, 'reminded', v_reminded);
end $$;
revoke all on function public.run_listing_expiry() from public, anon, authenticated;

-- 5) Schedule: roz 04:30 UTC = subah 10:00 IST
create extension if not exists pg_net  with schema extensions;
create extension if not exists pg_cron;

do $$ begin perform cron.unschedule('listing-expiry-daily'); exception when others then null; end $$;
select cron.schedule('listing-expiry-daily', '30 4 * * *', $cron$select public.run_listing_expiry();$cron$);

-- ROLLBACK (agar wapas hatana ho):
--   select cron.unschedule('listing-expiry-daily');
--   drop trigger if exists a_guard_listing_expiry on public.room_listings;
--   drop function if exists public.guard_listing_expiry();
--   drop function if exists public.confirm_listing_available(uuid);
--   drop function if exists public.run_listing_expiry();
--   alter table public.room_listings drop column if exists last_confirmed_at, drop column if exists expires_at,
--     drop column if exists reminder_sent_at, drop column if exists reminder_pushed_at;
--   (jo listings expire hui thi unhe wapas dikhane ke liye:
--    update public.room_listings set is_available = true where status = 'approved' and not is_available;)
