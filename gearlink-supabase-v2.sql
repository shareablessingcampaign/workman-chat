-- GearLink shared data, version 2.  Paste into Supabase > SQL Editor > Run.
-- It REBUILDS the listings, bookings, chat, vouches, reviews and reports tables (they hold test data only).
-- Your account and registration rows (profiles, profile_private) are kept.
-- Supabase will warn about "destructive operations". That is expected: tap Run query.

-- ============ 0. Clean slate for the shared tables ============
drop view  if exists public.listing_busy;
drop table if exists public.thread_reads, public.messages, public.threads, public.reviews, public.vouches,
                     public.reports, public.booking_codes, public.bookings, public.listing_secrets,
                     public.listing_private, public.listings cascade;
alter table if exists public.private_profiles enable row level security;  -- leftover table: lock it (no policies = nobody)

-- ============ 1. Profiles: what others may see, and what stays private ============
alter table public.profiles        add column if not exists name text not null default '';
alter table public.profiles        add column if not exists region text default 'Kampala';
alter table public.profiles        add column if not exists photo_url text;
alter table public.profiles        add column if not exists created_at timestamptz not null default now();
alter table public.profiles        add column if not exists idname text;          -- name printed on the ID (shown to members)
alter table public.profiles        add column if not exists has_nin boolean not null default false;
alter table public.profiles        add column if not exists has_idphoto boolean not null default false;
alter table public.profiles        add column if not exists has_kin_ok boolean not null default false;
alter table public.profiles        add column if not exists has_phone boolean not null default false;
alter table public.profiles        add column if not exists reg_ok boolean not null default false;

alter table public.profile_private add column if not exists phone text;
alter table public.profile_private add column if not exists ack_chat boolean not null default false;
alter table public.profile_private add column if not exists nin_mask text;
alter table public.profile_private add column if not exists nin_hash text;
alter table public.profile_private add column if not exists id_name text;
alter table public.profile_private add column if not exists id_photo_path text;
alter table public.profile_private add column if not exists kin_name text;
alter table public.profile_private add column if not exists kin_rel text;
alter table public.profile_private add column if not exists kin_phone text;

-- Phone numbers move out of the public profile table.
update public.profile_private v set phone = p.phone from public.profiles p
  where p.id = v.id and v.phone is null and p.phone is not null and p.phone <> '';
update public.profiles set phone = null where phone is not null;
drop index if exists public.profiles_phone_key;
create unique index if not exists profile_private_phone_key on public.profile_private(phone) where phone is not null and phone <> '';

-- Flags other members may see ("ID on file", "Fully registered") without seeing the data itself.
create or replace function public.sync_flags(u uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare p public.profiles; v public.profile_private;
begin
  select * into p from public.profiles where id = u;
  select * into v from public.profile_private where id = u;
  if p.id is null then return; end if;
  update public.profiles set
    idname      = nullif(v.id_name, ''),
    has_nin     = coalesce(v.nin_mask, '') <> '',
    has_idphoto = coalesce(v.id_photo_path, '') <> '',
    has_kin_ok  = coalesce(v.kin_name, '') <> '' and coalesce(v.kin_phone, '') <> '',
    has_phone   = coalesce(v.phone, '') <> '',
    reg_ok      = length(coalesce(p.name, '')) >= 3 and coalesce(p.photo_url, '') <> ''
                  and coalesce(v.phone, '') <> '' and coalesce(v.nin_mask, '') <> ''
                  and coalesce(v.id_photo_path, '') <> ''
                  and coalesce(v.kin_name, '') <> '' and coalesce(v.kin_phone, '') <> ''
  where id = u;
end $$;

create or replace function public.trg_flags_private() returns trigger
language plpgsql security definer set search_path = '' as $$
begin perform public.sync_flags(new.id); return new; end $$;
create or replace function public.trg_flags_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin perform public.sync_flags(new.id); return new; end $$;

drop trigger if exists flags_private on public.profile_private;
create trigger flags_private after insert or update on public.profile_private
  for each row execute function public.trg_flags_private();
drop trigger if exists flags_profile on public.profiles;
create trigger flags_profile after insert or update of name, photo_url on public.profiles
  for each row execute function public.trg_flags_profile();

-- New sign-ups get both rows.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, name) values (new.id, coalesce(new.raw_user_meta_data->>'name', '')) on conflict (id) do nothing;
  insert into public.profile_private (id) values (new.id) on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

