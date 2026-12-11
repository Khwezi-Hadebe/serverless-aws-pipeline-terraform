"""Glue job arguments that need logic: which raw partition to process."""

from datetime import date, datetime, timedelta, timezone

# South Africa has no daylight saving, so a fixed offset is exact.
SOUTH_AFRICA = timezone(timedelta(hours=2))


def resolve_ingest_date(argv: list[str], now: datetime) -> str:
    """Return --ingest_date if given, otherwise today's date in South Africa.

    The scheduled Glue trigger cannot pass a dynamic date, and the Lambda writes to
    today's ingest_date partition shortly before the job runs, so "today" is right
    for the daily run. Pass --ingest_date to reprocess an older partition.
    """
    if "--ingest_date" in argv:
        index = argv.index("--ingest_date")
        if index + 1 >= len(argv):
            raise ValueError("--ingest_date needs a value (YYYY-MM-DD)")
        value = argv[index + 1]
        date.fromisoformat(value)  # raises ValueError if malformed
        return value
    return now.astimezone(SOUTH_AFRICA).date().isoformat()


def raw_partition_path(raw_prefix: str, ingest_date: str) -> str:
    return f"{raw_prefix.rstrip('/')}/ingest_date={ingest_date}/"
