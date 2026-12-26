-- Find a Roommate (रूममेट खोजें)
-- Tables: roommate_profiles (public info), roommate_contacts (phone/WhatsApp, private),
--         roommate_reports (user reports; 3 distinct reporters auto-hide a profile)
-- Writes go through RPCs (save_roommate_profile, set_roommate_active); clients can only
-- SELECT/DELETE their own rows directly. Phone numbers are only returned by
-- get_roommate_contact() to logged-in users for visible profiles.

create table public.roommate_profiles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null unique default auth.uid()
    references auth.users(id) on delete cascade,
  full_name text not null,
  photo_path text,
  age smallint not null,
  gender text not null,
  occupation text not null,
  city text not null,
  area text,
  budget integer not null,
  sharing_type text not null,
  pref_gender text not null default 'any',
  preferences text[] not null default '{}',
  about text,
  move_in_date date not null,
  is_active boolean not null default true,
  moderation_hidden boolean not null default false,
  expires_at timestamptz not null default (now() + interval '30 days'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint roommate_profiles_name_len check (char_length(btrim(full_name)) between 2 and 60),
  constraint roommate_profiles_photo check (
    photo_path is null or (photo_path like user_id::text || '/%'
      and photo_path not like '%..%' and char_length(photo_path) <= 200)),
  constraint roommate_profiles_age check (age between 18 and 80),
  constraint roommate_profiles_gender check (gender in ('male','female','other')),
  constraint roommate_profiles_occupation check (char_length(btrim(occupation)) between 2 and 60),
  constraint roommate_profiles_city check (char_length(btrim(city)) between 1 and 80),
  constraint roommate_profiles_area check (area is null or char_length(area) <= 120),
  constraint roommate_profiles_budget check (budget between 500 and 100000),
  constraint roommate_profiles_sharing check (sharing_type in ('have_room','need_room','find_together')),
  constraint roommate_profiles_pref_gender check (pref_gender in ('any','male','female')),
  constraint roommate_profiles_prefs check (
    preferences <@ array['veg','non_smoker','no_alcohol','early_riser','night_owl','clean','quiet','pet_ok']::text[]
    and cardinality(preferences) <= 8),
  constraint roommate_profiles_about check (about is null or char_length(about) <= 500)
);
create index roommate_profiles_browse_idx
  on public.roommate_profiles (is_active, created_at desc);