insert into public.profiles (id, name) select id, coalesce(raw_user_meta_data->>'name', '') from auth.users on conflict (id) do nothing;
insert into public.profile_private (id) select id from auth.users on conflict (id) do nothing;
select public.sync_flags(id) from public.profiles;

create or replace function public.is_registered(u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select coalesce((select reg_ok from public.profiles where id = u), false)
$$;

-- ============ 2. Listings ============
create table public.listings (
  id bigint generated always as identity primary key,
  owner uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('gear','creative')),
  cat text,
  role text,
  title text not null,
  region text,
  place text,
  lat double precision,
  lng double precision,
  price numeric not null default 0,
  dep numeric not null default 0,
  "desc" text,
  photos text[] not null default '{}',
  paused boolean not null default false,
  has_serial boolean not null default false,
  created_at timestamptz not null default now()
);
create table public.listing_secrets (
  listing bigint primary key references public.listings(id) on delete cascade,
  owner uuid not null references public.profiles(id) on delete cascade,
  serial text
);

-- ============ 3. Bookings (changed only through the functions below) ============
create table public.bookings (
  id bigint generated always as identity primary key,
  listing bigint references public.listings(id) on delete set null,
  title text,
  renter uuid not null references public.profiles(id),
  owner uuid not null references public.profiles(id),
  start_date date not null,
  days int not null check (days between 1 and 30),
  end_date date not null,
  price numeric not null default 0,
  dep numeric not null default 0,
  note text,
  status text not null default 'requested'
    check (status in ('requested','accepted','handed','returned','declined','cancelled')),
  handed_at timestamptz,
  done_at timestamptz,
  created_at timestamptz not null default now()
);
create table public.booking_codes (       -- the secret handover code: only the renter can read it
  booking bigint primary key references public.bookings(id) on delete cascade,
  code text not null
);
create or replace function public.trg_booking_code() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.booking_codes(booking, code) values (new.id, lpad((floor(random() * 900000) + 100000)::int::text, 6, '0'));
  return new;
end $$;
create trigger booking_code after insert on public.bookings for each row execute function public.trg_booking_code();

create or replace function public.trg_listing_delete_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if exists (select 1 from public.bookings where listing = old.id and status in ('accepted','handed')) then
    raise exception 'You have an active booking on this. Finish it first.';
  end if;
  return old;
end $$;
create trigger listing_delete_guard before delete on public.listings for each row execute function public.trg_listing_delete_guard();

-- What others may see about busy dates, with no names or details.
create view public.listing_busy as
  select id as booking, listing, start_date, end_date, status from public.bookings where status in ('accepted','handed');

