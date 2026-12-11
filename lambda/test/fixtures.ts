import type { City } from "../src/cities.js";
import { HOURLY_VARIABLES, type OpenMeteoResponse } from "../src/openMeteo.js";

export const JOHANNESBURG: City = {
  slug: "johannesburg",
  name: "Johannesburg",
  province: "Gauteng",
  latitude: -26.2041,
  longitude: 28.0473,
};

export const CAPE_TOWN: City = {
  slug: "cape_town",
  name: "Cape Town",
  province: "Western Cape",
  latitude: -33.9249,
  longitude: 18.4241,
};

/** A realistic Open-Meteo payload for `hours` hours starting at midnight on `date`. */
export function sampleResponse(date = "2025-01-01", hours = 24): OpenMeteoResponse {
  const time = Array.from(
    { length: hours },
    (_, hour) => `${date}T${String(hour).padStart(2, "0")}:00`,
  );
  const series = Object.fromEntries(
    HOURLY_VARIABLES.map((variable, index) => [variable, time.map((_, hour) => hour + index)]),
  ) as Record<(typeof HOURLY_VARIABLES)[number], number[]>;
  return {
    latitude: -26.186293,
    longitude: 28.026318,
    elevation: 1749,
    timezone: "Africa/Johannesburg",
    hourly_units: { time: "iso8601", temperature_2m: "°C" },
    hourly: { time, ...series },
  };
}

export function jsonResponse(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}