create table public.roommate_contacts (
  profile_id uuid primary key references public.roommate_profiles(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  phone text not null check (phone ~ '^[6-9][0-9]{9}$'),
  whatsapp text check (whatsapp is null or whatsapp ~ '^[6-9][0-9]{9}$'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index roommate_contacts_user_idx on public.roommate_contacts (user_id);

create table public.roommate_reports (
  id uuid primary key default gen_random_uuid(),
  profile_id uuid not null references public.roommate_profiles(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  reason text not null check (reason in ('fake_profile','inappropriate','scam','harassment','other')),
  details text check (details is null or char_length(details) <= 1000),
  status text not null default 'open' check (status in ('open','reviewing','resolved','dismissed')),
  created_at timestamptz not null default now(),
  unique (profile_id, reporter_id)
);
create index roommate_reports_reporter_idx on public.roommate_reports (reporter_id);

-- ---------------------------------------------------------------- RLS + grants
alter table public.roommate_profiles enable row level security;
alter table public.roommate_contacts enable row level security;
alter table public.roommate_reports enable row level security;

revoke all on public.roommate_profiles, public.roommate_contacts, public.roommate_reports
  from public, anon, authenticated;
grant select, delete on public.roommate_profiles to authenticated;
grant select on public.roommate_contacts to authenticated;
grant select, insert on public.roommate_reports to authenticated;
grant update (status) on public.roommate_reports to authenticated;

-- सिर्फ active + समय सीमा के अंदर + छिपाई न गई प्रोफाइल सबको दिखती है; अपनी हमेशा
create policy roommate_profiles_select on public.roommate_profiles
  for select to authenticated
  using (user_id = (select auth.uid())
         or (select public.is_admin())
         or (is_active and not moderation_hidden and expires_at > now()));
create policy roommate_profiles_delete on public.roommate_profiles
  for delete to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

create policy roommate_contacts_select on public.roommate_contacts
  for select to authenticated
  using (user_id = (select auth.uid()) or (select public.is_admin()));

create policy roommate_reports_insert on public.roommate_reports
  for insert to authenticated
  with check (reporter_id = (select auth.uid())
              and not exists (select 1 from public.roommate_profiles p
                              where p.id = profile_id and p.user_id = (select auth.uid())));
create policy roommate_reports_select on public.roommate_reports
  for select to authenticated
  using (reporter_id = (select auth.uid()) or (select public.is_admin()));
create policy roommate_reports_admin_update on public.roommate_reports
  for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));

-- ---------------------------------------------------------------- RPCs
create or replace function public.save_roommate_profile(
  p_full_name text, p_photo_path text, p_age integer, p_gender text,
  p_occupation text, p_city text, p_area text, p_budget integer,
  p_sharing_type text, p_pref_gender text, p_preferences text[],
  p_about text, p_move_in date, p_phone text, p_whatsapp text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_name text := btrim(coalesce(p_full_name, ''));
  v_occ text := btrim(coalesce(p_occupation, ''));
  v_city text := btrim(coalesce(p_city, ''));
  v_area text := nullif(btrim(coalesce(p_area, '')), '');
  v_about text := nullif(btrim(coalesce(p_about, '')), '');
  v_phone text := right(regexp_replace(coalesce(p_phone, ''), '[^0-9]', '', 'g'), 10);
  v_wa text := right(regexp_replace(coalesce(p_whatsapp, ''), '[^0-9]', '', 'g'), 10);
  v_prefs text[] := coalesce(p_preferences, '{}'::text[]);
  v_today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  if v_uid is null then raise exception 'not_signed_in' using errcode = '28000'; end if;
  if char_length(v_name) < 2 or char_length(v_name) > 60 then raise exception 'invalid_name'; end if;
  if p_age is null or p_age < 18 or p_age > 80 then raise exception 'invalid_age'; end if;
  if p_gender is null or p_gender not in ('male','female','other') then raise exception 'invalid_gender'; end if;
  if char_length(v_occ) < 2 or char_length(v_occ) > 60 then raise exception 'invalid_occupation'; end if;
  if char_length(v_city) < 1 or char_length(v_city) > 80 then raise exception 'invalid_city'; end if;
  if p_budget is null or p_budget < 500 or p_budget > 100000 then raise exception 'invalid_budget'; end if;
  if p_sharing_type is null or p_sharing_type not in ('have_room','need_room','find_together') then
    raise exception 'invalid_sharing';
  end if;
  if p_pref_gender is null or p_pref_gender not in ('any','male','female') then
    raise exception 'invalid_pref_gender';
  end if;
  if not (v_prefs <@ array['veg','non_smoker','no_alcohol','early_riser','night_owl','clean','quiet','pet_ok']::text[])
     or cardinality(v_prefs) > 8 then
    raise exception 'invalid_preferences';
  end if;
  if v_about is not null and char_length(v_about) > 500 then raise exception 'invalid_about'; end if;
  if p_move_in is null or p_move_in < v_today or p_move_in > v_today + 365 then
    raise exception 'invalid_move_in';
  end if;
  if v_phone !~ '^[6-9][0-9]{9}$' then raise exception 'invalid_phone'; end if;
  if v_wa = '' then
    v_wa := null;
  elsif v_wa !~ '^[6-9][0-9]{9}$' then
    raise exception 'invalid_whatsapp';
  end if;
  if p_photo_path is not null
     and (p_photo_path not like v_uid::text || '/%' or p_photo_path like '%..%') then
    raise exception 'invalid_photo';
  end if;

  insert into public.roommate_profiles
    (user_id, full_name, photo_path, age, gender, occupation, city, area, budget,
     sharing_type, pref_gender, preferences, about, move_in_date)
  values
    (v_uid, v_name, p_photo_path, p_age, p_gender, v_occ, v_city, v_area, p_budget,
     p_sharing_type, p_pref_gender, v_prefs, v_about, p_move_in)
  on conflict (user_id) do update set
    full_name = excluded.full_name,
    photo_path = excluded.photo_path,
    age = excluded.age,
    gender = excluded.gender,
    occupation = excluded.occupation,
    city = excluded.city,
    area = excluded.area,
    budget = excluded.budget,
    sharing_type = excluded.sharing_type,
    pref_gender = excluded.pref_gender,
    preferences = excluded.preferences,
    about = excluded.about,
    move_in_date = excluded.move_in_date,
    updated_at = now()
  returning id into v_id;

  insert into public.roommate_contacts (profile_id, user_id, phone, whatsapp)
  values (v_id, v_uid, v_phone, v_wa)
  on conflict (profile_id) do update set
    phone = excluded.phone, whatsapp = excluded.whatsapp, updated_at = now();

  return v_id;
end;
$$;

-- प्रोफाइल रोकना / फिर चालू करना (चालू करने पर 30 दिन आगे बढ़ जाते हैं)
create or replace function public.set_roommate_active(p_active boolean)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_hidden boolean;
  v_exp timestamptz;
begin
  if v_uid is null then raise exception 'not_signed_in' using errcode = '28000'; end if;
  select moderation_hidden into v_hidden from public.roommate_profiles where user_id = v_uid;
  if not found then raise exception 'no_profile'; end if;
  if p_active and v_hidden then raise exception 'hidden_by_moderation'; end if;
  update public.roommate_profiles
     set is_active = coalesce(p_active, false),
         expires_at = case when p_active then now() + interval '30 days' else expires_at end,
         updated_at = now()
   where user_id = v_uid
   returning expires_at into v_exp;
  return v_exp;
end;
$$;

create or replace function public.get_roommate_contact(p_profile uuid)
returns table(full_name text, phone text, whatsapp text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.full_name, c.phone, c.whatsapp
  from public.roommate_profiles p
  join public.roommate_contacts c on c.profile_id = p.id
  where p.id = p_profile
    and auth.uid() is not null
    and (p.user_id = auth.uid()
         or (p.is_active and not p.moderation_hidden and p.expires_at > now()));
$$;

-- 3 अलग लोग रिपोर्ट करें तो प्रोफाइल अपने-आप छिप जाती है (एडमिन जाँच के बाद ही वापस)
create or replace function public.roommate_auto_hide()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if (select count(distinct r.reporter_id) from public.roommate_reports r
      where r.profile_id = new.profile_id and r.status in ('open','reviewing')) >= 3 then
    update public.roommate_profiles set moderation_hidden = true
     where id = new.profile_id and not moderation_hidden;
  end if;
  return new;
end;
$$;
create trigger roommate_auto_hide_trg
  after insert on public.roommate_reports
  for each row execute function public.roommate_auto_hide();

revoke all on function public.roommate_auto_hide() from public, anon, authenticated;
revoke all on function public.save_roommate_profile(text,text,integer,text,text,text,text,integer,text,text,text[],text,date,text,text) from public, anon;
revoke all on function public.set_roommate_active(boolean) from public, anon;
revoke all on function public.get_roommate_contact(uuid) from public, anon;
grant execute on function public.save_roommate_profile(text,text,integer,text,text,text,text,integer,text,text,text[],text,date,text,text) to authenticated;
grant execute on function public.set_roommate_active(boolean) to authenticated;
grant execute on function public.get_roommate_contact(uuid) to authenticated;
