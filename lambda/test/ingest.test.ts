import { describe, expect, it, vi } from "vitest";
import { runIngestion } from "../src/ingest.js";
import type { ObjectStore } from "../src/storage.js";
import { CAPE_TOWN, JOHANNESBURG, sampleResponse } from "./fixtures.js";

const RANGE = { startDate: "2025-01-01", endDate: "2025-01-01" };
const NOW = new Date("2026-12-11T01:00:00Z");

function memoryStore(): ObjectStore & { files: Map<string, string> } {
  const files = new Map<string, string>();
  return {
    files,
    put: (key, body) => {
      files.set(key, body);
      return Promise.resolve(`memory://${key}`);
    },
  };
}

describe("runIngestion", () => {
  it("fetches and stores every city", async () => {
    const store = memoryStore();
    const summary = await runIngestion({
      cities: [JOHANNESBURG, CAPE_TOWN],
      range: RANGE,
      rawPrefix: "raw/open_meteo",
      store,
      fetchWeather: () => Promise.resolve(sampleResponse()),
      now: NOW,
    });

    expect(summary.ingestDate).toBe("2026-12-11");
    expect(summary.hoursPerCity).toBe(24);
    expect([...store.files.keys()]).toEqual([
      "raw/open_meteo/ingest_date=2026-12-11/johannesburg_2025-01-01_2025-01-01.json",
      "raw/open_meteo/ingest_date=2026-12-11/cape_town_2025-01-01_2025-01-01.json",
    ]);
  });

  it("keeps going when one city fails, then fails the run naming it", async () => {
    const store = memoryStore();
    const fetchWeather = vi
      .fn()
      .mockRejectedValueOnce(new Error("HTTP 503"))
      .mockResolvedValueOnce(sampleResponse());

    await expect(
      runIngestion({
        cities: [JOHANNESBURG, CAPE_TOWN],
        range: RANGE,
        rawPrefix: "raw/open_meteo",
        store,
        fetchWeather,
        now: NOW,
      }),
    ).rejects.toThrow(/johannesburg: HTTP 503/);
    expect(store.files.size).toBe(1); // Cape Town was still written
  });
});
