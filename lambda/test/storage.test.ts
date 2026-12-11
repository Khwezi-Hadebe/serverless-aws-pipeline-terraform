import { mkdtemp, readFile, rm } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { PutObjectCommand, S3Client } from "@aws-sdk/client-s3";
import { mockClient } from "aws-sdk-client-mock";
import { afterEach, describe, expect, it } from "vitest";
import { LocalFileStore, S3ObjectStore } from "../src/storage.js";

describe("S3ObjectStore", () => {
  const s3Mock = mockClient(S3Client);
  afterEach(() => s3Mock.reset());

  it("puts the object in the configured bucket", async () => {
    s3Mock.on(PutObjectCommand).resolves({});
    const store = new S3ObjectStore(new S3Client({ region: "af-south-1" }), "lake-bucket");

    const location = await store.put("raw/a.json", "{}\n", "application/json");

    expect(location).toBe("s3://lake-bucket/raw/a.json");
    expect(s3Mock.commandCalls(PutObjectCommand)[0]?.args[0].input).toEqual({
      Bucket: "lake-bucket",
      Key: "raw/a.json",
      Body: "{}\n",
      ContentType: "application/json",
    });
  });
});

describe("LocalFileStore", () => {
  it("mirrors the key as a path under the root folder", async () => {
    const root = await mkdtemp(join(tmpdir(), "lake-"));
    try {
      const store = new LocalFileStore(root);
      const path = await store.put("raw/ingest_date=2026-12-11/x.json", "{}\n");
      expect(path).toBe(join(root, "raw/ingest_date=2026-12-11/x.json"));
      expect(await readFile(path, "utf8")).toBe("{}\n");
    } finally {
      await rm(root, { recursive: true, force: true });
    }
  });
});
