import { test, expect } from "@playwright/test";
import { parseRange, filterSessionsByRange, groupSessionsByLabel, formatDuration } from "../src/lib/dashboard-data";

test("parseRange accepts each valid range value", () => {
  expect(parseRange("today")).toBe("today");
  expect(parseRange("7d")).toBe("7d");
  expect(parseRange("30d")).toBe("30d");
  expect(parseRange("all")).toBe("all");
});

test("parseRange falls back to today for hostile input", () => {
  expect(parseRange(null)).toBe("today");
  expect(parseRange("")).toBe("today");
  expect(parseRange("7D")).toBe("today");
  expect(parseRange("'; drop")).toBe("today");
});

test("filterSessionsByRange 'today' includes earlier-today and excludes yesterday", () => {
  const now = new Date("2026-08-05T10:00:00.000Z");
  const sessions = [
    { started_at: "2026-08-05T01:00:00.000Z", ended_at: "2026-08-05T01:30:00.000Z", focus_task_label: "today" },
    { started_at: "2026-08-04T23:00:00.000Z", ended_at: "2026-08-04T23:30:00.000Z", focus_task_label: "yesterday" },
  ];

  const result = filterSessionsByRange(sessions, "today", "UTC", now);

  expect(result).toHaveLength(1);
  expect(result[0].focus_task_label).toBe("today");
});

test("filterSessionsByRange '7d' includes the rolling cutoff instant and excludes just before it", () => {
  const now = new Date("2026-08-05T10:00:00.000Z");
  const sessions = [
    { started_at: "2026-07-29T10:00:00.000Z", ended_at: "2026-07-29T10:05:00.000Z", focus_task_label: "at-cutoff" },
    {
      started_at: "2026-07-29T09:59:59.000Z",
      ended_at: "2026-07-29T10:04:59.000Z",
      focus_task_label: "before-cutoff",
    },
  ];

  const result = filterSessionsByRange(sessions, "7d", "UTC", now);

  expect(result).toHaveLength(1);
  expect(result[0].focus_task_label).toBe("at-cutoff");
});

test("filterSessionsByRange 'all' returns every session unfiltered", () => {
  const now = new Date("2026-08-05T10:00:00.000Z");
  const sessions = [
    { started_at: "2020-01-01T00:00:00.000Z", ended_at: "2020-01-01T00:10:00.000Z", focus_task_label: "old" },
    { started_at: "2026-08-05T09:00:00.000Z", ended_at: "2026-08-05T09:10:00.000Z", focus_task_label: "recent" },
  ];

  const result = filterSessionsByRange(sessions, "all", "UTC", now);

  expect(result).toHaveLength(2);
});

test("groupSessionsByLabel buckets null and empty labels together and sums seconds", () => {
  const sessions = [
    { started_at: "2026-08-05T09:00:00.000Z", ended_at: "2026-08-05T09:30:00.000Z", focus_task_label: "Deep work" },
    { started_at: "2026-08-05T08:00:00.000Z", ended_at: "2026-08-05T08:20:00.000Z", focus_task_label: null },
    { started_at: "2026-08-05T07:00:00.000Z", ended_at: "2026-08-05T07:10:00.000Z", focus_task_label: "" },
  ];

  const groups = groupSessionsByLabel(sessions);

  const noLabelGroup = groups.find((g) => g.label === null);
  const namedGroup = groups.find((g) => g.label === "Deep work");

  expect(noLabelGroup).toEqual({ label: null, sessionCount: 2, totalSeconds: 1200 + 600 });
  expect(namedGroup).toEqual({ label: "Deep work", sessionCount: 1, totalSeconds: 1800 });
});

test("formatDuration formats zero, sub-hour, and multi-hour durations", () => {
  expect(formatDuration(0)).toBe("0m");
  expect(formatDuration(25 * 60)).toBe("25m");
  expect(formatDuration(4 * 3600 + 25 * 60)).toBe("4h 25m");
});
