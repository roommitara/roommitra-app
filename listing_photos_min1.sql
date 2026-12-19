-- RoomMitra: listing ke liye kam se kam photo 3 se ghatakar 1 karna (simple 30-second form ke liye).
-- Sirf protect_listing() me photo-count ki 3 jagah '< 3' -> '< 1'. Baaki sab (owner/verified/status guard,
-- 15 photo ki limit, photo path jaanch, edit par re-approval) bilkul waisa hi hai.
-- Supabase SQL Editor me run karo. Wapas 3 karne ke liye '< 1' ko '< 3' kar ke dobara run karo.

CREATE OR REPLACE FUNCTION public.protect_listing()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
      if new.status = 'pending' and coalesce(cardinality(new.photo_urls), 0) < 1 then
        raise exception 'At least 1 photo is required';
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
      if new.status in ('pending','approved') and coalesce(cardinality(new.photo_urls), 0) < 1 then
        raise exception 'At least 1 photo is required';
      end if;
    end if;
    if new.status = 'pending' and old.status is distinct from 'pending'
       and coalesce(cardinality(new.photo_urls), 0) < 1 then
      raise exception 'At least 1 photo is required';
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
