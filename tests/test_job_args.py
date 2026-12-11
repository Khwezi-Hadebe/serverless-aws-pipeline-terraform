from datetime import UTC, datetime

import pytest

from weather_etl.job_args import raw_partition_path, resolve_ingest_date

# 23:30 UTC on 10 Dec is 01:30 on 11 Dec in South Africa.
LATE_EVENING_UTC = datetime(2026, 12, 10, 23, 30, tzinfo=UTC)


def test_defaults_to_today_in_south_africa() -> None:
    argv = ["job.py", "--JOB_NAME", "x"]
    assert resolve_ingest_date(argv, LATE_EVENING_UTC) == "2026-12-11"


def test_uses_an_explicit_date() -> None:
    argv = ["job.py", "--ingest_date", "2025-06-01"]
    assert resolve_ingest_date(argv, LATE_EVENING_UTC) == "2025-06-01"


@pytest.mark.parametrize("argv", [["job.py", "--ingest_date"], ["job.py", "--ingest_date", "x"]])
def test_rejects_a_missing_or_malformed_date(argv: list[str]) -> None:
    with pytest.raises(ValueError):
        resolve_ingest_date(argv, LATE_EVENING_UTC)


def test_raw_partition_path() -> None:
    assert (
        raw_partition_path("s3://lake/raw/open_meteo/", "2026-12-11")
        == "s3://lake/raw/open_meteo/ingest_date=2026-12-11/"
    )
