-- =====================================================================
-- RoomMitra: सुरक्षा सुधार (security hardening). Supabase SQL Editor में एक बार चलाएँ।
-- यह किसी टेबल का डेटा नहीं हटाता। अगर कोई लाइन गड़बड़ी दे तो मुझे स्क्रीनशॉट भेजें।
-- पहले की policies/functions का बैकअप: Supabase > Database > Backups (free plan में रोज़ अपने आप)।
-- =====================================================================

-- 1) कम से कम अधिकार (least privilege). RLS के ऊपर एक और परत।
revoke all on public.admins from anon, authenticated;
revoke all on public.profiles, public.room_favorites, public.room_listing_private,
              public.room_listings, public.room_reports from anon, authenticated;

grant select on public.room_listings to anon;
grant select, insert, update, delete on public.room_listings to authenticated;
grant select, insert, update on public.profiles to authenticated;
grant select, insert, delete on public.room_favorites to authenticated;
grant select, insert, update, delete on public.room_listing_private to authenticated;
grant select, insert on public.room_reports to authenticated;
grant update (status) on public.room_reports to authenticated;   -- एडमिन सिर्फ status बदलता है (RLS में is_admin)

-- 2) सीधी पहुँच बंद वाली टेबलों पर साफ "deny" policy (सिर्फ सर्वर फ़ंक्शन छूते हैं)
drop policy if exists "No direct access" on public.admins;
create policy "No direct access" on public.admins for all to anon, authenticated using (false) with check (false);
drop policy if exists "No direct access" on public.device_tokens;
create policy "No direct access" on public.device_tokens for all to anon, authenticated using (false) with check (false);
drop policy if exists "No direct access" on public.push_log;
create policy "No direct access" on public.push_log for all to anon, authenticated using (false) with check (false);

-- 3) private जानकारी सिर्फ अपनी ही listing के लिए डाली/बदली जा सके
--    (पहले कोई दूसरे की listing id पर अपना नंबर चिपकाने की कोशिश कर सकता था)
drop policy if exists "Owners can insert private listing details" on public.room_listing_private;
create policy "Owners can insert private listing details" on public.room_listing_private
  for insert to authenticated
  with check (
    (select auth.uid()) = owner_id
    and exists (select 1 from public.room_listings l
                where l.id = listing_id and l.owner_id = (select auth.uid()))
  );
drop policy if exists "Owners can update private listing details" on public.room_listing_private;
create policy "Owners can update private listing details" on public.room_listing_private
  for update to authenticated
  using ((select auth.uid()) = owner_id)
  with check (
    (select auth.uid()) = owner_id
    and exists (select 1 from public.room_listings l
                where l.id = listing_id and l.owner_id = (select auth.uid()))
  );

-- 4) protect_listing: पहले जैसा सब कुछ + नई जाँचें
--    * फोटो सिर्फ अपने फोल्डर की (uid/...) और ज़्यादा से ज़्यादा 15
--    * approved कमरे में भरोसे वाले निशान (direct_owner, safe_women, girls_only, commercial),
--      सुविधाएँ, kind, rooms बदलने पर भी दोबारा जाँच (pending)
--    * फोटो बदलकर 3 से कम न की जा सकें
create or replace function public.protect_listing()
returns trigger language plpgsql security definer set search_path to '' as $function$
declare admin boolean := public.is_admin();
begin
  if tg_op = 'INSERT' then
    if not admin then
      new.verified := false;
      new.featured_until := null;
      if new.status not in ('draft','pending') then new.status := 'pending'; end if;
      if (select count(*) from public.room_listings
          where owner_id = new.owner_id and status not in ('rejected','rented')) >= 10 then
        raise exception 'Listing limit reached (max 10 active listings)';
      end if;
      if new.status = 'pending' and coalesce(cardinality(new.photo_urls), 0) < 3 then
        raise exception 'At least 3 photos are required';
      end if;
      if coalesce(cardinality(new.photo_urls), 0) > 15 then
        raise exception 'Maximum 15 photos';
      end if;
      if exists (select 1 from unnest(coalesce(new.photo_urls, '{}'::text[])) u
                 where u not like new.owner_id::text || '/%' or u like '%..%') then
        raise exception 'Invalid photo path';
      end if;
    end if;
    return new;
  end if;

  if not admin then
    new.owner_id := old.owner_id;
    new.verified := old.verified;
    new.featured_until := old.featured_until;
    if new.status is distinct from old.status
       and new.status not in ('draft','pending','hidden','rented') then
      raise exception 'You cannot set this status';
    end if;
    if new.photo_urls is distinct from old.photo_urls then
      if coalesce(cardinality(new.photo_urls), 0) > 15 then
        raise exception 'Maximum 15 photos';
      end if;
      if exists (select 1 from unnest(coalesce(new.photo_urls, '{}'::text[])) u
                 where u not like new.owner_id::text || '/%' or u like '%..%') then
        raise exception 'Invalid photo path';
      end if;
      if new.status in ('pending','approved') and coalesce(cardinality(new.photo_urls), 0) < 3 then
        raise exception 'At least 3 photos are required';
      end if;
    end if;
    if new.status = 'pending' and old.status is distinct from 'pending'
       and coalesce(cardinality(new.photo_urls), 0) < 3 then
      raise exception 'At least 3 photos are required';
    end if;
    if old.status = 'approved' and new.status = 'approved'
       and (new.title, new.description, new.city, new.locality, new.room_type,
            new.monthly_rent, new.security_deposit, new.photo_urls, new.lat, new.lng,
            new.amenities, new.direct_owner, new.safe_women, new.girls_only,
            new.commercial, new.kind, new.rooms)
           is distinct from
           (old.title, old.description, old.city, old.locality, old.room_type,
            old.monthly_rent, old.security_deposit, old.photo_urls, old.lat, old.lng,
            old.amenities, old.direct_owner, old.safe_women, old.girls_only,
            old.commercial, old.kind, old.rooms) then
      new.status := 'pending';
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$function$;

