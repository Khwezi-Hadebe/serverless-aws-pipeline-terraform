"""Raw JSON -> curated Parquet. Pure PySpark, so it runs the same in Glue and on a laptop."""

from pyspark.sql import DataFrame, SparkSession, Window
from pyspark.sql import functions as F

from weather_etl.schema import HOURLY_COLUMNS, PARTITION_COLUMN, RAW_SCHEMA

LOCAL_TIME_FORMAT = "yyyy-MM-dd'T'HH:mm"


def configure_session(spark: SparkSession) -> None:
    """Settings both environments need.

    UTC session time: Open-Meteo gives South African wall-clock times, and with a UTC
    session Spark stores them unchanged instead of shifting them by the machine's zone.

    Dynamic partition overwrite: only the observation_date partitions present in this
    run are replaced, so re-running a day is idempotent and other days are untouched.
    """
    spark.conf.set("spark.sql.session.timeZone", "UTC")
    spark.conf.set("spark.sql.sources.partitionOverwriteMode", "dynamic")


def read_raw(spark: SparkSession, path: str) -> DataFrame:
    """Read the Lambda's JSON Lines files with an explicit schema."""
    return spark.read.schema(RAW_SCHEMA).json(path)


def flatten_hourly(raw: DataFrame) -> DataFrame:
    """Turn one row per city (with arrays of hourly values) into one row per city per hour."""
    exploded = raw.select("*", F.posexplode("hourly.time").alias("position", "local_time"))
    hourly_values = [
        F.col(f"hourly.{source}")[F.col("position")].alias(target)
        for source, target in HOURLY_COLUMNS.items()
    ]
    observed_at = F.to_timestamp("local_time", LOCAL_TIME_FORMAT)
    return exploded.select(
        "city",
        "city_name",
        "province",
        "latitude",
        "longitude",
        "elevation_m",
        observed_at.alias("observed_at"),
        F.hour(observed_at).alias("hour"),
        *hourly_values,
        F.to_timestamp("ingested_at").alias("ingested_at"),
        F.date_format(observed_at, "yyyy-MM-dd").alias(PARTITION_COLUMN),
    ).where(F.col("observed_at").isNotNull())


def deduplicate(hourly: DataFrame) -> DataFrame:
    """Keep the most recently ingested reading for each city and hour.

    The same hour can arrive twice, e.g. from a backfill and a daily run, and
    Open-Meteo may revise recent hours, so the latest fetch wins.
    """
    latest_first = Window.partitionBy("city", "observed_at").orderBy(F.col("ingested_at").desc())
    return (
        hourly.withColumn("_rank", F.row_number().over(latest_first))
        .where(F.col("_rank") == 1)
        .drop("_rank")
    )


def write_curated(curated: DataFrame, path: str) -> None:
    """Write Parquet partitioned by observation_date, one file per day."""
    (
        curated.repartition(PARTITION_COLUMN)
        .sortWithinPartitions("city", "observed_at")
        .write.mode("overwrite")
        .partitionBy(PARTITION_COLUMN)
        .parquet(path)
    )


def run_transform(spark: SparkSession, raw_path: str, curated_path: str) -> int:
    """The whole job: read, flatten, de-duplicate, write. Returns the rows written."""
    configure_session(spark)
    curated = deduplicate(flatten_hourly(read_raw(spark, raw_path))).cache()
    rows = curated.count()
    if rows == 0:
        raise ValueError(f"No raw weather found at {raw_path}")
    write_curated(curated, curated_path)
    curated.unpersist()
    return rows
