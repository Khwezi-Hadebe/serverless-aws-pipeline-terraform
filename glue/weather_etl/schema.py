"""Schemas for the raw zone (input) and the curated table (output)."""

from pyspark.sql.types import (
    ArrayType,
    DoubleType,
    StringType,
    StructField,
    StructType,
)

# Open-Meteo variable name -> curated column name (with its unit).
HOURLY_COLUMNS: dict[str, str] = {
    "temperature_2m": "temperature_c",
    "relative_humidity_2m": "relative_humidity_pct",
    "precipitation": "precipitation_mm",
    "cloud_cover": "cloud_cover_pct",
    "wind_speed_10m": "wind_speed_kmh",
    "shortwave_radiation": "shortwave_radiation_wm2",
}

PARTITION_COLUMN = "observation_date"

# Matches the JSON Lines files the Lambda writes (lambda/src/rawRecord.ts). An explicit
# schema means Spark never has to guess types, and a missing field becomes null
# instead of silently changing the table.
RAW_SCHEMA = StructType(
    [
        StructField("source", StringType()),
        StructField("city", StringType()),
        StructField("city_name", StringType()),
        StructField("province", StringType()),
        StructField("latitude", DoubleType()),
        StructField("longitude", DoubleType()),
        StructField("grid_latitude", DoubleType()),
        StructField("grid_longitude", DoubleType()),
        StructField("elevation_m", DoubleType()),
        StructField("timezone", StringType()),
        StructField("start_date", StringType()),
        StructField("end_date", StringType()),
        StructField("ingested_at", StringType()),
        StructField(
            "hourly",
            StructType(
                [StructField("time", ArrayType(StringType()))]
                + [StructField(name, ArrayType(DoubleType())) for name in HOURLY_COLUMNS]
            ),
        ),
    ]
)
