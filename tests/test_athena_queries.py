"""Run every Athena SQL file through DuckDB against a small synthetic curated table."""

from datetime import datetime, timedelta
from pathlib import Path

import duckdb
import pytest

from athena_local import QueryResult, connect, query_files, run_queries, to_markdown

CITIES = [("cape_town", "Cape Town", "Western Cape"), ("upington", "Upington", "Northern Cape")]


@pytest.fixture
def curated_dir(tmp_path: Path) -> Path:
    """Two cities, all of 2025's June and December, written as hive-partitioned Parquet."""
    conn = duckdb.connect()
    conn.execute(
        """
        CREATE TABLE hourly (
            city VARCHAR, city_name VARCHAR, province VARCHAR, latitude DOUBLE,
            longitude DOUBLE, elevation_m DOUBLE, observed_at TIMESTAMP, hour INTEGER,
            temperature_c DOUBLE, relative_humidity_pct DOUBLE, precipitation_mm DOUBLE,
            cloud_cover_pct DOUBLE, wind_speed_kmh DOUBLE, shortwave_radiation_wm2 DOUBLE,
            ingested_at TIMESTAMP, observation_date VARCHAR)
        """
    )
    rows = []
    for city, name, province in CITIES:
        for start in (datetime(2025, 6, 1), datetime(2025, 12, 1)):
            for step in range(31 * 24):
                at = start + timedelta(hours=step)
                summer = at.month == 12
                sunny = 6 <= at.hour <= 18
                rows.append(
                    (city, name, province, -30.0, 20.0, 100.0, at, at.hour,
                     25.0 if summer else 8.0, 50.0, 0.5 if at.hour == 15 else 0.0, 20.0,
                     10.0, 600.0 if sunny else 0.0, at, at.date().isoformat())
                )  # fmt: skip
    conn.executemany("INSERT INTO hourly VALUES (" + ", ".join("?" * 16) + ")", rows)
    out = tmp_path / "curated"
    conn.execute(f"COPY hourly TO '{out}' (FORMAT parquet, PARTITION_BY (observation_date))")
    return out


def results_by_name(curated_dir: Path) -> dict[str, QueryResult]:
    return {result.name: result for result in run_queries(connect(curated_dir), query_files())}


def test_every_query_runs(curated_dir: Path) -> None:
    results = results_by_name(curated_dir)
    select_files = [path.stem for path in query_files() if "create" not in path.stem]
    assert sorted(results) == sorted(select_files)
    assert all(result.rows for result in results.values())


def test_data_quality_finds_no_gaps(curated_dir: Path) -> None:
    result = results_by_name(curated_dir)["02_data_quality"]
    for row in result.rows:
        record = dict(zip(result.columns, row, strict=True))
        assert record["days"] == 62
        assert record["missing_hours"] == 0
        assert record["duplicate_hours"] == 0


def test_solar_maths(curated_dir: Path) -> None:
    result = results_by_name(curated_dir)["03_solar_potential_by_city"]
    record = dict(zip(result.columns, result.rows[0], strict=True))
    # 13 sunny hours x 600 W/m2 = 7.8 kWh/m2 a day; x 5 kWp x 0.75 = 29.25 kWh.
    assert record["peak_sun_hours"] == pytest.approx(7.8)
    # ROUND(29.25, 1) may give 29.2 or 29.3 depending on float summation order.
    assert record["est_5kw_daily_kwh"] == pytest.approx(29.25, abs=0.06)


def test_degree_days(curated_dir: Path) -> None:
    result = results_by_name(curated_dir)["04_degree_days_by_city"]
    record = dict(zip(result.columns, result.rows[0], strict=True))
    # 1 June to 1 July: 31 days x (18 - 8) = 310 HDD. December: 31 x (25 - 18) = 217 CDD.
    assert record["heating_degree_days"] == pytest.approx(310)
    assert record["cooling_degree_days"] == pytest.approx(217)


def test_to_markdown() -> None:
    table = to_markdown(QueryResult("q", ["city", "value"], [("Durban", 1.5), ("x", None)]))
    assert table == "| city | value |\n|---|---|\n| Durban | 1.5 |\n| x |  |\n"
