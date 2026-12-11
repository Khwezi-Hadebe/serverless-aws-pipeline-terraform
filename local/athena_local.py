"""Run the Athena SQL files locally with DuckDB, over the curated Parquet in data/lake.

    uv run python local/athena_local.py

DuckDB is a stand-in, not a copy of Athena: the SQL in athena/queries sticks to
functions both engines share, and the tests run every file through DuckDB so a
typo is caught before it reaches AWS. Results are written to docs/results/.
"""

import argparse
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import duckdb

PROJECT_ROOT = Path(__file__).resolve().parent.parent
QUERY_DIR = PROJECT_ROOT / "athena/queries"
DEFAULT_CURATED = PROJECT_ROOT / "data/lake/curated/hourly_weather"
DEFAULT_RESULTS = PROJECT_ROOT / "docs/results"


@dataclass(frozen=True)
class QueryResult:
    name: str
    columns: list[str]
    rows: list[tuple[Any, ...]]


def connect(curated_path: Path) -> duckdb.DuckDBPyConnection:
    """Expose the curated Parquet as `hourly_weather`, the same name as the Athena table.

    observation_date is read as text because that is its type in the Glue catalog.
    """
    conn = duckdb.connect()
    # DDL can't take bound parameters, so the path is quoted by hand.
    pattern = str(curated_path / "**" / "*.parquet").replace("'", "''")
    conn.execute(
        f"CREATE VIEW hourly_weather AS SELECT * FROM read_parquet('{pattern}', "
        "hive_partitioning = true, hive_types = {'observation_date': 'VARCHAR'})"
    )
    return conn


def query_files(query_dir: Path = QUERY_DIR) -> list[Path]:
    """SQL files in run order (they are numbered; the view must exist before it is used)."""
    return sorted(query_dir.glob("*.sql"))


def run_queries(conn: duckdb.DuckDBPyConnection, files: list[Path]) -> list[QueryResult]:
    results = []
    for path in files:
        sql = path.read_text()
        cursor = conn.execute(sql)
        if is_ddl(sql):  # e.g. CREATE VIEW: nothing to report
            continue
        columns = [column[0] for column in cursor.description]
        results.append(QueryResult(path.stem, columns, cursor.fetchall()))
    return results


def is_ddl(sql: str) -> bool:
    code = [line for line in sql.splitlines() if line.strip() and not line.startswith("--")]
    return bool(code) and code[0].lstrip().upper().startswith(("CREATE", "DROP", "ALTER"))


def to_markdown(result: QueryResult) -> str:
    header = "| " + " | ".join(result.columns) + " |"
    divider = "|" + "|".join("---" for _ in result.columns) + "|"
    body = ["| " + " | ".join(_format(value) for value in row) + " |" for row in result.rows]
    return "\n".join([header, divider, *body]) + "\n"


def _format(value: Any) -> str:
    if value is None:
        return ""
    if isinstance(value, float):
        return f"{value:g}" if abs(value) < 1e6 else f"{value:,.0f}"
    return str(value)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--curated", type=Path, default=DEFAULT_CURATED)
    parser.add_argument("--results", type=Path, default=DEFAULT_RESULTS)
    args = parser.parse_args()

    if not any(args.curated.glob("**/*.parquet")):
        raise SystemExit(f"No Parquet under {args.curated}. Run `make transform` first.")

    args.results.mkdir(parents=True, exist_ok=True)
    conn = connect(args.curated)
    for result in run_queries(conn, query_files()):
        markdown = to_markdown(result)
        (args.results / f"{result.name}.md").write_text(markdown)
        print(f"\n## {result.name} ({len(result.rows)} rows)\n")
        print(markdown if len(result.rows) <= 20 else "(see docs/results)")


if __name__ == "__main__":
    main()
