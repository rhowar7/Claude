terraform {
  required_version = ">= 1.6"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  # Uncomment and fill in to use remote state
  # backend "s3" {
  #   bucket         = "mycompany-terraform-state-us-east-1"
  #   key            = "lab/terraform.tfstate"
  #   region         = "us-east-1"
  #   encrypt        = true
  #   dynamodb_table = "terraform-state-lock"
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Environment = var.environment
      ManagedBy   = "terraform"
      Project     = "devops-upskilling"
    }
  }
}

# ── VPC ──────────────────────────────────────────────────────────────────────

module "vpc" {
  source = "./modules/vpc"

  name        = "${var.environment}-${var.app_name}"
  vpc_cidr    = var.vpc_cidr
  azs         = var.availability_zones
  environment = var.environment
}

# ── ECR ──────────────────────────────────────────────────────────────────────

resource "aws_ecr_repository" "app" {
  name                 = "${var.environment}-${var.app_name}"
  image_tag_mutability = "MUTABLE"
  force_delete         = var.environment != "prod"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Keep last 10 tagged images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["v"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Delete untagged images older than 7 days"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 7
        }
        action = { type = "expire" }
      }
    ]
  })
}

# ── ECS Cluster ───────────────────────────────────────────────────────────────

resource "aws_ecs_cluster" "main" {
  name = "${var.environment}-${var.app_name}"

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name = aws_ecs_cluster.main.name

  capacity_providers = ["FARGATE", "FARGATE_SPOT"]

  default_capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
    base              = 1
  }
}

# ── CloudWatch Logs ───────────────────────────────────────────────────────────

resource "aws_cloudwatch_log_group" "app" {
  name              = "/ecs/${var.environment}/${var.app_name}"
  retention_in_days = var.environment == "prod" ? 90 : 14
}

# ── IAM ──────────────────────────────────────────────────────────────────────

data "aws_iam_policy_document" "ecs_task_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "task_execution" {
  name               = "${var.environment}-${var.app_name}-execution"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json
}

resource "aws_iam_role_policy_attachment" "task_execution" {
  role       = aws_iam_role.task_execution.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role" "task" {
  name               = "${var.environment}-${var.app_name}-task"
  assume_role_policy = data.aws_iam_policy_document.ecs_task_assume.json
}

# ── ALB ──────────────────────────────────────────────────────────────────────

module "alb" {
  source = "./modules/alb"

  name            = "${var.environment}-${var.app_name}"
  vpc_id          = module.vpc.vpc_id
  public_subnets  = module.vpc.public_subnet_ids
  app_port        = var.app_port
  health_check_path = "/health"
}

# ── ECS Service ───────────────────────────────────────────────────────────────

module "ecs_service" {
  source = "./modules/ecs-service"

  cluster_id         = aws_ecs_cluster.main.id
  service_name       = "${var.environment}-${var.app_name}"
  task_family        = "${var.environment}-${var.app_name}"
  container_name     = var.app_name
  container_image    = "${aws_ecr_repository.app.repository_url}:latest"
  container_port     = var.app_port
  cpu                = var.task_cpu
  memory             = var.task_memory
  desired_count      = var.desired_count
  execution_role_arn = aws_iam_role.task_execution.arn
  task_role_arn      = aws_iam_role.task.arn
  private_subnets    = module.vpc.private_subnet_ids
  alb_security_group = module.alb.security_group_id
  target_group_arn   = module.alb.target_group_arn
  log_group_name     = aws_cloudwatch_log_group.app.name
  aws_region         = var.aws_region
  environment_vars   = var.app_environment_vars
}
