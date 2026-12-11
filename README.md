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

## Project layout

```
lambda/        TypeScript ingestion Lambda and its tests
data/          local "data lake" (git-ignored)
```

## Running it locally

Prerequisites: Node.js 22.

```bash
make setup      # install Node dependencies
make test       # run the tests
make lint       # type-check, lint and format-check
make backfill   # fetch all of 2025 for the nine cities into data/lake/raw (about 3 MB)
make ingest     # fetch yesterday only, like the daily Lambda
make build      # bundle the Lambda into lambda/dist/index.mjs
```

## Results

To be written.

## Next steps

To be written.
