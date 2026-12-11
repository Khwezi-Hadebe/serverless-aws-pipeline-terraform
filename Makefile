# Serverless AWS weather pipeline: common commands. Run `make help` for the list.

LAMBDA_DIR := lambda
LAKE_DIR   := $(CURDIR)/data/lake
YEAR       ?= 2025
PY         := PYTHONPATH=glue uv run python
PY_SRC     := glue local tests

.PHONY: help setup test lint format build ingest backfill transform query charts pipeline \
        tf-init tf-test tf-plan clean

help:  ## Show this help
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  %-16s %s\n", $$1, $$2}'

setup:  ## Install Node and Python (uv, Python 3.12) dependencies
	cd $(LAMBDA_DIR) && npm ci
	uv sync --python 3.12

test: tf-test  ## Run all tests (TypeScript, PySpark, Terraform)
	cd $(LAMBDA_DIR) && npm test
	uv run pytest

lint:  ## Check types, lint rules and formatting
	cd $(LAMBDA_DIR) && npm run typecheck && npm run lint && npm run format:check
	uv run ruff check $(PY_SRC)
	uv run ruff format --check $(PY_SRC)
	terraform fmt -check -recursive infra

format:  ## Auto-format the code
	cd $(LAMBDA_DIR) && npm run format
	uv run ruff check --fix $(PY_SRC)
	uv run ruff format $(PY_SRC)
	terraform fmt -recursive infra

build:  ## Bundle the Lambda into lambda/dist/index.mjs
	cd $(LAMBDA_DIR) && npm run build

ingest:  ## Fetch yesterday's weather into data/lake/raw (what the daily Lambda does)
	cd $(LAMBDA_DIR) && npm run ingest:local -- --out "$(LAKE_DIR)"

backfill:  ## Fetch a whole year into data/lake/raw (YEAR=2025 by default)
	cd $(LAMBDA_DIR) && npm run ingest:local -- --start $(YEAR)-01-01 --end $(YEAR)-12-31 --out "$(LAKE_DIR)"

transform:  ## Run the Glue PySpark transform locally: raw JSON -> curated Parquet
	$(PY) local/run_transform.py

query:  ## Run the Athena SQL locally with DuckDB; writes docs/results/
	$(PY) local/athena_local.py

charts:  ## Draw the README charts into docs/images/ from the local results
	PYTHONPATH=glue:local uv run python local/charts.py

pipeline: backfill transform query charts  ## The whole pipeline, locally, for YEAR

tf-init:  ## Initialise Terraform without a backend (enough for validate and test)
	cd infra && terraform init -backend=false -input=false
	cd infra/bootstrap && terraform init -backend=false -input=false

tf-test: tf-init  ## Validate Terraform and run its tests (mocked AWS, no credentials)
	cd infra && terraform validate && terraform test
	cd infra/bootstrap && terraform validate

tf-plan: build  ## Plan against a real AWS account (needs AWS_PROFILE and infra/backend.hcl)
	cd infra && terraform init -backend-config=backend.hcl && terraform plan

clean:  ## Remove build output (keeps downloaded data)
	rm -rf $(LAMBDA_DIR)/dist $(LAMBDA_DIR)/coverage .pytest_cache .ruff_cache spark-warehouse infra/build
