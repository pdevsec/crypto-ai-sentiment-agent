data "aws_caller_identity" "current" {}

data "aws_vpc" "default" {
  count   = var.vpc_id == null ? 1 : 0
  default = true
}

locals {
  target_vpc_id = var.vpc_id != null ? var.vpc_id : data.aws_vpc.default[0].id
}

data "aws_subnets" "selected" {
  count = length(var.public_subnet_ids) == 0 ? 1 : 0

  filter {
    name   = "vpc-id"
    values = [local.target_vpc_id]
  }
}

locals {
  subnet_ids = length(var.public_subnet_ids) > 0 ? var.public_subnet_ids : data.aws_subnets.selected[0].ids
  subnet_id  = local.subnet_ids[0]
}

data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

resource "aws_security_group" "agent" {
  name        = "crypto-agent-sg"
  description = "Security group for crypto sentiment agent"
  vpc_id      = local.target_vpc_id

  dynamic "ingress" {
    for_each = var.allowed_ssh_cidr_blocks
    content {
      description = "SSH access"
      from_port   = 22
      to_port     = 22
      protocol    = "tcp"
      cidr_blocks = [ingress.value]
    }
  }

  ingress {
    description     = "HTTP from CloudFront"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    prefix_list_ids = [data.aws_ec2_managed_prefix_list.cloudfront.id]
  }

  ingress {
    description     = "HTTPS from CloudFront"
    from_port       = 443
    to_port         = 443
    protocol        = "tcp"
    prefix_list_ids = [data.aws_ec2_managed_prefix_list.cloudfront.id]
  }

  ingress {
    description     = "API access from CloudFront"
    from_port       = 8000
    to_port         = 8000
    protocol        = "tcp"
    prefix_list_ids = [data.aws_ec2_managed_prefix_list.cloudfront.id]
  }

  ingress {
    description = "PostgreSQL local only"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = ["127.0.0.1/32"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = local.base_tags
}

resource "aws_ecr_repository" "agent" {
  name                 = var.ecr_repository_name
  image_tag_mutability = "MUTABLE"
  force_delete         = false

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = local.base_tags
}

resource "aws_ecr_repository" "pgvector" {
  name                 = "${local.project_slug}-pgvector"
  image_tag_mutability = "MUTABLE"
  force_delete         = false

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
  }

  tags = local.base_tags
}

resource "aws_ecr_lifecycle_policy" "agent" {
  repository = aws_ecr_repository.agent.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 10
        description  = "Keep last 10 images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = 10
        }
        action = {
          type = "expire"
        }
      }
    ]
  })
}

resource "aws_ecr_lifecycle_policy" "pgvector" {
  repository = aws_ecr_repository.pgvector.name

  policy = aws_ecr_lifecycle_policy.agent.policy
}

resource "random_password" "postgres" {
  length              = 24
  special             = true
  override_characters = "!@#%^*-_=+"
}

