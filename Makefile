# Serverless AWS weather pipeline: common commands. Run `make help` for the list.

LAMBDA_DIR := lambda
LAKE_DIR   := $(CURDIR)/data/lake
YEAR       ?= 2025

.PHONY: help setup test lint format build ingest backfill clean

help:  ## Show this help
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN {FS = ":.*## "}; {printf "  %-16s %s\n", $$1, $$2}'

setup:  ## Install the Lambda's Node dependencies
	cd $(LAMBDA_DIR) && npm ci

test:  ## Run all tests
	cd $(LAMBDA_DIR) && npm test

lint:  ## Check types, lint rules and formatting
	cd $(LAMBDA_DIR) && npm run typecheck && npm run lint && npm run format:check

format:  ## Auto-format the code
	cd $(LAMBDA_DIR) && npm run format

build:  ## Bundle the Lambda into lambda/dist/index.mjs
	cd $(LAMBDA_DIR) && npm run build

ingest:  ## Fetch yesterday's weather into data/lake/raw (what the daily Lambda does)
	cd $(LAMBDA_DIR) && npm run ingest:local -- --out "$(LAKE_DIR)"

backfill:  ## Fetch a whole year into data/lake/raw (YEAR=2025 by default)
	cd $(LAMBDA_DIR) && npm run ingest:local -- --start $(YEAR)-01-01 --end $(YEAR)-12-31 --out "$(LAKE_DIR)"

clean:  ## Remove build output (keeps downloaded data)
	rm -rf $(LAMBDA_DIR)/dist $(LAMBDA_DIR)/coverage
