# Serverless AWS Weather Pipeline with Terraform

I built a serverless data pipeline on AWS that collects hourly weather for one city in
each of South Africa's nine provinces, catalogs and transforms it with AWS Glue, and
makes it queryable with Amazon Athena. Everything is provisioned with Terraform and
deployed with GitHub Actions. The whole pipeline also runs on a laptop, without an AWS
account, using the same code.

![Peak sun hours per day by city, 2025](docs/images/solar_potential.png)

## The problem

Weather drives two things South Africans think about a lot: electricity and water.

- **Solar.** Years of load-shedding pushed households and businesses onto rooftop solar.
  Whether a system pays off depends on how much sun a place gets, and especially how
  much it gets in winter, when days are short and national electricity demand peaks.
- **Heating and cooling.** How cold or hot a city gets drives how much electricity goes
  into heaters, geysers and air conditioners. Degree days are the standard way to
  measure that.
- **Rain.** Cape Town came close to "Day Zero" in 2018. Knowing when each region's rain
  falls (summer or winter) matters for dams and farming.

Public weather data exists, but it comes as one API call per place, as nested JSON. To
compare cities over time you need it collected every day, flattened into a table, and
stored somewhere cheap to query. That is a classic data engineering job, and a good fit
for serverless: the work is small, runs once a day, and should cost almost nothing when
idle.

## Architecture

```mermaid
flowchart LR
    OM["Open-Meteo<br/>historical weather API"]

    subgraph AWS["AWS, af-south-1 (Cape Town)"]
        SCH["EventBridge Scheduler<br/>03:00 SAST"] --> L["Lambda<br/>TypeScript, Node.js 22"]
        L -->|JSON Lines| RAW[("S3 raw zone<br/>raw/open_meteo/ingest_date=...")]
        GW["Glue workflow<br/>04:00 SAST"] --> CR["Glue crawler"]
        CR -->|then| JOB["Glue job<br/>PySpark"]
        CR -->|raw_open_meteo| CAT[("Glue Data Catalog")]
        RAW --> JOB
        JOB -->|Parquet| CUR[("S3 curated zone<br/>curated/hourly_weather/observation_date=...")]
        CUR --> ATH["Athena workgroup<br/>saved queries"]
        CAT -->|hourly_weather table| ATH
    end

    OM --> L
    TF["Terraform"] -. provisions .-> AWS
    GHA["GitHub Actions"] -. test, then terraform apply .-> TF
```

1. **Ingest.** At 03:00 South African time, EventBridge Scheduler invokes the Lambda. It
   fetches yesterday's hourly weather for the nine cities and writes one JSON Lines file
   per city into the raw zone, under an `ingest_date=` folder.
2. **Catalog.** At 04:00, a Glue workflow runs a crawler over the raw zone, so new
   folders show up in the Glue Data Catalog as partitions of `raw_open_meteo`.
3. **Transform.** When the crawler succeeds, the PySpark job reads that day's raw files,
   flattens them to one row per city per hour, de-duplicates, and writes Parquet
   partitioned by `observation_date`.
4. **Query.** The curated `hourly_weather` table is defined in Terraform with partition
   projection, so Athena can query new days straight away. The SQL in `athena/queries/`
   is saved in the Athena console as named queries.

## Tech stack

| Part | Tool |
|---|---|
| Ingestion | AWS Lambda, TypeScript on Node.js 22, AWS SDK v3, bundled with esbuild |
| Scheduling | EventBridge Scheduler (Lambda), Glue workflow and triggers (crawler, job) |
| Storage | Amazon S3: raw zone (JSON Lines), curated zone (Parquet) |
| Catalog and transform | AWS Glue: Data Catalog, crawler, PySpark job (Glue 5.0, Spark 3.5) |
| Query | Amazon Athena (engine v3); DuckDB as a local stand-in |
| Infrastructure | Terraform 1.10+, AWS provider 6, `terraform test` with mocked providers |
| CI/CD | GitHub Actions with OIDC (no stored AWS keys) |
| Quality | Vitest, ESLint, Prettier, tsc strict; pytest, Ruff; terraform fmt and validate |
| Charts | matplotlib |

