/**
 * The raw-zone file format. One JSON object per city per request, written on a
 * single line so it is valid JSON Lines (what the Glue crawler and Spark expect).
 * We keep Open-Meteo's column-per-variable arrays as they are; flattening into
 * rows is the Glue job's job.
 */
import type { City } from "./cities.js";
import type { DateRange } from "./dateRange.js";
import type { OpenMeteoResponse } from "./openMeteo.js";

export const SOURCE = "open-meteo";

export interface RawWeatherRecord {
  source: typeof SOURCE;
  city: string;
  city_name: string;
  province: string;
  latitude: number;
  longitude: number;
  grid_latitude: number;
  grid_longitude: number;
  elevation_m: number;
  timezone: string;
  start_date: string;
  end_date: string;
  ingested_at: string;
  hourly_units: Record<string, string>;
  hourly: OpenMeteoResponse["hourly"];
}

export function buildRawRecord(
  city: City,
  range: DateRange,
  response: OpenMeteoResponse,
  ingestedAt: Date,
): RawWeatherRecord {
  return {
    source: SOURCE,
    city: city.slug,
    city_name: city.name,
    province: city.province,
    latitude: city.latitude,
    longitude: city.longitude,
    grid_latitude: response.latitude,
    grid_longitude: response.longitude,
    elevation_m: response.elevation,
    timezone: response.timezone,
    start_date: range.startDate,
    end_date: range.endDate,
    ingested_at: ingestedAt.toISOString(),
    hourly_units: response.hourly_units,
    hourly: response.hourly,
  };
}

/**
 * Where a record lands, e.g.
 * raw/open_meteo/ingest_date=2026-12-11/johannesburg_2026-12-10_2026-12-10.json
 *
 * The Hive-style ingest_date folder becomes a partition in the Glue catalog. Re-running
 * the same request on the same day overwrites the same key, so retries are idempotent.
 */
export function rawObjectKey(
  rawPrefix: string,
  ingestDate: string,
  city: City,
  range: DateRange,
): string {
  return `${rawPrefix}/ingest_date=${ingestDate}/${city.slug}_${range.startDate}_${range.endDate}.json`;
}

export function serialise(record: RawWeatherRecord): string {
  return `${JSON.stringify(record)}\n`;
}
