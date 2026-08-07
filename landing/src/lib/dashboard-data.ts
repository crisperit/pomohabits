import type { SupabaseClient } from "@supabase/supabase-js";

/** Cloudflare's request timezone is not always populated (workerd dev server,
 * requests that bypass the edge), so a .pl audience gets a sane fallback
 * instead of the server's UTC day boundary. */
const DEFAULT_TIMEZONE = "Europe/Warsaw";

/** Matches `list_focus_sessions(p_limit)`'s own clamp (see
 * `supabase/migrations/20260728115038_focus_sessions_and_stats.sql`) and the
 * Flutter app's `insightsSessionsProvider` (`lib/features/insights/insights_controller.dart`),
 * which is the definition this module mirrors so the two surfaces cannot disagree. */
const SESSION_FETCH_LIMIT = 100;

export type DashboardRange = "today" | "7d" | "30d" | "all";

/** Falls back to "today" for anything unrecognised -- a URL param is user
 * input and must never throw. */
export function parseRange(value: string | null): DashboardRange {
  return value === "7d" || value === "30d" || value === "all" ? value : "today";
}

/** One label bucket of sessions. `label: null` is the "no label" bucket --
 * translated by the caller, not here (this module returns data, not copy). */
export interface DashboardSessionGroup {
  label: string | null;
  sessionCount: number;
  totalSeconds: number;
}

export interface DashboardHabit {
  id: string;
  name: string;
  completionCount: number;
  lastCompletedAt: string | null;
  completedToday: boolean;
}

export interface DashboardData {
  range: DashboardRange;
  timezone: string;
  focusTimeSeconds: number;
  sessionCount: number;
  habitsCompletedToday: number;
  sessionGroups: DashboardSessionGroup[];
  /** True once the fetched (unfiltered) session count hits SESSION_FETCH_LIMIT --
   * the UI must state this ceiling literally rather than silently applying it. */
  sessionsAtLimit: boolean;
  habits: DashboardHabit[];
}

export type DashboardResult = { ok: true; data: DashboardData } | { ok: false; error: string };

interface FocusSessionRow {
  started_at: string;
  ended_at: string;
  focus_task_label: string | null;
}

interface HabitStatRow {
  habit_id: string;
  completion_count: number | string;
  last_completed_at: string | null;
}

interface ListHabitRow {
  id: string;
  name: string;
  completed_today: boolean;
}

/** Reads the Cloudflare-populated request timezone (`Astro.request.cf.timezone`,
 * see `src/env.d.ts`), falling back to Europe/Warsaw when absent. */
export function resolveTimezone(request: Request): string {
  return request.cf?.timezone ?? DEFAULT_TIMEZONE;
}

/** YYYY-MM-DD for `date` as seen in `timeZone` -- used to compare calendar
 * days without hand-rolling UTC-offset math (mirrors the Flutter app's
 * `_isSameLocalDay`, just anchored to the request's timezone instead of the
 * device's). */
function dayKey(date: Date, timeZone: string): string {
  return new Intl.DateTimeFormat("en-CA", { timeZone, year: "numeric", month: "2-digit", day: "2-digit" }).format(date);
}

function secondsBetween(startedAt: string, endedAt: string): number {
  return Math.max(0, (new Date(endedAt).getTime() - new Date(startedAt).getTime()) / 1000);
}

/** Rolling window ending at `now` (not a calendar week/month), cutoff instant
 * included -- matches the Flutter app's `_filterRolling`. */
function filterRolling(sessions: FocusSessionRow[], now: Date, days: number): FocusSessionRow[] {
  const cutoff = now.getTime() - days * 24 * 60 * 60 * 1000;
  return sessions.filter((s) => new Date(s.started_at).getTime() >= cutoff);
}

export function filterSessionsByRange(
  sessions: FocusSessionRow[],
  range: DashboardRange,
  timezone: string,
  now: Date,
): FocusSessionRow[] {
  switch (range) {
    case "today": {
      const todayKey = dayKey(now, timezone);
      return sessions.filter((s) => dayKey(new Date(s.started_at), timezone) === todayKey);
    }
    case "7d":
      return filterRolling(sessions, now, 7);
    case "30d":
      return filterRolling(sessions, now, 30);
    case "all":
      return sessions;
  }
}

/** Groups by `focus_task_label` (null/empty share one bucket), newest group
 * first -- matches the Flutter app's `groupSessionsByLabel`. `sessions` is
 * assumed newest-first (the RPC's own order), so a bucket's first row is its
 * most recent session. */