-- ============ 4. Chat ============
create table public.threads (
  id bigint generated always as identity primary key,
  a uuid not null references public.profiles(id),
  b uuid not null references public.profiles(id),
  listing bigint references public.listings(id) on delete set null,
  created_at timestamptz not null default now(),
  check (a <> b)
);
create table public.messages (
  id bigint generated always as identity primary key,
  thread bigint not null references public.threads(id) on delete cascade,
  sender uuid references public.profiles(id),   -- null = GearLink system message
  text text not null check (length(text) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index messages_thread_idx on public.messages(thread, id);
create table public.thread_reads (
  thread bigint references public.threads(id) on delete cascade,
  uid uuid references public.profiles(id) on delete cascade,
  read_count int not null default 0,
  primary key (thread, uid)
);

-- ============ 5. Trust ============
create table public.vouches (
  from_user uuid not null references public.profiles(id) on delete cascade,
  to_user   uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (from_user, to_user),
  check (from_user <> to_user)
);
create table public.reviews (
  booking bigint not null references public.bookings(id) on delete cascade,
  from_user uuid not null references public.profiles(id),
  to_user   uuid not null references public.profiles(id),
  stars int not null check (stars between 1 and 5),
  created_at timestamptz not null default now(),
  primary key (booking, from_user)
);
create table public.reports (
  id bigint generated always as identity primary key,
  reporter uuid not null references public.profiles(id),
  kind text not null,
  ref bigint,
  reason text,
  created_at timestamptz not null default now()
);

-- ============ 6. Helper functions ============
create or replace function public.done_with(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.bookings x where x.status = 'returned'
    and ((x.renter = a and x.owner = b) or (x.renter = b and x.owner = a)))
$$;

create or replace function public.kampala_today() returns date language sql stable as $$
  select (now() at time zone 'Africa/Kampala')::date $$;

-- Same blocked words as the app: phone numbers, WhatsApp, outside payment talk.
create or replace function public.is_blocked_text(t text) returns boolean language sql immutable as $$
  select coalesce(t, '') ~* '(\+?[0-9][0-9 ().-]{7,}[0-9])|whats?[[:space:]]?app|telegram|signal app|call me|text me|dm me|send (me )?money|pay (me )?(outside|direct|first|before)|mobile money me|momo me'
$$;

create or replace function public.open_thread(p_other uuid, p_listing bigint) returns bigint
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); t bigint; lid bigint := nullif(p_listing, 0);
begin
  if me is null then raise exception 'Sign in first'; end if;
  if p_other is null or p_other = me or not exists (select 1 from public.profiles where id = p_other) then
    raise exception 'Member not found';
  end if;
  select id into t from public.threads
    where coalesce(listing, 0) = coalesce(lid, 0) and ((a = me and b = p_other) or (a = p_other and b = me)) limit 1;
  if t is null then
    insert into public.threads(a, b, listing) values (me, p_other, lid) returning id into t;
  end if;
  return t;
end $$;

create or replace function public.request_booking(p_listing bigint, p_start date, p_days int, p_note text) returns bigint
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); l public.listings; b bigint; t bigint; e date; td date := public.kampala_today();
begin
  if me is null then raise exception 'Sign in first'; end if;
  if not public.is_registered(me) then raise exception 'Complete your registration first'; end if;
  select * into l from public.listings where id = p_listing;
  if not found then raise exception 'Listing not found'; end if;
  if l.owner = me then raise exception 'This is your own listing'; end if;
  if l.paused then raise exception 'This listing is paused by the owner'; end if;
  if p_days < 1 or p_days > 30 then raise exception 'Choose 1 to 30 days'; end if;
  if p_start < td then raise exception 'Pick today or a later date'; end if;
  if public.is_blocked_text(p_note) then raise exception 'Keep contact details out of the note. Use chat inside GearLink.'; end if;
  e := p_start + (p_days - 1);
  if exists (select 1 from public.bookings x where x.listing = l.id and x.status in ('accepted','handed')
             and x.start_date <= e and (case when x.status = 'handed' and x.end_date < td then td else x.end_date end) >= p_start) then
    raise exception 'Those dates are already booked';
  end if;
  insert into public.bookings(listing, title, renter, owner, start_date, days, end_date, price, dep, note)
    values (l.id, l.title, me, l.owner, p_start, p_days, e, l.price, l.dep, left(coalesce(p_note, ''), 300)) returning id into b;
  t := public.open_thread(l.owner, l.id);
  insert into public.messages(thread, sender, text) values (t, me,
    'Booking request: ' || to_char(p_start, 'Dy FMDD Mon') || ' to ' || to_char(e, 'Dy FMDD Mon') || ' (' || p_days ||
    case when p_days > 1 then ' days' else ' day' end || '). ' || coalesce(p_note, ''));
  return b;
