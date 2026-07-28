-- =============================================================================
-- Pomohabits: focus_sessions table and read RPCs for session history + habit stats
--
-- Phase 1 of session-and-habit-insights (roadmap S-13; PRD v7 FR-020, FR-021,
-- FR-022, US-04). Adds the write-only-once store for focus-session history and
-- the three read paths the Insights surface needs. Nothing in this migration
-- touches list_habits, add_habit, complete_habit, update_habit, delete_habit,
-- or the MCP Edge Function.
--
-- Focus sessions persisted nowhere before this: FocusSessionState was
-- in-memory only and reset on every app start. habit_completions already
-- existed (S-04) and already carries the index a per-habit aggregate wants;
-- habit_stats() is a pure read over data already on disk.
--
-- Read-only guarantee (FR-020): focus_sessions gets exactly two RLS
-- policies, select and insert. No update or delete policy is created, so the
-- database itself refuses any edit or delete of session history -- this is
-- enforced here, not left to the client UI.
--
-- Grants are not optional (lesson from 20260715135655_grant_table_privileges.sql):
-- a Supabase pause/restore can drop implicit table grants, breaking security
-- invoker RPCs with "permission denied for table". This migration ships its
-- own explicit grants alongside the table so a future restore cannot lose them.
--
-- Idempotency: create table/index "if not exists", drop policy "if exists"
-- before create policy, create or replace function, GRANT is naturally
-- idempotent -- matches the house style of
-- 20260619125458_add_update_delete_habit_rpcs.sql and
-- 20260715135655_grant_table_privileges.sql.
-- =============================================================================

-- Table -------------------------------------------------------------------

create table if not exists public.focus_sessions (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid not null references auth.users(id) on delete cascade,
  started_at        timestamptz not null,
  ended_at          timestamptz not null,
  planned_seconds   integer not null check (planned_seconds > 0),
  completed         boolean not null,
  -- Denormalized from the S-12 focus-task-label provider at record time.
  -- 80-char cap matches the grapheme cap already enforced client-side.
  focus_task_label  text check (focus_task_label is null or char_length(focus_task_label) <= 80),
  created_at        timestamptz not null default now(),
  check (ended_at >= started_at)
);

-- Serves the only query shape the surface issues: a user's sessions,
-- newest first.
create index if not exists focus_sessions_user_id_started_at_idx
  on public.focus_sessions(user_id, started_at desc);

-- RLS -----------------------------------------------------------------------

alter table public.focus_sessions enable row level security;

drop policy if exists "focus_sessions: owner can select" on public.focus_sessions;
create policy "focus_sessions: owner can select" on public.focus_sessions
  for select using (auth.uid() = user_id);

drop policy if exists "focus_sessions: owner can insert" on public.focus_sessions;
create policy "focus_sessions: owner can insert" on public.focus_sessions
  for insert with check (auth.uid() = user_id);

-- Deliberately no update or delete policy: FR-020's read-only guarantee
-- for session history is enforced by the database, not by the client UI.

-- Grants ----------------------------------------------------------------------

grant select, insert on table public.focus_sessions to authenticated;
grant all on table public.focus_sessions to service_role;

-- RPCs ------------------------------------------------------------------------

-- record_focus_session: inserts one session row for the caller and returns
-- its id. Called fire-and-forget from the focus controller at phase end.
create or replace function public.record_focus_session(
  p_started_at         timestamptz,
  p_ended_at           timestamptz,
  p_planned_seconds    integer,
  p_completed          boolean,
  p_focus_task_label   text default null
)
returns uuid
language plpgsql
security invoker
set search_path = public
as $$
declare
  inserted_id uuid;
begin
  if auth.uid() is null then
    raise exception 'record_focus_session requires an authenticated session';
  end if;
  insert into public.focus_sessions (
    user_id, started_at, ended_at, planned_seconds, completed, focus_task_label
  )
  values (
    auth.uid(), p_started_at, p_ended_at, p_planned_seconds, p_completed, p_focus_task_label
  )
  returning id into inserted_id;
  return inserted_id;
end;
$$;

-- list_focus_sessions: the caller's sessions, newest first. p_limit is
-- clamped to [1, 500] so a client cannot request an unbounded scan.
create or replace function public.list_focus_sessions(p_limit integer default 100)
returns table (
  id                uuid,
  started_at        timestamptz,
  ended_at          timestamptz,
  planned_seconds   integer,
  completed         boolean,
  focus_task_label  text
)
language sql
security invoker
set search_path = public
as $$
  select
    s.id,
    s.started_at,
    s.ended_at,
    s.planned_seconds,
    s.completed,
    s.focus_task_label
  from public.focus_sessions s
  where s.user_id = auth.uid()
  order by s.started_at desc
  limit least(greatest(p_limit, 1), 500);
$$;

-- habit_stats: all-time completion count and last-completed timestamp per
-- habit, scoped to the caller. The left join is load-bearing: it is what
-- makes a never-completed habit return a 0/null row instead of being absent
-- from the result, which is exactly the failure US-04's acceptance criteria
-- call out. An inner join would silently drop those habits.
create or replace function public.habit_stats()
returns table (
  habit_id            uuid,
  completion_count    bigint,
  last_completed_at   timestamptz
)
language sql
security invoker
set search_path = public
as $$
  select
    h.id as habit_id,
    count(c.id) as completion_count,
    max(c.completed_at) as last_completed_at
  from public.habits h
  left join public.habit_completions c
    on c.habit_id = h.id and c.user_id = auth.uid()
  where h.user_id = auth.uid()
  group by h.id;
$$;

-- Grants (mirrors every existing habit RPC's grant execute to authenticated) --

grant execute on function public.record_focus_session(timestamptz, timestamptz, integer, boolean, text) to authenticated;
grant execute on function public.list_focus_sessions(integer) to authenticated;
grant execute on function public.habit_stats() to authenticated;
