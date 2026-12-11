/**
 * Run the same ingestion on a laptop, writing to a local folder instead of S3.
 *
 *   npm run ingest:local -- --start 2025-01-01 --end 2025-12-31 --out ../data/lake
 *
 * With no dates it fetches yesterday, exactly like the scheduled Lambda.
 */
import { resolve } from "node:path";
import { parseArgs } from "node:util";
import { CITIES } from "./cities.js";
import { DEFAULT_OPEN_METEO_URL, DEFAULT_RAW_PREFIX } from "./config.js";
import { resolveDateRange } from "./dateRange.js";
import { runIngestion } from "./ingest.js";
import { fetchHourlyWeather } from "./openMeteo.js";
import { LocalFileStore } from "./storage.js";

async function main(): Promise<void> {
  const { values } = parseArgs({
    options: {
      start: { type: "string" },
      end: { type: "string" },
      out: { type: "string", default: "../data/lake" },
    },
  });
  const now = new Date();
  const range = resolveDateRange({ startDate: values.start, endDate: values.end }, now);
  const outDir = resolve(values.out);

  console.log(`Fetching ${range.startDate} to ${range.endDate} for ${CITIES.length} cities`);
  const summary = await runIngestion({
    cities: CITIES,
    range,
    rawPrefix: DEFAULT_RAW_PREFIX,
    store: new LocalFileStore(outDir),
    fetchWeather: (city, dates) => fetchHourlyWeather(DEFAULT_OPEN_METEO_URL, city, dates),
    now,
    log: console.log,
  });
  console.log(`Wrote ${summary.written.length} files under ${outDir}`);
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : error);
  process.exitCode = 1;
});
