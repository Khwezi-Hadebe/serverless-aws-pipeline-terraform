# Tests with mocked providers: no AWS account or credentials needed, and nothing real
# is created. Runs use `apply` (the default) so computed values such as bucket names
# are known; against mock providers that only builds fake state in memory.
# Run with: cd infra && terraform init -backend=false && terraform test

mock_provider "aws" {
  # IAM policy documents must render as JSON for the roles and policies that use them.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
  # Resources that other resources reference by ARN need ARN-shaped mock values.
  mock_resource "aws_iam_role" {
    defaults = {
      arn = "arn:aws:iam::123456789012:role/mock"
    }
  }
  mock_resource "aws_lambda_function" {
    defaults = {
      arn = "arn:aws:lambda:af-south-1:123456789012:function:mock"
    }
  }
  mock_resource "aws_s3_bucket" {
    defaults = {
      arn = "arn:aws:s3:::mock-bucket"
    }
  }
}

mock_provider "archive" {}

variables {
  environment = "dev"
}

run "names_follow_the_convention" {
  assert {
    condition     = module.lake_bucket.name == "sa-weather-dev-lake-123456789012"
    error_message = "Lake bucket name should be <project>-<env>-lake-<account>."
  }

  assert {
    condition     = aws_glue_catalog_database.weather.name == "sa_weather_dev_weather"
    error_message = "Glue database names must use underscores, not hyphens."
  }
}

run "lambda_is_configured_for_node_22" {
  assert {
    condition     = aws_lambda_function.ingest.runtime == "nodejs22.x"
    error_message = "The ingestion Lambda must run on Node.js 22."
  }

  assert {
    condition     = aws_lambda_function.ingest.handler == "index.handler"
    error_message = "Handler must match the esbuild output (dist/index.mjs, export handler)."
  }

  assert {
    condition     = aws_lambda_function.ingest.environment[0].variables["LAKE_BUCKET"] == "sa-weather-dev-lake-123456789012"
    error_message = "The Lambda must be told which bucket to write to."
  }

  assert {
    condition     = aws_scheduler_schedule.daily_ingest.schedule_expression_timezone == "Africa/Johannesburg"
    error_message = "The daily schedule should be in South African time."
  }
}

run "glue_job_and_catalog" {
  assert {
    condition     = aws_glue_job.transform.glue_version == "5.0"
    error_message = "Glue 5.0 matches the Spark 3.5 version the tests run against."
  }

  assert {
    condition     = strcontains(aws_glue_job.transform.default_arguments["--extra-py-files"], "weather_etl.zip")
    error_message = "The job needs the weather_etl package."
  }

  assert {
    condition     = length(aws_glue_catalog_table.hourly_weather.storage_descriptor[0].columns) == length(jsondecode(file("../glue/schemas/hourly_weather.json")))
    error_message = "Curated table columns must come from glue/schemas/hourly_weather.json."
  }

  assert {
    condition     = aws_glue_catalog_table.hourly_weather.parameters["projection.enabled"] == "true"
    error_message = "The curated table should use partition projection."
  }

  assert {
    condition     = aws_glue_crawler.raw.s3_target[0].path == "s3://sa-weather-dev-lake-123456789012/raw/open_meteo/"
    error_message = "The crawler should catalog the raw zone only."
  }
}

run "athena_has_a_cost_guard_and_every_query" {
  assert {
    condition     = aws_athena_workgroup.weather.configuration[0].bytes_scanned_cutoff_per_query == 1073741824
    error_message = "Athena queries should be capped at 1 GiB scanned."
  }

  assert {
    condition     = length(aws_athena_named_query.weather) == length(fileset("../athena/queries", "*.sql"))
    error_message = "Every SQL file should become a named query."
  }
}

run "rejects_an_unknown_environment" {
  command = plan

  variables {
    environment = "staging"
  }

  expect_failures = [var.environment]
}

run "buckets_are_private_and_encrypted" {
  command = plan

  module {
    source = "./modules/private_bucket"
  }

  variables {
    name              = "example-bucket"
    expire_after_days = 30
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.this.block_public_acls,
      aws_s3_bucket_public_access_block.this.block_public_policy,
      aws_s3_bucket_public_access_block.this.ignore_public_acls,
      aws_s3_bucket_public_access_block.this.restrict_public_buckets,
    ])
    error_message = "All public access must be blocked."
  }

  assert {
    condition     = one(aws_s3_bucket_server_side_encryption_configuration.this.rule).apply_server_side_encryption_by_default[0].sse_algorithm == "AES256"
    error_message = "Buckets must be encrypted at rest."
  }

  assert {
    condition     = length(aws_s3_bucket_lifecycle_configuration.this) == 1
    error_message = "expire_after_days should add a lifecycle rule."
  }
}
