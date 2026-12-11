import { describe, expect, it } from "vitest";
import { buildRawRecord, rawObjectKey, serialise } from "../src/rawRecord.js";
import { JOHANNESBURG, sampleResponse } from "./fixtures.js";

const RANGE = { startDate: "2025-01-01", endDate: "2025-01-31" };

describe("rawObjectKey", () => {
  it("puts files in a Hive-style ingest_date partition", () => {
    expect(rawObjectKey("raw/open_meteo", "2026-12-11", JOHANNESBURG, RANGE)).toBe(
      "raw/open_meteo/ingest_date=2026-12-11/johannesburg_2025-01-01_2025-01-31.json",
    );
  });
});

describe("buildRawRecord", () => {
  it("combines city metadata with the API payload", () => {
    const ingestedAt = new Date("2026-12-11T01:00:00Z");
    const record = buildRawRecord(JOHANNESBURG, RANGE, sampleResponse(), ingestedAt);
    expect(record).toMatchObject({
      source: "open-meteo",
      city: "johannesburg",
      province: "Gauteng",
      latitude: -26.2041,
      grid_latitude: -26.186293,
      elevation_m: 1749,
      start_date: "2025-01-01",
      end_date: "2025-01-31",
      ingested_at: "2026-12-11T01:00:00.000Z",
    });
    expect(record.hourly.time).toHaveLength(24);
  });
});

describe("serialise", () => {
  it("writes one JSON object on one line (JSON Lines)", () => {
    const text = serialise(buildRawRecord(JOHANNESBURG, RANGE, sampleResponse(), new Date()));
    expect(text.endsWith("\n")).toBe(true);
    expect(text.trimEnd().includes("\n")).toBe(false);
    expect(JSON.parse(text).city).toBe("johannesburg");
  });
});
