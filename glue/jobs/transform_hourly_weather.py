"""AWS Glue entry point: flatten one day's raw weather into the curated table.

Job parameters (set as default arguments by Terraform):
  --raw_path       s3://<lake>/raw/open_meteo
  --curated_path   s3://<lake>/curated/hourly_weather
  --ingest_date    optional, YYYY-MM-DD; defaults to today in South Africa

The logic lives in the weather_etl package (shipped with --extra-py-files) so it can be
tested locally without Glue. This file only deals with Glue's job lifecycle.
"""

import sys
from datetime import UTC, datetime

from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext

from weather_etl.job_args import raw_partition_path, resolve_ingest_date
from weather_etl.transform import run_transform


def main() -> None:
    args = getResolvedOptions(sys.argv, ["JOB_NAME", "raw_path", "curated_path"])
    ingest_date = resolve_ingest_date(sys.argv, datetime.now(UTC))

    glue_context = GlueContext(SparkContext.getOrCreate())
    job = Job(glue_context)
    job.init(args["JOB_NAME"], args)

    raw_path = raw_partition_path(args["raw_path"], ingest_date)
    rows = run_transform(glue_context.spark_session, raw_path, args["curated_path"])
    print(f"Wrote {rows} hourly rows from {raw_path} to {args['curated_path']}")

    job.commit()


if __name__ == "__main__":
    main()
