# Ingestion: EventBridge Scheduler -> Lambda -> S3 raw zone.

# Run `make build` (or the CI build step) first so lambda/dist exists.
data "archive_file" "ingest_lambda" {
  type        = "zip"
  source_dir  = local.lambda_dist_dir
  output_path = "${path.module}/build/ingest-lambda.zip"
}

resource "aws_lambda_function" "ingest" {
  function_name    = "${local.name_prefix}-ingest"
  description      = "Pulls hourly Open-Meteo weather for nine SA cities into the raw zone"
  role             = aws_iam_role.ingest_lambda.arn
  runtime          = "nodejs22.x"
  handler          = "index.handler"
  architectures    = ["arm64"] # cheaper than x86 for the same work
  filename         = data.archive_file.ingest_lambda.output_path
  source_code_hash = data.archive_file.ingest_lambda.output_base64sha256
  memory_size      = 256
  timeout          = 300 # a one-year backfill for nine cities takes well under a minute

  environment {
    variables = {
      LAKE_BUCKET  = module.lake_bucket.name
      RAW_PREFIX   = local.raw_prefix
      NODE_OPTIONS = "--enable-source-maps"
    }
  }

  depends_on = [aws_cloudwatch_log_group.ingest_lambda]
}

resource "aws_cloudwatch_log_group" "ingest_lambda" {
  name              = "/aws/lambda/${local.name_prefix}-ingest"
  retention_in_days = var.log_retention_days
}

# --- IAM: the Lambda may write logs and put objects under the raw prefix only ---

data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ingest_lambda" {
  name               = "${local.name_prefix}-ingest-lambda"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "ingest_lambda_logs" {
  role       = aws_iam_role.ingest_lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "ingest_lambda_s3" {
  statement {
    actions   = ["s3:PutObject"]
    resources = ["${module.lake_bucket.arn}/${local.raw_prefix}/*"]
  }
}

resource "aws_iam_role_policy" "ingest_lambda_s3" {
  name   = "write-raw-zone"
  role   = aws_iam_role.ingest_lambda.id
  policy = data.aws_iam_policy_document.ingest_lambda_s3.json
}

# --- Daily schedule, in South African time ---

resource "aws_scheduler_schedule" "daily_ingest" {
  name                         = "${local.name_prefix}-daily-ingest"
  schedule_expression          = var.ingest_schedule
  schedule_expression_timezone = "Africa/Johannesburg"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = aws_lambda_function.ingest.arn
    role_arn = aws_iam_role.scheduler.arn
    input    = jsonencode({}) # empty event = fetch yesterday

    retry_policy {
      maximum_retry_attempts = 2
    }
  }
}

data "aws_iam_policy_document" "scheduler_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["scheduler.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_iam_role" "scheduler" {
  name               = "${local.name_prefix}-scheduler"
  assume_role_policy = data.aws_iam_policy_document.scheduler_assume.json
}

data "aws_iam_policy_document" "scheduler_invoke" {
  statement {
    actions   = ["lambda:InvokeFunction"]
    resources = [aws_lambda_function.ingest.arn]
  }
}

resource "aws_iam_role_policy" "scheduler_invoke" {
  name   = "invoke-ingest-lambda"
  role   = aws_iam_role.scheduler.id
  policy = data.aws_iam_policy_document.scheduler_invoke.json
}
