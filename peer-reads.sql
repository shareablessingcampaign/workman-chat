-- Run once in Supabase SQL Editor: lets a chat show "Seen" ticks.
create or replace function public.peer_reads()
returns setof public.thread_reads
language sql security definer stable set search_path = public as $$
  select r.* from public.thread_reads r
  join public.threads t on t.id = r.thread
  where r.uid <> auth.uid() and (t.a = auth.uid() or t.b = auth.uid())
$$;
grant execute on function public.peer_reads() to authenticated;
