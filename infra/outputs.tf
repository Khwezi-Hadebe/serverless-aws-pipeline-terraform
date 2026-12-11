output "lake_bucket" {
  description = "Data lake bucket (raw/ and curated/ prefixes)."
  value       = module.lake_bucket.name
}

output "athena_results_bucket" {
  value = module.athena_results_bucket.name
}

output "ingest_lambda_name" {
  description = "Invoke with {\"startDate\": \"2025-01-01\", \"endDate\": \"2025-12-31\"} to backfill."
  value       = aws_lambda_function.ingest.function_name
}

output "glue_database" {
  value = aws_glue_catalog_database.weather.name
}

output "glue_workflow" {
  description = "Start it by hand with: aws glue start-workflow-run --name <this>"
  value       = aws_glue_workflow.daily.name
}

output "glue_job" {
  value = aws_glue_job.transform.name
}

output "athena_workgroup" {
  value = aws_athena_workgroup.weather.name
}
