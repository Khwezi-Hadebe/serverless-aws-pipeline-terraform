# Catalog and transform: Glue database, raw-zone crawler, curated table, PySpark job,
# and a daily workflow that runs the crawler and then the job.

resource "aws_glue_catalog_database" "weather" {
  name        = local.glue_database
  description = "Hourly weather for nine South African cities (Open-Meteo)"
}

# --- Raw zone: discovered by a crawler, so new ingest_date partitions appear by themselves ---

resource "aws_glue_crawler" "raw" {
  name          = "${local.name_prefix}-raw-crawler"
  role          = aws_iam_role.glue.arn
  database_name = aws_glue_catalog_database.weather.name
  table_prefix  = "raw_"
  description   = "Catalogs the Lambda's JSON files as raw_open_meteo, partitioned by ingest_date"

  s3_target {
    path = "s3://${module.lake_bucket.name}/${local.raw_prefix}/"
  }

  # Only look at folders added since the last crawl. AWS requires LOG for both
  # behaviours in this mode.
  recrawl_policy {
    recrawl_behavior = "CRAWL_NEW_FOLDERS_ONLY"
  }

  schema_change_policy {
    update_behavior = "LOG"
    delete_behavior = "LOG"
  }

  configuration = jsonencode({
    Version  = 1.0
    Grouping = { TableGroupingPolicy = "CombineCompatibleSchemas" }
  })
}

# --- Curated zone: defined here, not crawled, so the schema is reviewed in code ---
# Columns come from glue/schemas/hourly_weather.json, the same file the PySpark tests
# check the job's output against. Partition projection means Athena works out the
# partitions from the date range, so nothing has to register new days.

resource "aws_glue_catalog_table" "hourly_weather" {
  name          = "hourly_weather"
  database_name = aws_glue_catalog_database.weather.name
  description   = "One row per city per hour, South African time"
  table_type    = "EXTERNAL_TABLE"

  parameters = {
    classification                              = "parquet"
    "projection.enabled"                        = "true"
    "projection.observation_date.type"          = "date"
    "projection.observation_date.format"        = "yyyy-MM-dd"
    "projection.observation_date.range"         = "2020-01-01,NOW"
    "projection.observation_date.interval"      = "1"
    "projection.observation_date.interval.unit" = "DAYS"
    "storage.location.template"                 = "s3://${module.lake_bucket.name}/${local.curated_prefix}/observation_date=$${observation_date}/"
  }

  partition_keys {
    name    = "observation_date"
    type    = "string"
    comment = "YYYY-MM-DD, South African time"
  }

  storage_descriptor {
    location      = "s3://${module.lake_bucket.name}/${local.curated_prefix}/"
    input_format  = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetInputFormat"
    output_format = "org.apache.hadoop.hive.ql.io.parquet.MapredParquetOutputFormat"

    ser_de_info {
      serialization_library = "org.apache.hadoop.hive.ql.io.parquet.serde.ParquetHiveSerDe"
    }

    dynamic "columns" {
      for_each = local.curated_columns
      content {
        name    = columns.value.name
        type    = columns.value.type
        comment = columns.value.comment
      }
    }
  }
}

# --- The PySpark job and its code ---

# --extra-py-files needs a zip with the weather_etl/ package folder at its root.
data "archive_file" "weather_etl" {
  type        = "zip"
  output_path = "${path.module}/build/weather_etl.zip"

  dynamic "source" {
    for_each = fileset("${local.glue_dir}/weather_etl", "*.py")
    content {
      content  = file("${local.glue_dir}/weather_etl/${source.value}")
      filename = "weather_etl/${source.value}"
    }
  }
}

resource "aws_s3_object" "glue_job_script" {
  bucket = module.artifacts_bucket.name
  key    = "glue/transform_hourly_weather.py"
  source = local.glue_job_script
  etag   = filemd5(local.glue_job_script)
}

resource "aws_s3_object" "weather_etl" {
  bucket = module.artifacts_bucket.name
  key    = "glue/weather_etl.zip"
  source = data.archive_file.weather_etl.output_path
  etag   = data.archive_file.weather_etl.output_md5
}

resource "aws_glue_job" "transform" {
  name              = "${local.name_prefix}-transform-hourly-weather"
  description       = "Flattens a day's raw JSON into the curated Parquet table"
  role_arn          = aws_iam_role.glue.arn
  glue_version      = "5.0" # Spark 3.5, Python 3.11
  worker_type       = "G.1X"
  number_of_workers = var.glue_worker_count
  timeout           = 30 # minutes
  max_retries       = 1

  command {
    name            = "glueetl"
    python_version  = "3"
    script_location = "s3://${module.artifacts_bucket.name}/${aws_s3_object.glue_job_script.key}"
  }

  default_arguments = {
    "--extra-py-files"                   = "s3://${module.artifacts_bucket.name}/${aws_s3_object.weather_etl.key}"
    "--raw_path"                         = "s3://${module.lake_bucket.name}/${local.raw_prefix}"
    "--curated_path"                     = "s3://${module.lake_bucket.name}/${local.curated_prefix}"
    "--TempDir"                          = "s3://${module.artifacts_bucket.name}/glue/tmp/"
    "--job-language"                     = "python"
    "--enable-metrics"                   = "true"
    "--enable-continuous-cloudwatch-log" = "true"
  }

  execution_property {
    max_concurrent_runs = 1 # two runs writing the same partitions would race
  }
}

# --- Daily workflow: crawl the raw zone, then transform ---

resource "aws_glue_workflow" "daily" {
  name        = "${local.name_prefix}-daily"
  description = "Crawl new raw files, then build the curated table"
}

resource "aws_glue_trigger" "daily_start" {
  name          = "${local.name_prefix}-daily-start"
  workflow_name = aws_glue_workflow.daily.name
  type          = "SCHEDULED"
  schedule      = var.transform_schedule_utc

  actions {
    crawler_name = aws_glue_crawler.raw.name
  }
}

resource "aws_glue_trigger" "transform_after_crawl" {
  name          = "${local.name_prefix}-transform-after-crawl"
  workflow_name = aws_glue_workflow.daily.name
  type          = "CONDITIONAL"

  predicate {
    conditions {
      crawler_name = aws_glue_crawler.raw.name
      crawl_state  = "SUCCEEDED"
    }
  }

  actions {
    job_name = aws_glue_job.transform.name
  }
}

# --- IAM: Glue reads raw and artifacts, writes curated and temp files ---

data "aws_iam_policy_document" "glue_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["glue.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "glue" {
  name               = "${local.name_prefix}-glue"
  assume_role_policy = data.aws_iam_policy_document.glue_assume.json
}

# Catalog access, CloudWatch logs and metrics.
resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

data "aws_iam_policy_document" "glue_s3" {
  statement {
    sid       = "ListBuckets"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = [module.lake_bucket.arn, module.artifacts_bucket.arn]
  }

  statement {
    sid     = "ReadRawAndCode"
    actions = ["s3:GetObject"]
    resources = [
      "${module.lake_bucket.arn}/${local.raw_prefix}/*",
      "${module.artifacts_bucket.arn}/glue/*",
    ]
  }

  statement {
    sid     = "WriteCuratedAndTemp"
    actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = [
      "${module.lake_bucket.arn}/${local.curated_prefix}/*",
      "${module.artifacts_bucket.arn}/glue/tmp/*",
    ]
  }
}

resource "aws_iam_role_policy" "glue_s3" {
  name   = "lake-access"
  role   = aws_iam_role.glue.id
  policy = data.aws_iam_policy_document.glue_s3.json
}