resource "aws_ssm_parameter" "agent_image" {
  name        = local.mandatory_parameter_names[0]
  description = "Docker image for the agent service"
  type        = "String"
  value       = "${aws_ecr_repository.agent.repository_url}:latest"
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "pgvector_image" {
  name        = local.mandatory_parameter_names[1]
  description = "Docker image for the pgvector Postgres service"
  type        = "String"
  value       = "${aws_ecr_repository.pgvector.repository_url}:latest"
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "postgres_db" {
  name        = local.mandatory_parameter_names[2]
  description = "Default Postgres database name"
  type        = "String"
  value       = "agentic_ai"
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "postgres_user" {
  name        = local.mandatory_parameter_names[3]
  description = "Default Postgres database user"
  type        = "String"
  value       = "agentic"
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "postgres_password" {
  name        = local.mandatory_parameter_names[4]
  description = "Randomly generated Postgres password"
  type        = "SecureString"
  value       = random_password.postgres.result
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "database_url" {
  name        = "${local.normalized_ssm_base_path}/database/url"
  description = "Database connection string for the crypto agent"
  type        = "SecureString"
  value       = var.database_url
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "aws_access_key_id" {
  name        = "${local.normalized_ssm_base_path}/aws/access-key-id"
  description = "AWS access key ID for the crypto agent"
  type        = "SecureString"
  value       = var.aws_access_key_id_parameter
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "aws_secret_access_key" {
  name        = "${local.normalized_ssm_base_path}/aws/secret-access-key"
  description = "AWS secret access key for the crypto agent"
  type        = "SecureString"
  value       = var.aws_secret_access_key_parameter
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "coingecko_api_key" {
  name        = "${local.normalized_ssm_base_path}/coingecko/api-key"
  description = "CoinGecko API key"
  type        = "SecureString"
  value       = var.coingecko_api_key
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "s3_bucket_name" {
  name        = "${local.normalized_ssm_base_path}/s3/bucket-name"
  description = "S3 bucket name used by the crypto agent"
  type        = "String"
  value       = var.s3_bucket_name
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_ssm_parameter" "bedrock_model_id" {
  name        = "${local.normalized_ssm_base_path}/bedrock/model-id"
  description = "Bedrock model identifier"
  type        = "String"
  value       = var.bedrock_model_id
  overwrite   = true
  tags        = local.base_tags
}

resource "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
  client_id_list = [
    "sts.amazonaws.com"
  ]
  thumbprint_list = [
    "6938fd4d98bab03faadb97b34396831e3780aea1"
  ]
}

resource "aws_iam_role" "github_actions" {
  name = "${local.project_slug}-github-actions"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = aws_iam_openid_connect_provider.github.arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          }
          StringLike = {
            "token.actions.githubusercontent.com:sub" = "repo:${var.github_repo}:*"
          }
        }
      }
    ]
  })

  tags = local.base_tags
}

locals {
  parameter_store_arns = distinct([
    "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/${var.project_name}/*",
    "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter/${local.normalized_ssm_base_path_no_slash}/*"
  ])

  github_actions_policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ECRPush"
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken",
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:DescribeRepositories",
          "ecr:DescribeImages",
          "ecr:ListImages"
        ]
        Resource = "*"
      },
      {
        Sid    = "ParameterAccess"
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath",
          "ssm:PutParameter",
          "ssm:AddTagsToResource"
        ]
        Resource = local.parameter_store_arns
      },
      {
        Sid    = "SendCommand"
        Effect = "Allow"
        Action = [
          "ssm:SendCommand",
          "ssm:ListCommands",
          "ssm:ListCommandInvocations",
          "ssm:GetCommandInvocation"
        ]
        Resource = "*"
      },
      {
        Sid    = "DescribeInfrastructure"
        Effect = "Allow"
        Action = [
          "ec2:DescribeInstances",
          "ec2:DescribeInstanceStatus"
        ]
        Resource = "*"
      }
    ]
  }
}

resource "aws_iam_role_policy" "github_actions" {
  name   = "${local.project_slug}-github-actions"
  role   = aws_iam_role.github_actions.id
  policy = jsonencode(local.github_actions_policy)
}

resource "aws_iam_role_policy_attachment" "github_actions_ecr_full_access" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryFullAccess"
}

resource "aws_iam_role_policy_attachment" "github_actions_ec2_full_access" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2FullAccess"
}

resource "aws_iam_role_policy_attachment" "github_actions_cloudfront_full_access" {
  role       = aws_iam_role.github_actions.name
  policy_arn = "arn:aws:iam::aws:policy/CloudFrontFullAccess"
}

resource "aws_iam_role" "ec2" {
  name = "${local.project_slug}-ec2"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })

  tags = local.base_tags
}

resource "aws_iam_role_policy_attachment" "ec2_ssm" {
  role       = aws_iam_role.ec2.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

locals {
  ec2_inline_policy = {
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowECRPull"
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken",
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = "*"
      },
      {
        Sid    = "AllowParameterRead"
        Effect = "Allow"
        Action = [
          "ssm:GetParameter",
          "ssm:GetParameters",
          "ssm:GetParametersByPath"
        ]
        Resource = local.parameter_store_arns
      }
    ]
  }
}

resource "aws_iam_role_policy" "ec2_inline" {
  name   = "${local.project_slug}-ec2"
  role   = aws_iam_role.ec2.id
  policy = jsonencode(local.ec2_inline_policy)
}

resource "aws_iam_instance_profile" "ec2" {
  name = "${local.project_slug}-instance-profile"
  role = aws_iam_role.ec2.name
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }

  filter {
    name   = "root-device-type"
    values = ["ebs"]
  }
}

