/**
 * AWS Lambda entry point.
 *
 * Scheduled daily by EventBridge Scheduler with an empty event, which fetches yesterday.
 * For a backfill, invoke it with {"startDate": "2025-01-01", "endDate": "2025-12-31"}.
 */
import { S3Client } from "@aws-sdk/client-s3";
import { CITIES } from "./cities.js";
import { readConfig } from "./config.js";
import { resolveDateRange, type DateRange } from "./dateRange.js";
import { runIngestion, type IngestSummary } from "./ingest.js";
import { fetchHourlyWeather } from "./openMeteo.js";
import { S3ObjectStore } from "./storage.js";

export type IngestEvent = Partial<DateRange>;

// Created once per container and reused across warm invocations.
const s3 = new S3Client({});

export async function handler(event: IngestEvent | null): Promise<IngestSummary> {
  const config = readConfig(process.env);
  const now = new Date();
  const range = resolveDateRange(event ?? {}, now);

  const summary = await runIngestion({
    cities: CITIES,
    range,
    rawPrefix: config.rawPrefix,
    store: new S3ObjectStore(s3, config.bucket),
    fetchWeather: (city, dates) => fetchHourlyWeather(config.openMeteoUrl, city, dates),
    now,
    log: console.log,
  });
  console.log(JSON.stringify({ message: "ingestion complete", ...summary }));
  return summary;
}
