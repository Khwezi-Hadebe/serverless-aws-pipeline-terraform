/**
 * Client for the Open-Meteo historical weather API (https://open-meteo.com).
 * Free for non-commercial use, no API key. Data is ERA5-based reanalysis,
 * topped up with recent model data so yesterday is already available.
 */
import type { City } from "./cities.js";
import { TIMEZONE, type DateRange } from "./dateRange.js";

/** Hourly variables we collect. Names are Open-Meteo's own. */
export const HOURLY_VARIABLES = [
  "temperature_2m",
  "relative_humidity_2m",
  "precipitation",
  "cloud_cover",
  "wind_speed_10m",
  "shortwave_radiation",
] as const;

export type HourlyVariable = (typeof HOURLY_VARIABLES)[number];

export interface OpenMeteoResponse {
  latitude: number;
  longitude: number;
  elevation: number;
  timezone: string;
  hourly_units: Record<string, string>;
  hourly: { time: string[] } & Record<HourlyVariable, (number | null)[]>;
}

export type FetchFn = typeof fetch;

export interface RetryOptions {
  attempts: number;
  baseDelayMs: number;
  sleep: (ms: number) => Promise<void>;
}

export const DEFAULT_RETRY: RetryOptions = {
  attempts: 3,
  baseDelayMs: 1_000,
  sleep: (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
};

export function buildRequestUrl(baseUrl: string, city: City, range: DateRange): string {
  const url = new URL(baseUrl);
  url.search = new URLSearchParams({
    latitude: String(city.latitude),
    longitude: String(city.longitude),
    start_date: range.startDate,
    end_date: range.endDate,
    hourly: HOURLY_VARIABLES.join(","),
    timezone: TIMEZONE,
  }).toString();
  return url.toString();
}

/** Fetch hourly weather for one city, retrying on network errors, 429s and 5xx responses. */
export async function fetchHourlyWeather(
  baseUrl: string,
  city: City,
  range: DateRange,
  fetchFn: FetchFn = fetch,
  retry: RetryOptions = DEFAULT_RETRY,
): Promise<OpenMeteoResponse> {
  const url = buildRequestUrl(baseUrl, city, range);
  let lastError: unknown;
  for (let attempt = 1; attempt <= retry.attempts; attempt++) {
    try {
      const response = await fetchFn(url);
      if (response.ok) return parseResponse(await response.json());
      const error = new Error(`Open-Meteo returned HTTP ${response.status} for ${city.slug}`);
      if (!isRetryableStatus(response.status)) throw new NonRetryableError(error.message);
      lastError = error;
    } catch (error) {
      if (error instanceof NonRetryableError) throw error;
      lastError = error;
    }
    if (attempt < retry.attempts) await retry.sleep(retry.baseDelayMs * 2 ** (attempt - 1));
  }
  throw new Error(`Gave up on ${city.slug} after ${retry.attempts} attempts: ${String(lastError)}`);
}

class NonRetryableError extends Error {}

function isRetryableStatus(status: number): boolean {
  return status === 429 || status >= 500;
}

/** Check the payload has the shape we rely on, so bad data fails here and not in Glue. */
export function parseResponse(body: unknown): OpenMeteoResponse {
  if (!isRecord(body) || !isRecord(body.hourly) || !Array.isArray(body.hourly.time)) {
    throw new NonRetryableError("Open-Meteo response has no hourly.time array");
  }
  const hourly = body.hourly;
  const hours = (hourly.time as unknown[]).length;
  for (const variable of HOURLY_VARIABLES) {
    const values = hourly[variable];
    if (!Array.isArray(values) || values.length !== hours) {
      throw new NonRetryableError(`Open-Meteo response is missing or misaligned: ${variable}`);
    }
  }
  return body as unknown as OpenMeteoResponse;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === "object" && value !== null && !Array.isArray(value);
}