locals {
  docker_compose = <<-EOT
version: "3.9"
services:
  db:
    image: $${PGVECTOR_IMAGE}
    container_name: ${local.project_slug}-pgvector
    restart: unless-stopped
    ports:
      - "5432:5432"
    environment:
      POSTGRES_DB: $${POSTGRES_DB}
      POSTGRES_USER: $${POSTGRES_USER}
      POSTGRES_PASSWORD: $${POSTGRES_PASSWORD}
    volumes:
      - pgvector_data:/var/lib/postgresql/data

  agent:
    image: $${AGENT_IMAGE}
    container_name: ${local.project_slug}-agent
    restart: unless-stopped
    depends_on:
      - db
    env_file:
      - .env
    ports:
      - "8000:${var.agent_container_port}"
    environment:
      DATABASE_URL: postgres://$${POSTGRES_USER}:$${POSTGRES_PASSWORD}@db:5432/$${POSTGRES_DB}
      PGHOST: db
      PGUSER: $${POSTGRES_USER}
      PGPASSWORD: $${POSTGRES_PASSWORD}
      PGDATABASE: $${POSTGRES_DB}
      PGPORT: "5432"
    volumes:
      - agent_data:/app/data

volumes:
  pgvector_data:
  agent_data:
EOT
}

resource "aws_instance" "agent" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.instance_type
  subnet_id                   = local.subnet_id
  vpc_security_group_ids      = [aws_security_group.agent.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2.name
  associate_public_ip_address = var.assign_public_ip
  user_data = templatefile("${path.module}/templates/user_data.sh.tpl", {
    aws_region      = var.aws_region
    project_dir     = local.project_slug
    parameter_names = join(" ", local.all_parameter_names)
    docker_compose  = local.docker_compose
  })
  user_data_replace_on_change = true

  root_block_device {
    encrypted   = true
    volume_size = var.root_block_device_size
    volume_type = "gp3"
  }

  metadata_options {
    http_tokens = "required"
  }

  monitoring = true

  tags = merge(local.base_tags, {
    Name = "crypto-sentiment-agent"
  })

  key_name = var.ssh_key_name
}

resource "aws_cloudfront_distribution" "agent" {
  enabled             = true
  is_ipv6_enabled     = true
  comment             = "CloudFront distribution for ${local.project_slug} agent"
  default_root_object = "health"

  origin {
    domain_name = aws_instance.agent.public_dns
    origin_id   = "crypto-agent-origin"

    custom_origin_config {
      http_port              = 8000
      https_port             = 443
      origin_protocol_policy = "http-only"
      origin_ssl_protocols   = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true
    default_ttl            = 3600
    max_ttl                = 86400
    min_ttl                = 0
    target_origin_id       = "crypto-agent-origin"
    viewer_protocol_policy = "redirect-to-https"

    forwarded_values {
      headers      = ["Authorization", "CloudFront-Forwarded-Proto"]
      query_string = true

      cookies {
        forward = "none"
      }
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  price_class = "PriceClass_100"
  tags        = local.base_tags
}

output "agent_instance_id" {
  description = "ID of the EC2 instance hosting the agent."
  value       = aws_instance.agent.id
}

output "agent_instance_public_ip" {
  description = "Public IP address of the agent host (if assigned)."
  value       = aws_instance.agent.public_ip
}

output "agent_repository_url" {
  description = "URI for the agent ECR repository."
  value       = aws_ecr_repository.agent.repository_url
}

output "pgvector_repository_url" {
  description = "URI for the pgvector ECR repository."
  value       = aws_ecr_repository.pgvector.repository_url
}

output "github_actions_role_arn" {
  description = "IAM role ARN GitHub Actions assumes via OIDC."
  value       = aws_iam_role.github_actions.arn
}

output "ssm_parameter_names" {
  description = "List of SSM parameters the instance expects to hydrate the runtime environment."
  value       = local.all_parameter_names
}

output "project_slug" {
  description = "Normalized project slug used for resource naming."
  value       = local.project_slug
}

output "cloudfront_distribution_domain_name" {
  description = "Domain name of the CloudFront distribution that fronts the EC2 instance."
  value       = aws_cloudfront_distribution.agent.domain_name
}

output "cloudfront_distribution_id" {
  description = "Identifier of the CloudFront distribution."
  value       = aws_cloudfront_distribution.agent.id
}