end $$;

create or replace function public.booking_act(p_id bigint, p_action text, p_code text default null) returns text
language plpgsql security definer set search_path = '' as $$
declare me uuid := auth.uid(); b public.bookings; t bigint; td date := public.kampala_today(); c text; other uuid;
begin
  select * into b from public.bookings where id = p_id for update;
  if not found or me is null or (b.owner <> me and b.renter <> me) then raise exception 'Booking not found'; end if;
  other := case when me = b.owner then b.renter else b.owner end;
  t := public.open_thread(other, coalesce(b.listing, 0));

  if p_action = 'accept' then
    if b.owner <> me or b.status <> 'requested' then raise exception 'This request cannot be accepted'; end if;
    if exists (select 1 from public.bookings x where x.listing = b.listing and x.id <> b.id and x.status in ('accepted','handed')
               and x.start_date <= b.end_date and (case when x.status = 'handed' and x.end_date < td then td else x.end_date end) >= b.start_date) then
      raise exception 'Those dates clash with another booking.';
    end if;
    update public.bookings set status = 'accepted' where id = b.id;
    insert into public.messages(thread, sender, text) values (t, null, 'Request accepted. The renter now has a handover code. Meet, then scan it to confirm.');
    return 'accepted';
  elsif p_action = 'decline' then
    if b.owner <> me or b.status <> 'requested' then raise exception 'This request cannot be declined'; end if;
    update public.bookings set status = 'declined' where id = b.id;
    insert into public.messages(thread, sender, text) values (t, null, 'Request declined.');
    return 'declined';
  elsif p_action = 'cancel' then
    if b.status not in ('requested','accepted') then raise exception 'This booking cannot be cancelled'; end if;
    update public.bookings set status = 'cancelled' where id = b.id;
    insert into public.messages(thread, sender, text) values (t, null, 'Booking cancelled.');
    return 'cancelled';
  elsif p_action = 'handover' then
    if b.owner <> me then raise exception 'Only the lender can confirm handover'; end if;
    if b.status = 'handed' then raise exception 'Already handed over.'; end if;
    if b.status <> 'accepted' then raise exception 'This booking is not ready for handover.'; end if;
    select code into c from public.booking_codes where booking = b.id;
    if c is null or c <> btrim(coalesce(p_code, '')) then raise exception 'Code does not match. Ask the renter to open the booking and show the code again.'; end if;
    update public.bookings set status = 'handed', handed_at = now() where id = b.id;
    insert into public.messages(thread, sender, text) values (t, null,
      'Handover confirmed by code. ' || coalesce(b.title, 'The item') || ' is now with the renter until ' || to_char(b.end_date, 'Dy FMDD Mon') || '.');
    return 'handed';
  elsif p_action = 'return' then
    if b.owner <> me or b.status <> 'handed' then raise exception 'This booking cannot be marked returned'; end if;
    update public.bookings set status = 'returned', done_at = now() where id = b.id;
    insert into public.messages(thread, sender, text) values (t, null, 'Returned. The listing is available again. Please leave a review.');
    return 'returned';
  end if;
  raise exception 'Unknown action';
end $$;

-- Phone numbers of members you have an accepted booking with.
create or replace function public.linked_contacts() returns table(num bigint, phone text)
language sql stable security definer set search_path = '' as $$
  select p.num, v.phone from public.profiles p join public.profile_private v on v.id = p.id
  where p.id in (select case when b.renter = auth.uid() then b.owner else b.renter end from public.bookings b
                 where (b.renter = auth.uid() or b.owner = auth.uid()) and b.status in ('accepted','handed','returned'))
$$;

-- ============ 7. Chat rules enforced on the server ============
create or replace function public.trg_message_before() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.sender is not null and public.is_blocked_text(new.text) then
    raise exception 'Please keep phone numbers, WhatsApp and outside payments out of chat. GearLink can only protect and help with what happens inside the app.';
  end if;
  return new;