export function groupSessionsByLabel(sessions: FocusSessionRow[]): DashboardSessionGroup[] {
  const buckets = new Map<string | null, FocusSessionRow[]>();
  for (const session of sessions) {
    const key = session.focus_task_label && session.focus_task_label.trim() !== "" ? session.focus_task_label : null;
    const bucket = buckets.get(key);
    if (bucket) {
      bucket.push(session);
    } else {
      buckets.set(key, [session]);
    }
  }

  return Array.from(buckets.entries())
    .sort(([, a], [, b]) => new Date(b[0].started_at).getTime() - new Date(a[0].started_at).getTime())
    .map(([label, rows]) => ({
      label,
      sessionCount: rows.length,
      totalSeconds: rows.reduce((total, row) => total + secondsBetween(row.started_at, row.ended_at), 0),
    }));
}

function toCompletionCount(value: number | string): number {
  return typeof value === "number" ? value : parseInt(value, 10);
}

/** Formats a duration as `4h 25m` / `25m`, the compact ascii style used for
 * both locales (the copy list has no localized unit strings for it). */
export function formatDuration(totalSeconds: number): string {
  const totalMinutes = Math.floor(totalSeconds / 60);
  const hours = Math.floor(totalMinutes / 60);
  const minutes = totalMinutes % 60;
  return hours > 0 ? `${hours}h ${minutes}m` : `${minutes}m`;
}

/** Fetches the three dashboard RPCs concurrently and logs whichever of them
 * errored, so a Cloudflare Workers log always has the real cause instead of
 * just the generic error the UI shows. */
async function fetchDashboardRpcs(supabase: SupabaseClient, timezone: string) {
  const [sessionsRes, statsRes, habitsRes] = await Promise.all([
    supabase.rpc("list_focus_sessions", { p_limit: SESSION_FETCH_LIMIT }),
    supabase.rpc("habit_stats"),
    supabase.rpc("list_habits", { p_timezone: timezone }),
  ]);

  if (sessionsRes.error) console.error("[dashboard] list_focus_sessions failed:", sessionsRes.error);
  if (statsRes.error) console.error("[dashboard] habit_stats failed:", statsRes.error);
  if (habitsRes.error) console.error("[dashboard] list_habits failed:", habitsRes.error);

  return [sessionsRes, statsRes, habitsRes] as const;
}

/** Single entry point a dashboard page awaits: fetches the three RPCs,
 * resolves range + timezone from the request, and returns either the
 * aggregated view data or an error the page can render as a distinct error
 * panel (never silently emptied). */
export async function loadDashboard(supabase: SupabaseClient, url: URL, request: Request): Promise<DashboardResult> {
  const range = parseRange(url.searchParams.get("range"));
  const timezone = resolveTimezone(request);

  let [sessionsRes, statsRes, habitsRes] = await fetchDashboardRpcs(supabase, timezone);
  if (sessionsRes.error || statsRes.error || habitsRes.error) {
    // ponytail: retry x1 no backoff; if logs show root cause (e.g. JWT refresh race), fix at source and drop retry.
    [sessionsRes, statsRes, habitsRes] = await fetchDashboardRpcs(supabase, timezone);
  }

  if (sessionsRes.error) return { ok: false, error: sessionsRes.error.message };
  if (statsRes.error) return { ok: false, error: statsRes.error.message };
  if (habitsRes.error) return { ok: false, error: habitsRes.error.message };

  const sessions = (sessionsRes.data ?? []) as FocusSessionRow[];
  const stats = (statsRes.data ?? []) as HabitStatRow[];
  const habitRows = (habitsRes.data ?? []) as ListHabitRow[];

  const now = new Date();
  const filtered = filterSessionsByRange(sessions, range, timezone, now);
  const statsByHabitId = new Map(stats.map((s) => [s.habit_id, s]));

  const habits: DashboardHabit[] = habitRows.map((habit) => {
    const stat = statsByHabitId.get(habit.id);
    return {
      id: habit.id,
      name: habit.name,
      completionCount: stat ? toCompletionCount(stat.completion_count) : 0,
      lastCompletedAt: stat?.last_completed_at ?? null,
      completedToday: habit.completed_today,
    };
  });

  return {
    ok: true,
    data: {
      range,
      timezone,
      focusTimeSeconds: filtered.reduce((total, s) => total + secondsBetween(s.started_at, s.ended_at), 0),
      sessionCount: filtered.length,
      habitsCompletedToday: habits.filter((h) => h.completedToday).length,
      sessionGroups: groupSessionsByLabel(filtered),
      sessionsAtLimit: sessions.length >= SESSION_FETCH_LIMIT,
      habits,
    },
  };
}
