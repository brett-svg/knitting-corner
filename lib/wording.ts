// Words and formats shared by every page, matching the iPhone app, so the two never drift.

import type { Project } from "@/lib/mock";

export type ProjectStatus = Project["status"];

// The API keeps Planned/Active/Paused/Completed; people see these.
export const STATUS_LABEL: Record<ProjectStatus, string> = {
  Active: "On the needles",
  Planned: "Planned",
  Paused: "Paused",
  Completed: "Finished",
};

// Working order, as the app groups them.
export const STATUS_ORDER: ProjectStatus[] = ["Active", "Planned", "Paused", "Completed"];

// "YYYY-MM-DD" as the calendar day it names. `new Date("2026-12-24")` would be midnight UTC,
// which shows as Dec 23 west of Greenwich.
export function parseDay(day: string): Date {
  const [y, m, d] = day.slice(0, 10).split("-").map(Number);
  return new Date(y, (m ?? 1) - 1, d ?? 1);
}

// "Dec 24" this year, "Dec 24, 2027" otherwise.
export function formatDay(day: string, now = new Date()): string {
  const date = parseDay(day);
  return date.toLocaleDateString(undefined, {
    month: "short",
    day: "numeric",
    ...(date.getFullYear() === now.getFullYear() ? {} : { year: "numeric" }),
  });
}

export function plural(count: number, one: string, many = `${one}s`): string {
  return `${count.toLocaleString()} ${count === 1 ? one : many}`;
}

// Yarn lengths: "1,260 yds".
export function yards(n: number): string {
  return `${n.toLocaleString()} yds`;
}

// Needle and hook sizes: "US 6 · 4 mm".
export function toolSize(us: string | null, mm: number | null): string {
  return [us, mm == null ? null : `${mm} mm`].filter(Boolean).join(" · ");
}

export const NEEDLE_TYPE_LABEL: Record<string, string> = {
  circular: "Circular",
  interchangeable: "Interchangeable",
  dpn: "Double-pointed",
  straight: "Straight",
};

// The standard sizes the app offers, so both list the same choices.
export const NEEDLE_SIZES: { mm: number; us: string }[] = [
  [2.0, "US 0"], [2.25, "US 1"], [2.75, "US 2"], [3.25, "US 3"], [3.5, "US 4"], [3.75, "US 5"],
  [4.0, "US 6"], [4.5, "US 7"], [5.0, "US 8"], [5.5, "US 9"], [6.0, "US 10"], [6.5, "US 10.5"],
  [8.0, "US 11"], [9.0, "US 13"], [10.0, "US 15"], [12.75, "US 17"], [15.0, "US 19"],
  [19.0, "US 35"], [25.0, "US 50"],
].map(([mm, us]) => ({ mm: mm as number, us: us as string }));

export const HOOK_SIZES: { mm: number; us: string }[] = [
  [2.25, "B/1"], [2.75, "C/2"], [3.25, "D/3"], [3.5, "E/4"], [3.75, "F/5"], [4.0, "G/6"],
  [4.5, "7"], [5.0, "H/8"], [5.5, "I/9"], [6.0, "J/10"], [6.5, "K/10½"], [8.0, "L/11"],
  [9.0, "M/13"], [10.0, "N/15"], [15.0, "P/Q"], [16.0, "Q"], [19.0, "S"],
].map(([mm, us]) => ({ mm: mm as number, us: us as string }));

// Today in the viewer's own time zone, as "YYYY-MM-DD".
export function localToday(now = new Date()): string {
  const pad = (n: number) => String(n).padStart(2, "0");
  return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
}

// A project's picture as a CSS background: its photo when it has one, else its color gradient.
export function projectBackground(p: { hero: string; imageUrl?: string | null }): string {
  return p.imageUrl ? `center / cover no-repeat url("${p.imageUrl}")` : p.hero;
}