end $$;
create trigger message_before before insert on public.messages for each row execute function public.trg_message_before();

create or replace function public.trg_message_after() returns trigger
language plpgsql security definer set search_path = '' as $$
declare t public.threads; l public.listings; busy public.bookings; td date := public.kampala_today(); m text;
begin
  if new.sender is null then return new; end if;
  select * into t from public.threads where id = new.thread;
  if t.listing is null or new.sender <> t.a then return new; end if;
  if new.text !~* '(availab|free[[:>:]]|still there)' then return new; end if;
  select * into l from public.listings where id = t.listing;
  if not found then return new; end if;
  select * into busy from public.bookings x where x.listing = l.id
    and (x.status = 'handed' or (x.status = 'accepted' and x.start_date <= td and td <= x.end_date)) limit 1;
  m := case
    when l.paused then 'GearLink check: this listing is paused by the owner.'
    when busy.id is not null then 'GearLink check: "' || l.title || '" is not available at the moment. It is booked until '
         || to_char(case when busy.status = 'handed' and busy.end_date < td then td else busy.end_date end, 'Dy FMDD Mon') || '.'
    else 'GearLink check: "' || l.title || '" shows as available now. Send a booking request to hold your dates.' end;
  insert into public.messages(thread, sender, text) values (new.thread, null, m);
  return new;
end $$;
create trigger message_after after insert on public.messages for each row execute function public.trg_message_after();

-- ============ 8. Permissions and Row Level Security ============
revoke all on public.listings, public.listing_secrets, public.bookings, public.booking_codes, public.threads,
              public.messages, public.thread_reads, public.vouches, public.reviews, public.reports, public.listing_busy
  from anon, authenticated;
grant select on public.listings to anon, authenticated;
grant insert, update, delete on public.listings to authenticated;
grant select, insert, update, delete on public.listing_secrets to authenticated;
grant select on public.bookings, public.booking_codes, public.threads, public.listing_busy to authenticated;
grant select, insert on public.messages to authenticated;
grant select, insert, update on public.thread_reads to authenticated;
grant select, insert, delete on public.vouches to authenticated;
grant select, insert on public.reviews to authenticated;
grant insert on public.reports to authenticated;
grant usage, select on all sequences in schema public to anon, authenticated;
grant execute on function public.request_booking(bigint, date, int, text) to authenticated;
grant execute on function public.booking_act(bigint, text, text) to authenticated;
grant execute on function public.open_thread(uuid, bigint) to authenticated;
grant execute on function public.linked_contacts() to authenticated;
revoke execute on function public.sync_flags(uuid), public.trg_flags_private(), public.trg_flags_profile() from public, anon, authenticated;

alter table public.listings        enable row level security;
alter table public.listing_secrets enable row level security;
alter table public.bookings        enable row level security;
alter table public.booking_codes   enable row level security;
alter table public.threads         enable row level security;
alter table public.messages        enable row level security;
alter table public.thread_reads    enable row level security;
alter table public.vouches         enable row level security;
alter table public.reviews         enable row level security;
alter table public.reports         enable row level security;

create policy "listings read"   on public.listings for select to anon, authenticated using (true);
create policy "listings insert" on public.listings for insert to authenticated with check (owner = auth.uid() and public.is_registered(auth.uid()));
create policy "listings update" on public.listings for update to authenticated using (owner = auth.uid()) with check (owner = auth.uid());
create policy "listings delete" on public.listings for delete to authenticated using (owner = auth.uid());

create policy "secrets own" on public.listing_secrets for all to authenticated using (owner = auth.uid()) with check (owner = auth.uid());

create policy "bookings read" on public.bookings for select to authenticated using (renter = auth.uid() or owner = auth.uid());
create policy "codes renter"  on public.booking_codes for select to authenticated
  using (exists (select 1 from public.bookings b where b.id = booking and b.renter = auth.uid()));