## Data source

[Open-Meteo's historical weather API](https://open-meteo.com/en/docs/historical-weather-api):
free for non-commercial use, no API key. It serves ERA5 reanalysis data, topped up with
recent model data so yesterday is already available. For each city I collect six hourly
variables: temperature, relative humidity, precipitation, cloud cover, wind speed and
shortwave (solar) radiation, all in South African time.

The nine cities, one per province: Johannesburg, Cape Town, Durban, Gqeberha,
Bloemfontein, Polokwane, Mbombela, Upington and Mahikeng (`lambda/src/cities.ts`). I
picked Upington rather than Kimberley for the Northern Cape because it is the centre of
South Africa's large solar plants.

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
`raw/open_meteo/ingest_date=YYYY-MM-DD/<city>_<start>_<end>.json`. Re-running the same
request on the same day overwrites the same key, so retries don't create duplicates. If
one city fails, the others are still written and the run fails with the list of failed
cities, so the scheduler's retry kicks in.

To backfill in AWS, invoke the Lambda with `{"startDate": "2025-01-01", "endDate": "2025-12-31"}`.

## Glue transform (PySpark)

The Glue job turns one raw file per city (with an array per variable) into one row per
city per hour:

1. **Read** the day's raw partition with an explicit schema (`glue/weather_etl/schema.py`),
   so Spark never guesses types.
2. **Flatten** with `posexplode` over the time array, picking each variable at the same
   position, and rename columns to include units (`temperature_c`, `precipitation_mm`).
3. **De-duplicate**: if the same city and hour arrived twice (a backfill and a daily run),
   the most recent fetch wins.
4. **Write** Parquet with dynamic partition overwrite: only the days in this run are
   replaced, so re-running a day is safe and never touches other days.

The logic lives in the `weather_etl` package and has no Glue imports, so the same code
runs in tests and on my laptop. `glue/jobs/transform_hourly_weather.py` is the thin Glue
entry point. The curated table's columns are defined once, in
`glue/schemas/hourly_weather.json`: Terraform builds the catalog table from it, and a
test checks the Spark output matches it.

One detail worth knowing: Open-Meteo gives South African wall-clock times. The job sets
Spark's session timezone to UTC so those times are stored as they are, instead of being
shifted by whatever timezone the machine is in.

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
Parquet. It isn't Athena: I kept the SQL to functions both engines share (no integer
division, no engine-specific date formatting), and the tests run every file through
DuckDB so a typo shows up before it reaches AWS.

## Infrastructure (Terraform)

Everything in AWS is defined in `infra/`, one file per part of the pipeline:

| File | Creates |
|---|---|
| `storage.tf` | Three private buckets (lake, Athena results, Glue artifacts) via `modules/private_bucket`: public access blocked, encrypted, TLS-only, ACLs off |
| `lambda.tf` | The Node.js 22 Lambda (arm64), its log group, an IAM role that can only `PutObject` under `raw/`, and the 03:00 SAST schedule |
| `glue.tf` | Glue database, the raw-zone crawler, the curated table (partition projection on), the PySpark job (Glue 5.0, 2 workers) and the daily workflow |
| `athena.tf` | An Athena workgroup with a 1 GiB per-query scan limit, and every file in `athena/queries/` as a saved query |
| `bootstrap/` | One-time setup: the Terraform state bucket, GitHub's OIDC provider and the deploy role |

Some choices I made on purpose:

- **Region `af-south-1` (Cape Town)** by default, so the data stays in South Africa. It
  is an opt-in region, so it has to be enabled in the account first.
- **The raw zone is crawled; the curated table is defined in code.** New `ingest_date`
  folders appear in the catalog by themselves, while the curated schema stays reviewable
  in a pull request. Partition projection means nothing has to register new days.
