import { describe, expect, it } from "vitest";
import {
  addDays,
  daysBetween,
  isIsoDate,
  resolveDateRange,
  todayInSouthAfrica,
} from "../src/dateRange.js";

// 23:30 UTC on 10 Dec is already 01:30 on 11 Dec in South Africa (UTC+2).
const LATE_EVENING_UTC = new Date("2026-12-10T23:30:00Z");

describe("isIsoDate", () => {
  it.each(["2025-01-01", "2024-02-29"])("accepts %s", (value) => {
    expect(isIsoDate(value)).toBe(true);
  });

  it.each(["2025-1-1", "2025-02-30", "2023-02-29", "yesterday", ""])("rejects %s", (value) => {
    expect(isIsoDate(value)).toBe(false);
  });
});

describe("date arithmetic", () => {
  it("uses the South African calendar date, not UTC", () => {
    expect(todayInSouthAfrica(LATE_EVENING_UTC)).toBe("2026-12-11");
  });

  it("adds days across month and year ends", () => {
    expect(addDays("2025-12-31", 1)).toBe("2026-01-01");
    expect(addDays("2025-03-01", -1)).toBe("2025-02-28");
  });

  it("counts days between dates", () => {
    expect(daysBetween("2025-01-01", "2025-12-31")).toBe(364);
    expect(daysBetween("2025-01-02", "2025-01-01")).toBe(-1);
  });
});

describe("resolveDateRange", () => {
  it("defaults to yesterday in South Africa", () => {
    expect(resolveDateRange({}, LATE_EVENING_UTC)).toEqual({
      startDate: "2026-12-10",
      endDate: "2026-12-10",
    });
  });

  it("returns an explicit backfill range unchanged", () => {
    const range = { startDate: "2025-01-01", endDate: "2025-12-31" };
    expect(resolveDateRange(range, LATE_EVENING_UTC)).toEqual(range);
  });

  it("rejects a range with only one end", () => {
    expect(() => resolveDateRange({ startDate: "2025-01-01" }, LATE_EVENING_UTC)).toThrow(
      /both startDate and endDate/,
    );
  });

  it("rejects reversed, too long, malformed and incomplete ranges", () => {
    const now = LATE_EVENING_UTC;
    expect(() => resolveDateRange({ startDate: "2025-02-01", endDate: "2025-01-01" }, now)).toThrow(
      /on or before/,
    );
    expect(() => resolveDateRange({ startDate: "2023-01-01", endDate: "2025-01-01" }, now)).toThrow(
      /at most/,
    );
    expect(() => resolveDateRange({ startDate: "2025-13-01", endDate: "2025-12-01" }, now)).toThrow(
      /not a valid/,
    );
    expect(() => resolveDateRange({ startDate: "2026-12-01", endDate: "2026-12-11" }, now)).toThrow(
      /in the past/,
    );
  });
});
