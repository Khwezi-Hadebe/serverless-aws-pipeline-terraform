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

## Project layout

```
lambda/        TypeScript ingestion Lambda and its tests
```

## Running it locally

Prerequisites: Node.js 22.

```bash
make setup   # install Node dependencies
make test    # run the tests
make lint    # type-check, lint and format-check
```

## Results

To be written.

## Next steps

To be written.