- **No long-lived AWS keys.** GitHub Actions gets short-lived credentials through OIDC,
  and only jobs running in this repository's `production` environment can assume the role.
- **State in S3 with native locking** (`use_lockfile`, Terraform 1.10+), so no DynamoDB table.
- **Least privilege where it is cheap:** the Lambda can only write under `raw/`, Glue can
  only read `raw/` and write `curated/`. The deploy role is broader (see `bootstrap/main.tf`
  for why).

`infra/tests/pipeline.tftest.hcl` tests the configuration with **mocked AWS providers**,
so it needs no AWS account: naming, the Lambda runtime and bucket wiring, that the
table's columns match the schema file, that every SQL file becomes a saved query, the
Athena cost guard, that buckets block public access, and that a bad `environment` value
is rejected.

## CI/CD (GitHub Actions)

`.github/workflows/ci-cd.yml` runs on every push and pull request:

```mermaid
flowchart LR
    A["lambda: tsc, ESLint, Prettier, Vitest, esbuild"] --> D
    B["glue: Ruff, pytest with local Spark and DuckDB"] --> D
    C["terraform: fmt, validate, test with mocks"] --> D
    D{"push to main and<br/>AWS connected?"} -->|yes| E["deploy: OIDC role, terraform plan, apply"]
    D -->|no| F["deploy skipped"]
```

The deploy job only runs when the repository variable `AWS_DEPLOY_ROLE_ARN` is set, so
the pipeline stays green before AWS is connected. It reuses the Lambda bundle the test
job built, so what was tested is what ships.

## Project layout

```
lambda/          TypeScript ingestion Lambda and its tests
glue/            PySpark: weather_etl package, Glue job entry point, curated schema
athena/queries/  Athena SQL (also run locally with DuckDB)
infra/           Terraform: main stack, private_bucket module, tests, bootstrap/
.github/         GitHub Actions CI/CD
local/           local stand-ins (Spark runner, DuckDB runner), charts and chart theme
tests/           pytest tests for the transform, the SQL and the charts
docs/            query results and chart images
data/            local "data lake" (git-ignored)
```

## Running it locally

Prerequisites: Node.js 22, [uv](https://docs.astral.sh/uv/), Java 17 or 21 (for local
Spark) and Terraform 1.10 or later. No database, Docker or AWS account needed.

```bash
make setup       # npm ci + uv sync (Python 3.12 venv in .venv)
make test        # Vitest, pytest and terraform test (mocked AWS)
make lint        # tsc, ESLint, Prettier, Ruff, terraform fmt
make pipeline    # backfill 2025 -> Spark transform -> DuckDB queries -> charts (about a minute)
```

Or step by step:

```bash
make backfill    # fetch all of 2025 for the nine cities into data/lake/raw (3 MB)
make transform   # the Glue job, locally: raw JSON -> data/lake/curated/hourly_weather
make query       # the Athena SQL, locally with DuckDB: prints tables, writes docs/results/
make charts      # draws docs/images/*.png
make ingest      # fetch yesterday only, like the daily Lambda
make build       # bundle the Lambda into lambda/dist/index.mjs
```

`make backfill YEAR=2024` fetches another year. `data/` is git-ignored; nothing
downloaded is committed.

Deploying to AWS is a separate, deliberate step. The full checklist is in
[NEXT_STEPS.md](NEXT_STEPS.md); in short: apply `infra/bootstrap` once with an admin
profile, set three GitHub variables, then push to `main`.

## Results

These come from running the pipeline locally over all of 2025 (1 January to 31
December). Full tables are in `docs/results/`.

**Data quality.** 78,840 hourly rows: 9 cities × 365 days × 24 hours, with no missing
hours, no nulls and no duplicates. I ran the backfill twice on the same day and still got
78,840 rows, which is the de-duplication and idempotent writes doing their job.

### Solar: every city has good sun, but winter separates them

