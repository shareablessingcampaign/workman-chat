-- Run once in the Supabase SQL Editor. Lets GearLink staff send a message to a member
-- (for example why a badge request was declined). Members read it in the app.
create table if not exists public.notices (
  id bigint generated always as identity primary key,
  uid uuid not null references auth.users(id) on delete cascade,
  title text not null,
  body text not null,
  created_at timestamptz not null default now(),
  seen boolean not null default false
);
alter table public.notices enable row level security;
drop policy if exists notices_read_own on public.notices;
create policy notices_read_own on public.notices for select to authenticated using (uid = auth.uid());
drop policy if exists notices_mark_own on public.notices;
create policy notices_mark_own on public.notices for update to authenticated using (uid = auth.uid()) with check (uid = auth.uid());
revoke all on public.notices from anon, authenticated;
grant select on public.notices to authenticated;
grant update (seen) on public.notices to authenticated;

create or replace function public.send_notice(p_uid uuid, p_title text, p_body text, p_clear boolean default false)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(public.is_admin(), false) then raise exception 'Not allowed'; end if;
  insert into public.notices(uid, title, body) values (p_uid, left(p_title, 120), left(p_body, 600));
  if p_clear then delete from public.badge_requests where uid = p_uid; end if;
end $$;
grant execute on function public.send_notice(uuid, text, text, boolean) to authenticated;
