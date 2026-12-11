import json
from collections.abc import Iterator
from pathlib import Path

import pytest
from pyspark.sql import SparkSession

from weather_etl.schema import HOURLY_COLUMNS
from weather_etl.transform import configure_session


@pytest.fixture(scope="session")
def spark() -> Iterator[SparkSession]:
    session = (
        SparkSession.builder.appName("weather-etl-tests")
        .master("local[1]")
        .config("spark.ui.enabled", "false")
        .config("spark.sql.shuffle.partitions", "1")
        .getOrCreate()
    )
    session.sparkContext.setLogLevel("ERROR")
    configure_session(session)
    yield session
    session.stop()


def raw_record(
    city: str,
    start_date: str,
    days: int = 1,
    ingested_at: str = "2026-12-11T01:00:00.000Z",
    temperature: float = 20.0,
) -> dict:
    """A raw-zone record in the same shape the Lambda writes (lambda/src/rawRecord.ts)."""
    from datetime import date, timedelta

    first = date.fromisoformat(start_date)
    times = [
        f"{first + timedelta(days=day)}T{hour:02d}:00" for day in range(days) for hour in range(24)
    ]
    hourly: dict[str, list] = {"time": times}
    for variable in HOURLY_COLUMNS:
        hourly[variable] = [float(hour % 24) for hour in range(len(times))]
    hourly["temperature_2m"] = [temperature] * len(times)
    hourly["precipitation"] = [0] * len(times)  # integers, as Open-Meteo sometimes sends
    return {
        "source": "open-meteo",
        "city": city,
        "city_name": city.replace("_", " ").title(),
        "province": "Test Province",
        "latitude": -26.2,
        "longitude": 28.0,
        "grid_latitude": -26.19,
        "grid_longitude": 28.03,
        "elevation_m": 1749.0,
        "timezone": "Africa/Johannesburg",
        "start_date": start_date,
        "end_date": str(first + timedelta(days=days - 1)),
        "ingested_at": ingested_at,
        "hourly_units": {"time": "iso8601"},
        "hourly": hourly,
    }


def write_raw(folder: Path, name: str, *records: dict) -> Path:
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / f"{name}.json"
    path.write_text("".join(json.dumps(record) + "\n" for record in records))
    return path
