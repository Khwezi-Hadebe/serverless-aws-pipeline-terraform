# Serverless AWS Weather Pipeline with Terraform

A serverless data pipeline on AWS that collects hourly weather for one city in each of
South Africa's nine provinces, catalogs and transforms it with AWS Glue, and makes it
queryable with Amazon Athena. Everything is provisioned with Terraform and deployed
with GitHub Actions.

> Status: work in progress. This README grows with each milestone.

## The problem

To be written: why hourly weather across South Africa is useful (solar potential,
electricity demand, rainfall), and why a small, cheap, serverless pipeline is the right
fit for it.

## Architecture

To be written.

## Tech stack

| Part | Tool |
|---|---|
| Ingestion | AWS Lambda, TypeScript on Node.js 22 |
| Storage | Amazon S3 (raw and curated zones) |
| Catalog and transform | AWS Glue (crawler, Data Catalog, PySpark job) |
| Query | Amazon Athena |
| Infrastructure | Terraform |
| CI/CD | GitHub Actions |

## Data source

[Open-Meteo's historical weather API](https://open-meteo.com/en/docs/historical-weather-api):
free for non-commercial use, no API key. It serves ERA5 reanalysis data, topped up with
recent model data so yesterday is already available. For each city I collect six hourly
variables: temperature, relative humidity, precipitation, cloud cover, wind speed and
shortwave (solar) radiation, all in South African time.

The nine cities, one per province: Johannesburg, Cape Town, Durban, Gqeberha,
Bloemfontein, Polokwane, Mbombela, Upington and Mahikeng (`lambda/src/cities.ts`).

## Ingestion Lambda

`lambda/src/` is split by responsibility:

| File | Does |
|---|---|
| `handler.ts` | AWS entry point. Reads config, wires up S3, calls the use case |
| `ingest.ts` | The use case: fetch each city, build the raw record, store it |
| `openMeteo.ts` | Builds the request, retries 429s and 5xx with backoff, validates the payload |
| `rawRecord.ts` | Raw file format and S3 key layout |
| `storage.ts` | `ObjectStore` interface with an S3 and a local-folder implementation |
| `dateRange.ts` | Which days to fetch (yesterday by default, or a backfill range) |
| `local.ts` | Runs the same use case on a laptop, writing to `data/lake/` |

Each run writes one JSON Lines file per city to
`raw/open_meteo/ingest_date=YYYY-MM-DD/<city>_<start>_<end>.json`. The `ingest_date=`
folder becomes a partition in the Glue catalog, and re-running the same request on the
same day overwrites the same key, so retries don't create duplicates. If one city fails,
the others are still written and the run fails with the list of failed cities.

## Glue transform (PySpark)

The Glue job turns one raw file per city (with an array per variable) into one row per
city per hour, and writes Parquet partitioned by `observation_date`:

1. **Read** the day's raw partition with an explicit schema (`glue/weather_etl/schema.py`),
   so Spark never guesses types.
2. **Flatten** with `posexplode` over the time array, picking each variable at the same
   position, and rename columns to include units (`temperature_c`, `precipitation_mm`).
3. **De-duplicate**: if the same city and hour arrived twice (a backfill and a daily run),
   the most recent fetch wins.
4. **Write** with dynamic partition overwrite: only the days in this run are replaced, so
   re-running a day is safe and never touches other days.

The logic lives in the `weather_etl` package and has no Glue imports, so the same code
runs in tests and on my laptop. `glue/jobs/transform_hourly_weather.py` is the thin Glue
entry point. The curated table's columns are defined once in
`glue/schemas/hourly_weather.json`; a test checks the Spark output matches it.

One detail worth knowing: Open-Meteo gives South African wall-clock times. The job sets
Spark's session timezone to UTC so those times are stored as-is instead of being shifted
by whatever zone the machine is in.

## Athena queries

The SQL in `athena/queries/` runs in order. The first file creates a `daily_city_weather`
view; the rest answer questions:

| File | Question |
|---|---|
| `02_data_quality.sql` | Does every city have 24 hours for every day, with no nulls or duplicates? |
| `03_solar_potential_by_city.sql` | Which cities get the most sun, and what would a 5 kW rooftop system produce? |
| `04_degree_days_by_city.sql` | How much heating and cooling do buildings need? Frost and heat days |
| `05_rainfall_seasonality.sql` | How much rain, and does it fall in summer or winter? |
| `06_monthly_city_climate.sql` | Month-by-month profile per city |

Locally, `local/athena_local.py` runs the same files with **DuckDB** over the local
Parquet, as a stand-in for Athena. It isn't Athena: I kept the SQL to functions both
engines share (no integer division, no engine-specific date formatting), and the tests
run every file through DuckDB so a typo shows up before it reaches AWS.

## Infrastructure (Terraform)

Everything in AWS is defined in `infra/`, one file per part of the pipeline:

| File | Creates |
|---|---|
| `storage.tf` | Three private buckets (lake, Athena results, Glue artifacts) via `modules/private_bucket`: public access blocked, encrypted, TLS-only, ACLs off |
| `lambda.tf` | The Node.js 22 Lambda (arm64), its log group, an IAM role that can only `PutObject` under `raw/`, and an EventBridge Scheduler rule at 03:00 South African time |
| `glue.tf` | Glue database, a crawler for the raw zone, the curated table (columns read from `glue/schemas/hourly_weather.json`, partition projection on), the PySpark job (Glue 5.0, 2 workers) and a daily workflow: crawler, then job |
| `athena.tf` | An Athena workgroup with a 1 GiB per-query scan limit, and every file in `athena/queries/` as a saved query |
| `bootstrap/` | One-time setup: the Terraform state bucket, GitHub's OIDC provider and the deploy role |

Some choices I made on purpose:

- **Region `af-south-1` (Cape Town)** by default, so the data stays in South Africa. It
  is an opt-in region, so it has to be enabled in the account first.
- **The raw zone is crawled; the curated table is defined in code.** New `ingest_date`
  folders appear in the catalog by themselves, while the curated schema stays reviewable
  in a pull request. Partition projection means Athena works out the daily partitions
  from the date, so nothing has to register them.
- **No long-lived AWS keys.** GitHub Actions gets short-lived credentials through OIDC,
  and only jobs running in this repository's `production` environment can assume the role.
- **State in S3 with native locking** (`use_lockfile`, Terraform 1.10+), so no DynamoDB table.

`infra/tests/pipeline.tftest.hcl` tests the configuration with **mocked AWS providers**:
it checks naming, the Lambda runtime and bucket wiring, that the table's columns match
the schema file, that every SQL file becomes a saved query, the Athena cost guard, that
buckets block public access, and that a bad `environment` value is rejected. It needs no
AWS account.

## CI/CD (GitHub Actions)

`.github/workflows/ci-cd.yml` runs on every push and pull request:

```mermaid
flowchart LR
    A[lambda: tsc, ESLint, Prettier, Vitest, esbuild] --> D
    B[glue: Ruff, pytest with local Spark and DuckDB] --> D
    C[terraform: fmt, validate, test with mocks] --> D
    D{push to main and<br/>AWS connected?} -->|yes| E[deploy: OIDC role, terraform plan, apply]
    D -->|no| F[skip deploy]
```

The deploy job only runs when the repository variable `AWS_DEPLOY_ROLE_ARN` is set, so
the pipeline stays green on a fork or before AWS is connected. It reuses the Lambda
bundle the test job built, so what was tested is what ships.

## Project layout

```
lambda/          TypeScript ingestion Lambda and its tests
glue/            PySpark: weather_etl package, Glue job entry point, curated schema
athena/queries/  Athena SQL (also run locally with DuckDB)
infra/           Terraform: main stack, private_bucket module, tests, bootstrap/
.github/         GitHub Actions CI/CD
local/           local stand-ins: Spark runner for the Glue job, DuckDB runner for Athena
tests/           pytest tests for the transform and the SQL
data/            local "data lake" (git-ignored)
```

## Running it locally

Prerequisites: Node.js 22, [uv](https://docs.astral.sh/uv/), Java 17 or 21 (for
local Spark) and Terraform 1.10 or later. No database or Docker needed, and no AWS account.

```bash
make setup       # npm ci + uv sync (Python 3.12 venv in .venv)
make test        # Vitest, pytest and terraform test (mocked AWS)
make lint        # tsc, ESLint, Prettier, Ruff, terraform fmt
make pipeline    # backfill 2025 -> Spark transform -> DuckDB queries (about 2 minutes)
```

Or step by step:

```bash
make backfill    # fetch all of 2025 for the nine cities into data/lake/raw (about 3 MB)
make transform   # Glue job, locally: raw JSON -> data/lake/curated/hourly_weather (Parquet)
make query       # Athena SQL, locally with DuckDB: prints tables, writes docs/results/
make ingest      # fetch yesterday only, like the daily Lambda
make build       # bundle the Lambda into lambda/dist/index.mjs
```

## Results

To be written.

## Next steps

To be written.
