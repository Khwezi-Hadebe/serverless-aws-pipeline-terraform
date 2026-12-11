locals {
  name_prefix = "${var.project}-${var.environment}"
  account_id  = data.aws_caller_identity.current.account_id

  # Catalog names cannot contain hyphens.
  glue_database = replace("${local.name_prefix}_weather", "-", "_")

  # Paths inside the data lake bucket.
  raw_prefix     = "raw/open_meteo"
  curated_prefix = "curated/hourly_weather"

  # Source files outside this folder.
  lambda_dist_dir    = "${path.module}/../lambda/dist"
  glue_dir           = "${path.module}/../glue"
  glue_job_script    = "${local.glue_dir}/jobs/transform_hourly_weather.py"
  athena_query_dir   = "${path.module}/../athena/queries"
  curated_columns    = jsondecode(file("${local.glue_dir}/schemas/hourly_weather.json"))
  athena_query_files = fileset(local.athena_query_dir, "*.sql")
}
