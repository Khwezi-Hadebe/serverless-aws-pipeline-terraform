/** Runtime settings for the Lambda, read from environment variables set by Terraform. */
export interface IngestConfig {
  /** S3 bucket for the data lake. */
  bucket: string;
  /** Key prefix of the raw zone inside the bucket, without a trailing slash. */
  rawPrefix: string;
  /** Open-Meteo historical weather endpoint. */
  openMeteoUrl: string;
}

export const DEFAULT_OPEN_METEO_URL = "https://archive-api.open-meteo.com/v1/archive";
export const DEFAULT_RAW_PREFIX = "raw/open_meteo";

export function readConfig(env: NodeJS.ProcessEnv): IngestConfig {
  const bucket = env.LAKE_BUCKET?.trim();
  if (!bucket) {
    throw new Error("LAKE_BUCKET is not set. Terraform sets it on the Lambda function.");
  }
  return {
    bucket,
    rawPrefix: trimSlashes(env.RAW_PREFIX ?? DEFAULT_RAW_PREFIX),
    openMeteoUrl: env.OPEN_METEO_URL ?? DEFAULT_OPEN_METEO_URL,
  };
}

function trimSlashes(value: string): string {
  return value.replace(/^\/+|\/+$/g, "");
}
