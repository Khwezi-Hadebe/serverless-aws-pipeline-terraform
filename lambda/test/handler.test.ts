import { PutObjectCommand, S3Client } from "@aws-sdk/client-s3";
import { mockClient } from "aws-sdk-client-mock";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { CITIES } from "../src/cities.js";
import { handler } from "../src/handler.js";
import { readConfig } from "../src/config.js";
import { jsonResponse, sampleResponse } from "./fixtures.js";

describe("readConfig", () => {
  it("requires the bucket and normalises the prefix", () => {
    expect(() => readConfig({})).toThrow(/LAKE_BUCKET/);
    expect(readConfig({ LAKE_BUCKET: "b", RAW_PREFIX: "/raw/x/" })).toMatchObject({
      bucket: "b",
      rawPrefix: "raw/x",
    });
  });
});

describe("handler", () => {
  const s3Mock = mockClient(S3Client);

  beforeEach(() => {
    vi.stubEnv("LAKE_BUCKET", "test-lake");
    vi.stubGlobal(
      "fetch",
      vi.fn(() => Promise.resolve(jsonResponse(sampleResponse("2025-06-01")))),
    );
    vi.spyOn(console, "log").mockImplementation(() => undefined);
    s3Mock.on(PutObjectCommand).resolves({});
  });

  afterEach(() => {
    vi.unstubAllEnvs();
    vi.unstubAllGlobals();
    vi.restoreAllMocks();
    s3Mock.reset();
  });

  it("writes one raw file per city for a backfill range", async () => {
    const summary = await handler({ startDate: "2025-06-01", endDate: "2025-06-01" });

    expect(summary.written).toHaveLength(CITIES.length);
    const keys = s3Mock.commandCalls(PutObjectCommand).map((call) => call.args[0].input.Key);
    expect(keys.every((key) => key?.startsWith("raw/open_meteo/ingest_date="))).toBe(true);
    expect(keys.some((key) => key?.endsWith("cape_town_2025-06-01_2025-06-01.json"))).toBe(true);
  });

  it("treats a null event (scheduled run) as yesterday", async () => {
    const summary = await handler(null);
    expect(summary.range.startDate).toBe(summary.range.endDate);
  });
});
