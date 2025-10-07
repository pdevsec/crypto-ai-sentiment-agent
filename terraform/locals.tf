locals {
  project_slug = trimsuffix(trimprefix(regexreplace(lower(var.project_name), "[^a-z0-9]+", "-"), "-"), "-")

  base_tags = merge({
    Project     = var.project_name
    Environment = "production"
  }, var.tags)

  parameter_base_path = "/${var.project_name}"

  mandatory_parameter_suffixes = [
    "AGENT_IMAGE",
    "PGVECTOR_IMAGE",
    "POSTGRES_DB",
    "POSTGRES_USER",
    "POSTGRES_PASSWORD"
  ]

  mandatory_parameter_names = [for suffix in local.mandatory_parameter_suffixes : "${local.parameter_base_path}/${suffix}"]

  normalized_ssm_base_path          = trimsuffix(var.ssm_parameter_base_path, "/")
  normalized_ssm_base_path_no_slash = trimprefix(local.normalized_ssm_base_path, "/")

  secret_parameter_suffixes = [
    "database/url",
    "aws/access-key-id",
    "aws/secret-access-key",
    "coingecko/api-key",
    "s3/bucket-name",
    "bedrock/model-id"
  ]

  secret_parameter_names = [for suffix in local.secret_parameter_suffixes : "${local.normalized_ssm_base_path}/${suffix}"]

  all_parameter_names = distinct(concat(local.mandatory_parameter_names, local.secret_parameter_names, var.additional_ssm_parameter_names))
}
