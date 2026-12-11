/** Where raw files are written: S3 in AWS, a local folder when running on a laptop. */
import { mkdir, writeFile } from "node:fs/promises";
import { dirname, join } from "node:path";
import { PutObjectCommand, type S3Client } from "@aws-sdk/client-s3";

export interface ObjectStore {
  /** Write `body` to `key`, replacing anything already there. Returns a readable location. */
  put(key: string, body: string, contentType: string): Promise<string>;
}

export class S3ObjectStore implements ObjectStore {
  constructor(
    private readonly client: S3Client,
    private readonly bucket: string,
  ) {}

  async put(key: string, body: string, contentType: string): Promise<string> {
    await this.client.send(
      new PutObjectCommand({ Bucket: this.bucket, Key: key, Body: body, ContentType: contentType }),
    );
    return `s3://${this.bucket}/${key}`;
  }
}

/** Mirrors the S3 layout under a local folder, so the Glue job can run on the same files. */
export class LocalFileStore implements ObjectStore {
  constructor(private readonly rootDir: string) {}

  async put(key: string, body: string): Promise<string> {
    const path = join(this.rootDir, key);
    await mkdir(dirname(path), { recursive: true });
    await writeFile(path, body, "utf8");
    return path;
  }
}
