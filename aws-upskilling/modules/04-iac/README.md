# Module 4: Infrastructure as Code

**Duration:** 2 weeks | **Prerequisite:** Module 1

## Learning Objectives

- Provision complete AWS environments using Terraform with remote state and locking
- Write modular, reusable Terraform with proper variable and output patterns
- Use CloudFormation for AWS-native resources and StackSets
- Run `checkov` and `tfsec` as pipeline gates for IaC security
- Detect and handle infrastructure drift

## Study Resources

| Topic | Resource | Time |
|-------|----------|------|
| Terraform | [Terraform AWS Provider Docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs) | 3h |
| Terraform Best Practices | [gruntwork.io blog](https://www.gruntwork.io/guides/) | 2h |
| CloudFormation | [CFN User Guide](https://docs.aws.amazon.com/AWSCloudFormation/latest/UserGuide/Welcome.html) | 2h |
| Checkov | [Checkov Docs](https://www.checkov.io/1.Welcome/Quick%20Start.html) | 1h |

## Key Concepts

### Terraform Project Structure

```
infrastructure/
├── environments/
│   ├── dev/
│   │   ├── main.tf        # Calls modules, sets env-specific vars
│   │   ├── variables.tf
│   │   ├── outputs.tf
│   │   └── backend.tf     # S3 backend + DynamoDB lock
│   └── prod/
│       ├── main.tf
│       └── backend.tf
└── modules/
    ├── vpc/
    │   ├── main.tf
    │   ├── variables.tf
    │   └── outputs.tf
    ├── ecs-service/
    └── alb/
```

Never use `terraform workspace` for prod/dev separation — use separate directories with separate state files.

### S3 Backend with DynamoDB Locking

```hcl
# backend.tf
terraform {
  backend "s3" {
    bucket         = "mycompany-terraform-state-us-east-1"
    key            = "dev/vpc/terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    kms_key_id     = "arn:aws:kms:us-east-1:ACCOUNT:key/KEY_ID"
    dynamodb_table = "terraform-state-lock"
  }
}
```

Create the backend resources before using them:
```bash
# Create S3 bucket with versioning and encryption
aws s3api create-bucket \
  --bucket mycompany-terraform-state-us-east-1 \
  --region us-east-1

aws s3api put-bucket-versioning \
  --bucket mycompany-terraform-state-us-east-1 \
  --versioning-configuration Status=Enabled

aws s3api put-bucket-encryption \
  --bucket mycompany-terraform-state-us-east-1 \
  --server-side-encryption-configuration '{
    "Rules": [{
      "ApplyServerSideEncryptionByDefault": {"SSEAlgorithm": "aws:kms"}
    }]
  }'

# DynamoDB table for state locking
aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST
```

### Module Pattern

```hcl
# modules/vpc/variables.tf
variable "vpc_cidr" {
  type        = string
  description = "CIDR block for the VPC"
  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "Must be a valid CIDR block."
  }
}

variable "environment" {
  type    = string
  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "Must be dev, staging, or prod."
  }
}

# modules/vpc/outputs.tf
output "vpc_id"          { value = aws_vpc.main.id }
output "public_subnets"  { value = aws_subnet.public[*].id }
output "private_subnets" { value = aws_subnet.private[*].id }

# environments/dev/main.tf
module "vpc" {
  source      = "../../modules/vpc"
  vpc_cidr    = "10.0.0.0/16"
  environment = "dev"
}

module "ecs" {
  source          = "../../modules/ecs-service"
  vpc_id          = module.vpc.vpc_id
  private_subnets = module.vpc.private_subnets
  environment     = "dev"
}
```

### Terraform CI/CD Pattern

```yaml
# .github/workflows/terraform.yml
on:
  pull_request:
    paths: ['infrastructure/**']
  push:
    branches: [main]
    paths: ['infrastructure/**']

jobs:
  terraform:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: 1.7.0

      - name: Checkov IaC scan
        uses: bridgecrewio/checkov-action@master
        with:
          directory: infrastructure/
          soft_fail: false     # Hard fail on policy violations
          output_format: github_failed_only

      - name: Terraform Init
        run: terraform -chdir=infrastructure/environments/dev init

      - name: Terraform Validate
        run: terraform -chdir=infrastructure/environments/dev validate

      - name: Terraform Plan
        run: terraform -chdir=infrastructure/environments/dev plan -out=tfplan

      - name: Terraform Apply (main branch only)
        if: github.ref == 'refs/heads/main'
        run: terraform -chdir=infrastructure/environments/dev apply tfplan
```

### CloudFormation — When to Use

Prefer CloudFormation when:
- Deploying across many accounts/regions with **StackSets**
- Managing AWS-native resources that have poor Terraform provider support
- The team already has significant CFN investment

```yaml
# cloudformation/vpc.yml — key patterns
Parameters:
  Environment:
    Type: String
    AllowedValues: [dev, staging, prod]
  VpcCidr:
    Type: String
    Default: 10.0.0.0/16

Conditions:
  IsProduction: !Equals [!Ref Environment, prod]

Resources:
  VPC:
    Type: AWS::EC2::VPC
    Properties:
      CidrBlock: !Ref VpcCidr
      EnableDnsHostnames: true
      Tags:
        - Key: Environment
          Value: !Ref Environment

  # Use !If for conditional resources
  FlowLog:
    Type: AWS::EC2::FlowLog
    Condition: IsProduction
    Properties:
      ResourceId: !Ref VPC
      ResourceType: VPC
      TrafficType: REJECT
      LogDestinationType: s3
      LogDestination: !Sub arn:aws:s3:::${FlowLogBucket}

Outputs:
  VpcId:
    Value: !Ref VPC
    Export:
      Name: !Sub ${AWS::StackName}-VpcId   # Cross-stack reference
```

### Drift Detection

```bash
# CloudFormation — detect drift
aws cloudformation detect-stack-drift --stack-name my-stack
aws cloudformation describe-stack-resource-drifts \
  --stack-name my-stack \
  --stack-resource-drift-status-filters MODIFIED DELETED

# Terraform — run plan in CI to catch drift
# Any non-empty plan on a supposedly stable environment = drift alert
```

## Assessment Checklist

- [ ] S3 backend + DynamoDB lock table created and configured
- [ ] VPC provisioned via Terraform module — `terraform plan` shows no changes
- [ ] `checkov` integrated in CI — pipeline fails on HIGH/CRITICAL findings
- [ ] CloudFormation stack deployed with change set (never applied without change set review)
- [ ] Can explain the difference between Terraform workspaces and directory-per-env
- [ ] `terraform import` used to bring an existing resource under Terraform management

## Lab

See [labs/04-terraform-ecs-stack.md](labs/04-terraform-ecs-stack.md)
