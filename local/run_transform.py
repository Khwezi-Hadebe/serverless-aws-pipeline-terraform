"""Run the Glue transform on a laptop with local Spark, against data/lake.

    uv run python local/run_transform.py                 # every raw partition
    uv run python local/run_transform.py --ingest-date 2026-12-11

Same weather_etl code as the Glue job; only the paths and the SparkSession differ.
"""

import argparse
from pathlib import Path

from pyspark.sql import SparkSession

from weather_etl.job_args import raw_partition_path
from weather_etl.transform import run_transform

PROJECT_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_RAW = PROJECT_ROOT / "data/lake/raw/open_meteo"
DEFAULT_CURATED = PROJECT_ROOT / "data/lake/curated/hourly_weather"


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--raw", type=Path, default=DEFAULT_RAW)
    parser.add_argument("--curated", type=Path, default=DEFAULT_CURATED)
    parser.add_argument(
        "--ingest-date",
        default="*",
        help="Raw partition to process (YYYY-MM-DD). Default: all of them.",
    )
    return parser.parse_args()


def local_spark() -> SparkSession:
    spark = (
        SparkSession.builder.appName("weather-transform-local")
        .master("local[*]")
        .config("spark.ui.enabled", "false")
        .config("spark.sql.shuffle.partitions", "8")
        .getOrCreate()
    )
    spark.sparkContext.setLogLevel("WARN")
    return spark


def main() -> None:
    args = parse_args()
    raw_path = raw_partition_path(str(args.raw), args.ingest_date)
    spark = local_spark()
    try:
        rows = run_transform(spark, raw_path, str(args.curated))
        print(f"Wrote {rows:,} hourly rows from {raw_path} to {args.curated}")
    finally:
        spark.stop()


if __name__ == "__main__":
    main()
