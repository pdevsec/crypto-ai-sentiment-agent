locals {
  project_slug = trimsuffix(trimprefix(regexreplace(lower(var.project_name), "[^a-z0-9]+", "-"), "-"), "-")

  base_tags = merge({
    Project = var.project_name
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

  all_parameter_names = distinct(concat(local.mandatory_parameter_names, var.additional_ssm_parameter_names))
}
