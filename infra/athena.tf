# Query: an Athena workgroup with a cost guard, and the SQL in athena/queries saved as
# named queries so they show up ready to run in the Athena console.

resource "aws_athena_workgroup" "weather" {
  name          = "${local.name_prefix}-weather"
  description   = "Queries over the SA weather data lake"
  force_destroy = true

  configuration {
    enforce_workgroup_configuration    = true
    publish_cloudwatch_metrics_enabled = true
    bytes_scanned_cutoff_per_query     = var.athena_bytes_scanned_cutoff

    engine_version {
      selected_engine_version = "Athena engine version 3"
    }

    result_configuration {
      output_location = "s3://${module.athena_results_bucket.name}/results/"

      encryption_configuration {
        encryption_option = "SSE_S3"
      }
    }
  }
}

resource "aws_athena_named_query" "weather" {
  for_each = local.athena_query_files

  name        = trimsuffix(each.value, ".sql")
  description = "From athena/queries/${each.value}. Run 01 first: it creates the view the others use."
  workgroup   = aws_athena_workgroup.weather.id
  database    = aws_glue_catalog_database.weather.name
  query       = file("${local.athena_query_dir}/${each.value}")
}
