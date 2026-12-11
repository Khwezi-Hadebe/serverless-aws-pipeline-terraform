import { describe, expect, it, vi } from "vitest";
import {
  buildRequestUrl,
  fetchHourlyWeather,
  parseResponse,
  type RetryOptions,
} from "../src/openMeteo.js";
import { JOHANNESBURG, jsonResponse, sampleResponse } from "./fixtures.js";

const BASE_URL = "https://archive-api.open-meteo.com/v1/archive";
const RANGE = { startDate: "2025-01-01", endDate: "2025-01-01" };
const NO_WAIT: RetryOptions = { attempts: 3, baseDelayMs: 10, sleep: () => Promise.resolve() };

describe("buildRequestUrl", () => {
  it("asks for every hourly variable in South African time", () => {
    const url = new URL(buildRequestUrl(BASE_URL, JOHANNESBURG, RANGE));
    expect(url.origin + url.pathname).toBe(BASE_URL);
    expect(url.searchParams.get("latitude")).toBe("-26.2041");
    expect(url.searchParams.get("start_date")).toBe("2025-01-01");
    expect(url.searchParams.get("timezone")).toBe("Africa/Johannesburg");
    expect(url.searchParams.get("hourly")?.split(",")).toContain("shortwave_radiation");
  });
});

describe("parseResponse", () => {
  it("accepts a well-formed payload", () => {
    const body = sampleResponse();
    expect(parseResponse(body)).toBe(body);
  });

  it("rejects a payload without hourly data", () => {
    expect(() => parseResponse({ error: true, reason: "bad" })).toThrow(/hourly.time/);
  });

  it("rejects a variable whose length does not match the time axis", () => {
    const body = sampleResponse();
    body.hourly.precipitation = [0];
    expect(() => parseResponse(body)).toThrow(/precipitation/);
  });
});

describe("fetchHourlyWeather", () => {
  it("returns parsed data on success", async () => {
    const fetchFn = vi.fn().mockResolvedValue(jsonResponse(sampleResponse()));
    const result = await fetchHourlyWeather(BASE_URL, JOHANNESBURG, RANGE, fetchFn, NO_WAIT);
    expect(result.hourly.time).toHaveLength(24);
    expect(fetchFn).toHaveBeenCalledOnce();
  });

  it("retries rate limits and server errors, then succeeds", async () => {
    const fetchFn = vi
      .fn()
      .mockResolvedValueOnce(jsonResponse({}, 429))
      .mockRejectedValueOnce(new TypeError("fetch failed"))
      .mockResolvedValueOnce(jsonResponse(sampleResponse()));
    const sleep = vi.fn().mockResolvedValue(undefined);
    await fetchHourlyWeather(BASE_URL, JOHANNESBURG, RANGE, fetchFn, { ...NO_WAIT, sleep });
    expect(fetchFn).toHaveBeenCalledTimes(3);
    expect(sleep.mock.calls).toEqual([[10], [20]]); // exponential backoff
  });

  it("gives up after the last attempt", async () => {
    const fetchFn = vi.fn().mockResolvedValue(jsonResponse({}, 503));
    await expect(
      fetchHourlyWeather(BASE_URL, JOHANNESBURG, RANGE, fetchFn, NO_WAIT),
    ).rejects.toThrow(/after 3 attempts.*HTTP 503/);
  });

  it("does not retry a client error", async () => {
    const fetchFn = vi.fn().mockResolvedValue(jsonResponse({ reason: "bad date" }, 400));
    await expect(
      fetchHourlyWeather(BASE_URL, JOHANNESBURG, RANGE, fetchFn, NO_WAIT),
    ).rejects.toThrow(/HTTP 400/);
    expect(fetchFn).toHaveBeenCalledOnce();
  });

  it("does not retry a malformed payload", async () => {
    const fetchFn = vi.fn().mockResolvedValue(jsonResponse({ hourly: {} }));
    await expect(
      fetchHourlyWeather(BASE_URL, JOHANNESBURG, RANGE, fetchFn, NO_WAIT),
    ).rejects.toThrow(/hourly.time/);
    expect(fetchFn).toHaveBeenCalledOnce();
  });
});
