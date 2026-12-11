/** Dates are plain ISO calendar dates (YYYY-MM-DD) in South African time. */

export const TIMEZONE = "Africa/Johannesburg";

/** Longest range a single invocation may request, to keep one run well inside the Lambda timeout. */
export const MAX_RANGE_DAYS = 366;

export interface DateRange {
  startDate: string;
  endDate: string;
}

const ISO_DATE = /^\d{4}-\d{2}-\d{2}$/;
const MS_PER_DAY = 86_400_000;

export function isIsoDate(value: string): boolean {
  if (!ISO_DATE.test(value)) return false;
  const parsed = new Date(`${value}T00:00:00Z`);
  return !Number.isNaN(parsed.getTime()) && parsed.toISOString().startsWith(value);
}

/** Today's calendar date in South Africa, whatever the machine's own timezone is. */
export function todayInSouthAfrica(now: Date): string {
  // en-CA formats dates as YYYY-MM-DD.
  return new Intl.DateTimeFormat("en-CA", { timeZone: TIMEZONE }).format(now);
}

export function addDays(isoDate: string, days: number): string {
  const date = new Date(`${isoDate}T00:00:00Z`);
  return new Date(date.getTime() + days * MS_PER_DAY).toISOString().slice(0, 10);
}

/** Whole days from `from` to `to` (positive when `to` is later). */
export function daysBetween(from: string, to: string): number {
  return Math.round((Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / MS_PER_DAY);
}

/**
 * Work out which days to fetch.
 *
 * With no dates (the normal scheduled run) we fetch yesterday, which is the
 * latest complete day. A backfill passes both dates explicitly.
 */
export function resolveDateRange(requested: Partial<DateRange>, now: Date): DateRange {
  const { startDate, endDate } = requested;
  if (startDate === undefined && endDate === undefined) {
    const yesterday = addDays(todayInSouthAfrica(now), -1);
    return { startDate: yesterday, endDate: yesterday };
  }
  if (startDate === undefined || endDate === undefined) {
    throw new Error("Pass both startDate and endDate, or neither.");
  }
  for (const value of [startDate, endDate]) {
    if (!isIsoDate(value)) throw new Error(`"${value}" is not a valid YYYY-MM-DD date.`);
  }
  const span = daysBetween(startDate, endDate) + 1;
  if (span < 1) throw new Error("startDate must be on or before endDate.");
  if (span > MAX_RANGE_DAYS) {
    throw new Error(`A single run can fetch at most ${MAX_RANGE_DAYS} days (asked for ${span}).`);
  }
  if (endDate >= todayInSouthAfrica(now)) {
    throw new Error("endDate must be in the past: today is not complete yet.");
  }
  return { startDate, endDate };
}
