# Serverless AWS weather pipeline: common commands. Run `make help` for the list.

LAMBDA_DIR := lambda

.PHONY: help setup test lint format clean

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

clean:  ## Remove build output (keeps downloaded data)
	rm -rf $(LAMBDA_DIR)/dist $(LAMBDA_DIR)/coverage
