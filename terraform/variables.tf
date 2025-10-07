variable "aws_region" {
  description = "AWS region to deploy resources in."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short identifier used to name resources and SSM parameter paths."
  type        = string
  default     = "crypto-sentiment-agent"
}

variable "github_repo" {
  description = "GitHub repository in the form <owner>/<repo> used by GitHub Actions."
  type        = string
}

variable "ecr_repository_name" {
  description = "Name of the primary Amazon ECR repository for the agent."
  type        = string
  default     = "crypto-sentiment-agent"
}

variable "vpc_id" {
  description = "Optional VPC ID to launch the EC2 instance in. Defaults to the account's default VPC."
  type        = string
  default     = null
}

variable "public_subnet_ids" {
  description = "List of public subnet IDs to choose from. If empty, the first subnet of the target VPC will be used."
  type        = list(string)
  default     = []
}

variable "instance_type" {
  description = "EC2 instance type for the agent host."
  type        = string
  default     = "t3.medium"
}

variable "ssh_key_name" {
  description = "Optional existing EC2 key pair name to attach for SSH access."
  type        = string
  default     = null
}

variable "assign_public_ip" {
  description = "Whether to assign a public IP to the EC2 instance."
  type        = bool
  default     = true
}

variable "allowed_ssh_cidr_blocks" {
  description = "CIDR blocks allowed to SSH into the EC2 instance. Set to an empty list to disable SSH access."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "agent_container_port" {
  description = "Port exposed by the agent container. Mapped to port 8000 on the host."
  type        = number
  default     = 8000
}

variable "root_block_device_size" {
  description = "Size in GiB of the EC2 root EBS volume."
  type        = number
  default     = 20
}

variable "additional_ssm_parameter_names" {
  description = "Additional SSM parameter names (including path) to pull into the application .env file on the instance."
  type        = list(string)
  default     = []
}

variable "ssm_parameter_base_path" {
  description = "Base path (starting with a slash) for SSM parameters used by the application."
  type        = string
  default     = "/crypto-agent"
}

variable "database_url" {
  description = "Database connection string stored in SSM Parameter Store."
  type        = string
  sensitive   = true
}

variable "aws_access_key_id_parameter" {
  description = "AWS access key ID stored in SSM Parameter Store."
  type        = string
  sensitive   = true
}

variable "aws_secret_access_key_parameter" {
  description = "AWS secret access key stored in SSM Parameter Store."
  type        = string
  sensitive   = true
}

variable "coingecko_api_key" {
  description = "CoinGecko API key stored in SSM Parameter Store."
  type        = string
  sensitive   = true
}

variable "s3_bucket_name" {
  description = "S3 bucket name stored in SSM Parameter Store."
  type        = string
}

variable "bedrock_model_id" {
  description = "Bedrock model identifier stored in SSM Parameter Store."
  type        = string
}

variable "tags" {
  description = "Tags to apply to supported AWS resources."
  type        = map(string)
  default     = {}
}