create policy "threads read" on public.threads for select to authenticated using (a = auth.uid() or b = auth.uid());
create policy "messages read" on public.messages for select to authenticated
  using (exists (select 1 from public.threads t where t.id = thread and (t.a = auth.uid() or t.b = auth.uid())));
create policy "messages insert" on public.messages for insert to authenticated
  with check (sender = auth.uid() and exists (select 1 from public.threads t where t.id = thread and (t.a = auth.uid() or t.b = auth.uid())));
create policy "reads own" on public.thread_reads for all to authenticated using (uid = auth.uid()) with check (uid = auth.uid());

create policy "vouches read"   on public.vouches for select to authenticated using (true);
create policy "vouches insert" on public.vouches for insert to authenticated
  with check (from_user = auth.uid() and public.done_with(auth.uid(), to_user));
create policy "vouches delete" on public.vouches for delete to authenticated using (from_user = auth.uid());
create policy "reviews read"   on public.reviews for select to authenticated using (true);
create policy "reviews insert" on public.reviews for insert to authenticated
  with check (from_user = auth.uid() and exists (select 1 from public.bookings b where b.id = booking and b.status = 'returned'
     and ((b.renter = auth.uid() and b.owner = to_user) or (b.owner = auth.uid() and b.renter = to_user))));
create policy "reports insert" on public.reports for insert to authenticated with check (reporter = auth.uid());

-- Profiles and private details (re-applied so everything is consistent).
grant select, update on public.profiles to authenticated;
grant select, insert, update on public.profile_private to authenticated;
alter table public.profiles        enable row level security;
alter table public.profile_private enable row level security;
drop policy if exists "profiles read"   on public.profiles;
drop policy if exists "profiles update" on public.profiles;
drop policy if exists "profiles insert" on public.profiles;
drop policy if exists "private own"     on public.profile_private;
create policy "profiles read"   on public.profiles for select to authenticated using (true);
create policy "profiles update" on public.profiles for update to authenticated using (id = auth.uid()) with check (id = auth.uid());
create policy "private own"     on public.profile_private for all to authenticated using (id = auth.uid()) with check (id = auth.uid());
-- Members may not set the registration flags themselves.
revoke update on public.profiles from authenticated;
grant update (name, region, photo_url) on public.profiles to authenticated;

-- ============ 9. Realtime ============
do $$ begin
  begin alter publication supabase_realtime add table public.messages; exception when others then null; end;
  begin alter publication supabase_realtime add table public.bookings; exception when others then null; end;
  begin alter publication supabase_realtime add table public.listings; exception when others then null; end;
end $$;

-- ============ 10. Photo storage ============
insert into storage.buckets (id, name, public) values ('listing-photos','listing-photos', true) on conflict (id) do update set public = true;
insert into storage.buckets (id, name, public) values ('avatars','avatars', true)               on conflict (id) do update set public = true;
insert into storage.buckets (id, name, public) values ('id-photos','id-photos', false)          on conflict (id) do update set public = false;

drop policy if exists "public photos read" on storage.objects;
drop policy if exists "own photos write"   on storage.objects;
drop policy if exists "own photos update"  on storage.objects;
drop policy if exists "own photos delete"  on storage.objects;
drop policy if exists "own id read"        on storage.objects;
create policy "public photos read" on storage.objects for select using (bucket_id in ('listing-photos','avatars'));
create policy "own photos write"   on storage.objects for insert to authenticated
  with check (bucket_id in ('listing-photos','avatars','id-photos') and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own photos update"  on storage.objects for update to authenticated
  using (bucket_id in ('listing-photos','avatars','id-photos') and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own photos delete"  on storage.objects for delete to authenticated
  using (bucket_id in ('listing-photos','avatars','id-photos') and (storage.foldername(name))[1] = auth.uid()::text);
create policy "own id read"        on storage.objects for select to authenticated
  using (bucket_id = 'id-photos' and (storage.foldername(name))[1] = auth.uid()::text);