| City | Peak sun hours (year) | June and July | Rough yield of a 5 kW system |
|---|---:|---:|---:|
| Upington | 5.99 | 3.76 | 8,192 kWh a year |
| Bloemfontein | 5.69 | 3.72 | 7,786 |
| Mahikeng | 5.61 | 4.25 | 7,673 |
| Polokwane | 5.60 | 4.40 | 7,668 |
| Cape Town | 5.41 | 2.41 | 7,406 |
| Johannesburg | 5.39 | 4.25 | 7,382 |
| Gqeberha | 5.16 | 2.88 | 7,069 |
| Mbombela | 5.13 | 4.09 | 7,021 |
| Durban | 4.55 | 3.24 | 6,234 |

- Upington is the sunniest of the nine, which matches why the big solar plants are there.
  Durban, with its humid, cloudy summers, gets about 24% less sun.
- **Winter is the real difference.** Cape Town averages 5.4 peak sun hours over the year
  but only 2.4 in June and July, a drop of 55%, the steepest of the nine (winter is its
  rainy season). Polokwane and Johannesburg keep more than 4.2. A Cape Town system sized
  on the annual average would fall well short in winter.
- The yield column is a rule of thumb (peak sun hours × 5 kW × 0.75 for losses), useful
  for comparing cities, not for sizing a real system.

### Heating and cooling

![Heating and cooling degree days by city, 2025](docs/images/degree_days.png)

- Johannesburg and Bloemfontein are heating cities: 76% and 63% of their degree days are
  heating. Bloemfontein had the most frost (8 days, down to -3.1 °C).
- Upington is the extreme: 1,887 cooling degree days and **87 days at 35 °C or hotter**,
  peaking at 41.4 °C, yet it still dropped to -1 °C in winter.
- Durban needs almost no heating (8% of its degree days).

### Rainfall: two seasons

![Monthly rainfall in Johannesburg and Cape Town, 2025](docs/images/rainfall_seasons.png)

- 87% of Cape Town's rain fell from April to September. Everywhere else, most rain fell
  in summer: Johannesburg got only 19% of its rain in those months, Polokwane 11%.
- Durban was the wettest city (1,025 mm), Upington the driest (378 mm, on only 46 rain days).

### Caveats

- This is **reanalysis data** (a weather model constrained by observations, on a grid of
  roughly 10 to 25 km), not readings from a weather station in each town. Temperature
  and sun should be close. Rainfall is less reliable: several totals (Upington's 378 mm,
  Mahikeng's 902 mm) are well above the long-term averages I'd expect, so 2025 may have
  been a wet year, or the model may be off for those grid cells. I'd check against South
  African Weather Service station data before relying on rainfall figures.
- One year is one year. Comparing cities is fair; calling anything a trend is not.
- The AWS side has been validated and tested with mocks, but not yet deployed. See
  NEXT_STEPS.md.

### Rough running cost

Lambda, S3, the scheduler and Athena at this size are within or close to the AWS free
tier. Glue is the main cost: the job runs with 2 workers for a few minutes a day, and
crawlers are billed with a 10-minute minimum per run. My estimate is a few US dollars a
month, mostly Glue. I haven't confirmed it on a real bill, so check it with the AWS
pricing calculator for `af-south-1`, and set a budget alert before deploying.

## Next steps

- **Alerting:** CloudWatch alarms on Lambda errors and failed Glue runs, sent to email via SNS.
- **Data quality gate:** run the `02_data_quality` checks inside the Glue job and fail
  the run when a city is missing hours, instead of checking afterwards.
- **Join with electricity data:** compare daily degree days with Eskom demand from my
  SA Electricity Grid Platform project.
- **Apache Iceberg** for the curated table, to get proper upserts and time travel
  instead of partition overwrites.
- **Tighter deploy role:** replace PowerUserAccess with a hand-written policy.
- **Validate rainfall** against SAWS station data for a few cities.
