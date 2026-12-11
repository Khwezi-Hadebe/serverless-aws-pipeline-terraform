# Next steps (things to do by hand)

Everything below needs a person: accounts, credentials, spending money, or checking
something I could not check from this machine.

## What was verified locally, and what was not

Verified on this laptop (macOS, Node 22.23, Python 3.12, Java 21, Terraform 1.17.3):

- `make test`: 33 Vitest tests, 19 pytest tests (PySpark 3.5.9 in local mode, DuckDB),
  6 Terraform tests with mocked AWS providers, `terraform validate` for both stacks.
- `make lint`: tsc (strict), ESLint, Prettier, Ruff, `terraform fmt`.
- `make pipeline`: real Open-Meteo data for all of 2025, the Spark transform, the SQL
  through DuckDB and the charts. The README results come from this run.
- `npm run build`: the Lambda bundle loads and exports `handler`.

Not verified (needs AWS, or GitHub):

- [ ] Nothing has been deployed. `terraform plan` and `apply` against a real account
      have not been run, so there may be account-level surprises (service quotas, the
      af-south-1 opt-in, IAM propagation timing on the first apply).
- [ ] The Glue job has not run in real Glue. The `weather_etl` logic is tested with
      local Spark 3.5, but the Glue entry point (`glue/jobs/transform_hourly_weather.py`,
      which imports `awsglue`) has only been checked by reading it and by Ruff.
- [ ] The Athena SQL has only run in DuckDB. I kept it to functions both engines share,
      but run each saved query once in the Athena console to confirm.
- [ ] The Glue crawler's output table (`raw_open_meteo`) has not been seen. The job does
      not depend on it, but check it looks sensible.
- [ ] The GitHub Actions workflow has not run on GitHub. The YAML parses and each step
      matches a command that passes locally.

## 1. Push and check CI (no AWS needed)

1. Push the commits as usual. The `CI/CD` workflow should go green: the three test jobs
   run, and **Deploy to AWS is skipped** because no AWS variables are set yet. That is
   expected.
2. If a CI job fails, open its log. The likeliest cause is a version difference on the
   GitHub runner (for example Java or the Terraform download).

## 2. AWS account (only if you want to deploy)

Deploying costs money (my estimate is a few US dollars a month, mostly Glue; not
confirmed on a real bill).

1. Use an AWS account you control. Turn on MFA for the root user and don't use root
   for anything below.
2. **Set a budget alert** first: Billing, Budgets, create a monthly cost budget of, say,
   USD 10 with an email alert.
3. **Enable the Cape Town region**: Account settings, AWS Regions, enable
   `Africa (Cape Town) af-south-1`. It is opt-in and can take a few minutes. (If you
   prefer not to, use `eu-west-1` and change `aws_region` everywhere below.)
4. Install the AWS CLI and sign in with an admin profile, ideally through IAM Identity
   Center (SSO): `aws configure sso`, then `export AWS_PROFILE=<profile>`. Don't create
   long-lived access keys and never commit them. `.env.example` shows the variables;
   copy it to `.env` (git-ignored) if useful.

## 3. Bootstrap (once)

```bash
cd infra/bootstrap
cp terraform.tfvars.example terraform.tfvars
# edit github_repository to your real "owner/repo" on GitHub
terraform init
terraform apply
```

Note the two outputs, `state_bucket` and `deploy_role_arn`. The bootstrap's own state
file (`infra/bootstrap/terraform.tfstate`) stays on your laptop and is git-ignored: keep
a copy somewhere safe.

## 4. Connect GitHub to AWS

In the GitHub repository, under Settings:

1. **Environments**: create an environment called exactly `production`. Optionally add
   yourself as a required reviewer, so every deploy waits for your approval.
2. **Secrets and variables, Actions, Variables** (variables, not secrets; none of these
   are sensitive):
   - `AWS_DEPLOY_ROLE_ARN` = the `deploy_role_arn` output
   - `TF_STATE_BUCKET` = the `state_bucket` output
   - `AWS_REGION` = `af-south-1`
3. Re-run the latest workflow on `main` (Actions, CI/CD, Re-run all jobs). Deploy now runs.

Alternatively, deploy from your laptop once to see it work:

```bash
cp infra/backend.hcl.example infra/backend.hcl         # fill in the state bucket
cp infra/terraform.tfvars.example infra/terraform.tfvars
make tf-plan
cd infra && terraform apply
```

## 5. Run the pipeline in AWS

1. **Backfill 2025**: Lambda console, the `sa-weather-prod-ingest` function, Test, with
   the event `{"startDate": "2025-01-01", "endDate": "2025-12-31"}`. Or:
   `aws lambda invoke --function-name sa-weather-prod-ingest --payload '{"startDate":"2025-01-01","endDate":"2025-12-31"}' --cli-binary-format raw-in-base64-out out.json`
2. **Run the Glue workflow** for today's ingest date: Glue console, Workflows,
   `sa-weather-prod-daily`, Run. Or: `aws glue start-workflow-run --name sa-weather-prod-daily`.
3. **Query in Athena**: choose the `sa-weather-prod-weather` workgroup, open Saved
   queries, run `01_create_daily_city_weather_view` first, then the others. Compare the
   numbers with `docs/results/`; they should match the local run.
4. Leave it for a day and check the scheduled run worked: a new `ingest_date=` folder in
   S3 and a successful Glue workflow run.

## 6. Screenshots for the README

Save to `docs/screenshots/` and add them to the README's Results section:

- [ ] `github-actions-green.png`: the CI/CD run with all four jobs green
- [ ] `s3-raw-zone.png`: the lake bucket showing `raw/open_meteo/ingest_date=...` folders
- [ ] `glue-workflow-run.png`: the workflow graph (trigger, crawler, job) after a successful run
- [ ] `glue-catalog-table.png`: the `hourly_weather` table schema in the Data Catalog
- [ ] `athena-solar-query.png`: `03_solar_potential_by_city` results in the Athena console
- [ ] `lambda-logs.png`: CloudWatch log lines from a scheduled Lambda run

## 7. Tear down (to stop paying)

```bash
cd infra && terraform destroy            # the lake bucket must be empty, unless
                                         # lake_force_destroy = true in terraform.tfvars
cd bootstrap && terraform destroy        # only when you no longer need CI deploys
```

The state bucket is versioned and deliberately not force-destroyable, so empty it
(including old versions) in the S3 console before destroying the bootstrap stack.

Then delete the GitHub variables so the deploy job is skipped again.
