import json
from pathlib import Path

import pytest
from pyspark.sql import SparkSession
from pyspark.sql import functions as F

from conftest import raw_record, write_raw
from weather_etl.schema import PARTITION_COLUMN
from weather_etl.transform import deduplicate, flatten_hourly, read_raw, run_transform

SCHEMA_FILE = Path(__file__).resolve().parent.parent / "glue/schemas/hourly_weather.json"


def test_flatten_gives_one_row_per_city_per_hour(spark: SparkSession, tmp_path: Path) -> None:
    write_raw(tmp_path, "jhb", raw_record("johannesburg", "2025-01-01", days=2))
    write_raw(tmp_path, "cpt", raw_record("cape_town", "2025-01-01", days=2))

    hourly = flatten_hourly(read_raw(spark, str(tmp_path)))

    assert hourly.count() == 2 * 2 * 24
    first = (
        hourly.where("city = 'johannesburg'")
        .orderBy("observed_at")
        # Format inside Spark: collect() would convert to the laptop's own timezone.
        .withColumn("observed_text", F.date_format("observed_at", "yyyy-MM-dd HH:mm"))
        .first()
    )
    assert first is not None
    # Wall-clock South African time is kept as-is, not shifted by a timezone.
    assert first["observed_text"] == "2025-01-01 00:00"
    assert first["hour"] == 0
    assert first[PARTITION_COLUMN] == "2025-01-01"
    assert first["temperature_c"] == 20.0
    assert first["precipitation_mm"] == 0.0  # integer in the JSON, double in the table


def test_values_line_up_with_their_hour(spark: SparkSession, tmp_path: Path) -> None:
    write_raw(tmp_path, "jhb", raw_record("johannesburg", "2025-01-01"))
    rows = flatten_hourly(read_raw(spark, str(tmp_path))).orderBy("observed_at").collect()
    # The fixture sets shortwave radiation equal to the hour, so position 13 must be 13.0.
    assert [(row["hour"], row["shortwave_radiation_wm2"]) for row in rows][13] == (13, 13.0)


def test_deduplicate_keeps_the_latest_ingestion(spark: SparkSession, tmp_path: Path) -> None:
    write_raw(
        tmp_path,
        "jhb",
        raw_record("johannesburg", "2025-01-01", ingested_at="2026-01-01T00:00:00Z", temperature=1),
        raw_record("johannesburg", "2025-01-01", ingested_at="2026-02-01T00:00:00Z", temperature=2),
    )
    curated = deduplicate(flatten_hourly(read_raw(spark, str(tmp_path))))

    assert curated.count() == 24
    assert {row["temperature_c"] for row in curated.collect()} == {2.0}


def test_output_matches_the_catalog_schema(spark: SparkSession, tmp_path: Path) -> None:
    """The Terraform table definition is generated from the same JSON file."""
    write_raw(tmp_path, "jhb", raw_record("johannesburg", "2025-01-01"))
    curated = deduplicate(flatten_hourly(read_raw(spark, str(tmp_path))))

    expected = [(col["name"], col["type"]) for col in json.loads(SCHEMA_FILE.read_text())]
    actual = [
        (field.name, field.dataType.simpleString())
        for field in curated.schema.fields
        if field.name != PARTITION_COLUMN
    ]
    assert actual == expected


def test_rerun_replaces_only_its_own_days(spark: SparkSession, tmp_path: Path) -> None:
    curated_path = str(tmp_path / "curated")
    first_raw = tmp_path / "raw/ingest_date=2026-12-01"
    second_raw = tmp_path / "raw/ingest_date=2026-12-02"
    write_raw(first_raw, "jhb", raw_record("johannesburg", "2025-01-01", days=2, temperature=10))
    write_raw(second_raw, "jhb", raw_record("johannesburg", "2025-01-02", temperature=30))

    assert run_transform(spark, str(first_raw), curated_path) == 48
    assert run_transform(spark, str(second_raw), curated_path) == 24

    table = spark.read.parquet(curated_path)
    by_day = {
        str(row[PARTITION_COLUMN]): row["temperature_c"]
        for row in table.select(PARTITION_COLUMN, "temperature_c").distinct().collect()
    }
    assert table.count() == 48
    assert by_day == {"2025-01-01": 10.0, "2025-01-02": 30.0}


def test_run_fails_loudly_when_there_is_no_data(spark: SparkSession, tmp_path: Path) -> None:
    empty = tmp_path / "raw"
    write_raw(empty, "nothing")  # an empty file
    with pytest.raises(ValueError, match="No raw weather"):
        run_transform(spark, str(empty), str(tmp_path / "curated"))
