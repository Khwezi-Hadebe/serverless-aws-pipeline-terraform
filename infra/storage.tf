# Bucket names include the account ID so they are globally unique.

module "lake_bucket" {
  source        = "./modules/private_bucket"
  name          = "${local.name_prefix}-lake-${local.account_id}"
  versioning    = true # protects raw data from accidental overwrites
  force_destroy = var.lake_force_destroy
}

module "athena_results_bucket" {
  source            = "./modules/private_bucket"
  name              = "${local.name_prefix}-athena-results-${local.account_id}"
  expire_after_days = 30
  force_destroy     = true
}

# Glue job script, its Python library and Glue's temporary files.
module "artifacts_bucket" {
  source        = "./modules/private_bucket"
  name          = "${local.name_prefix}-artifacts-${local.account_id}"
  force_destroy = true
}
