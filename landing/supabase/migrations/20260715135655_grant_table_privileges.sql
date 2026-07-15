-- =============================================================================
-- Pomohabits: grant table privileges to authenticated and service_role
--
-- All five habit RPCs (list_habits, add_habit, complete_habit, update_habit,
-- delete_habit) are security invoker: they run with the calling role's own
-- table privileges, not the function owner's. Until now, no migration ever
-- granted table privileges explicitly; the authenticated role could read and
-- write public.habits and public.habit_completions only because Supabase
-- applies default privileges at table-creation time.
--
-- On 2026-07-15, a free-tier project pause and restore did not carry those
-- default privileges over. The first authenticated call after the restore
-- failed with "permission denied for table habits" inside list_habits, since
-- the role had no privileges left to invoke with.
--
-- These grants make the required privileges part of the schema itself, so a
-- future pause/restore (or a fresh project) cannot lose them again. Row-level
-- security stays the enforcement layer for per-user access; these grants only
-- restore the table-level access the RPCs need to reach RLS in the first place.
--
-- GRANT is naturally idempotent (re-running it is a no-op), so no existence
-- guards are needed here.
-- =============================================================================

-- authenticated: matches what each RPC does on the caller's behalf ------------
-- habits: list_habits selects, add_habit inserts, update_habit updates,
--         delete_habit deletes.
-- habit_completions: complete_habit inserts, list_habits selects (via the
--   completed_today / completed_ever exists() checks). No update or delete is
--   ever performed on habit_completions by any RPC; the cascade FK that removes
--   completions on habit delete runs with the deleting statement's owner
--   rights and needs no separate grant.

grant select, insert, update, delete on table public.habits to authenticated;
grant select, insert on table public.habit_completions to authenticated;

-- service_role: mirrors the platform default so dashboard and service tooling
-- keep working across restores.

grant all on table public.habits, public.habit_completions to service_role;
