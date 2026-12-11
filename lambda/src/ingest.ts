/** The ingestion use case: fetch every city for a date range and land it in the raw zone. */
import type { City } from "./cities.js";
import { todayInSouthAfrica, type DateRange } from "./dateRange.js";
import type { OpenMeteoResponse } from "./openMeteo.js";
import { buildRawRecord, rawObjectKey, serialise } from "./rawRecord.js";
import type { ObjectStore } from "./storage.js";

export interface IngestDependencies {
  cities: readonly City[];
  range: DateRange;
  rawPrefix: string;
  store: ObjectStore;
  fetchWeather: (city: City, range: DateRange) => Promise<OpenMeteoResponse>;
  now: Date;
  log?: (message: string) => void;
}

export interface IngestSummary {
  ingestDate: string;
  range: DateRange;
  hoursPerCity: number;
  written: string[];
}

/**
 * Fetch and store each city in turn (Open-Meteo is a free service, so we stay polite
 * and sequential). One city failing does not stop the others; we report all failures
 * at the end and fail the run, so the Lambda's retry and alarms kick in.
 */
export async function runIngestion(deps: IngestDependencies): Promise<IngestSummary> {
  const { cities, range, rawPrefix, store, fetchWeather, now } = deps;
  const log = deps.log ?? (() => undefined);
  const ingestDate = todayInSouthAfrica(now);
  const written: string[] = [];
  const failures: string[] = [];
  let hoursPerCity = 0;

  for (const city of cities) {
    try {
      const response = await fetchWeather(city, range);
      const record = buildRawRecord(city, range, response, now);
      const key = rawObjectKey(rawPrefix, ingestDate, city, range);
      written.push(await store.put(key, serialise(record), "application/json"));
      hoursPerCity = response.hourly.time.length;
      log(`Stored ${hoursPerCity} hours for ${city.slug}`);
    } catch (error) {
      failures.push(`${city.slug}: ${error instanceof Error ? error.message : String(error)}`);
    }
  }

  if (failures.length > 0) {
    throw new Error(`Ingestion failed for ${failures.length} city/cities:\n${failures.join("\n")}`);
  }
  return { ingestDate, range, hoursPerCity, written };
}