-- 5) डेटा की सीमाएँ (बेतुके बड़े/खाली मान न जा सकें)
alter table public.room_listings drop constraint if exists room_listings_title_len;
alter table public.room_listings add constraint room_listings_title_len check (char_length(title) between 3 and 120);
alter table public.room_listings drop constraint if exists room_listings_desc_len;
alter table public.room_listings add constraint room_listings_desc_len check (description is null or char_length(description) <= 2000);
alter table public.room_listings drop constraint if exists room_listings_locality_len;
alter table public.room_listings add constraint room_listings_locality_len check (char_length(locality) between 1 and 80);
alter table public.room_listings drop constraint if exists room_listings_money_max;
alter table public.room_listings add constraint room_listings_money_max check (monthly_rent <= 10000000 and security_deposit <= 50000000);
alter table public.room_listings drop constraint if exists room_listings_rooms_max;
alter table public.room_listings add constraint room_listings_rooms_max check (rooms <= 100 and bathrooms between 0 and 100);

alter table public.room_listing_private drop constraint if exists rlp_phone_fmt;
alter table public.room_listing_private add constraint rlp_phone_fmt check (owner_contact_phone is null or owner_contact_phone ~ '^[0-9+][0-9 +-]{8,14}$');
alter table public.room_listing_private drop constraint if exists rlp_wa_fmt;
alter table public.room_listing_private add constraint rlp_wa_fmt check (owner_whatsapp is null or owner_whatsapp ~ '^[0-9+][0-9 +-]{8,14}$');
alter table public.room_listing_private drop constraint if exists rlp_text_len;
alter table public.room_listing_private add constraint rlp_text_len check (coalesce(char_length(full_address),0) <= 300 and coalesce(char_length(owner_name),0) <= 100);

alter table public.profiles drop constraint if exists profiles_name_len;
alter table public.profiles add constraint profiles_name_len check (full_name is null or char_length(full_name) <= 100);
alter table public.room_reports drop constraint if exists room_reports_details_len;
alter table public.room_reports add constraint room_reports_details_len check (details is null or char_length(details) <= 1000);

-- 6) push फ़ंक्शन: साफ search_path + लॉग-आउट पर टोकन हटाना
create or replace function public.register_device(p_token text, p_city text, p_lang text)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if p_token is null or length(p_token) < 20 or length(p_token) > 400 then raise exception 'bad token'; end if;
  insert into public.device_tokens(token, user_id, city, lang, updated_at)
  values (p_token, auth.uid(), left(coalesce(p_city,'Nahan'), 50), case when p_lang = 'en' then 'en' else 'hi' end, now())
  on conflict (token) do update
    set user_id = auth.uid(), city = excluded.city, lang = excluded.lang, updated_at = now();
end $$;
revoke all on function public.register_device(text, text, text) from public, anon;
grant execute on function public.register_device(text, text, text) to authenticated;

create or replace function public.unregister_device(p_token text)
returns void language plpgsql security definer set search_path to '' as $$
begin
  if auth.uid() is null then return; end if;
  delete from public.device_tokens where token = p_token and user_id = auth.uid();
end $$;
revoke all on function public.unregister_device(text) from public, anon;
grant execute on function public.unregister_device(text) to authenticated;

-- 7) Storage: कोई सबकी फोटो-फोल्डर लिस्ट न कर सके (photo के public link पहले जैसे चलते रहेंगे),
--    अपने फोल्डर की लिस्ट/पढ़ना चालू; एडमिन किसी की भी फोटो हटा सके (listing delete पर सफ़ाई के लिए)
drop policy if exists "Room photos are publicly viewable" on storage.objects;
drop policy if exists "Users read own room photos" on storage.objects;
create policy "Users read own room photos" on storage.objects for select to authenticated
  using (bucket_id = 'room-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "Admins delete any room photo" on storage.objects;
create policy "Admins delete any room photo" on storage.objects for delete to authenticated
  using (bucket_id = 'room-photos' and public.is_admin());

-- 8) बेकार दोहराया हुआ index हटाओ (नीचे वाला room_listings_public_idx वही काम करता है)
drop index if exists public.room_listings_status_idx;
