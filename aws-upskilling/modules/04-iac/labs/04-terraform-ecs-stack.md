# Lab 4: Terraform ECS Stack

Provision the entire ECS + VPC + ALB stack from Module 2 using the Terraform modules in `labs/terraform/`.

**Estimated time:** 2–3 hours  
**Prerequisite:** Terraform >= 1.6 installed

## Step 1: Bootstrap Remote State

```bash
export AWS_REGION=us-east-1
export ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
export STATE_BUCKET="devops-lab-tfstate-$ACCOUNT"

# Create state bucket
aws s3api create-bucket --bucket $STATE_BUCKET --region $AWS_REGION
aws s3api put-bucket-versioning \
  --bucket $STATE_BUCKET \
  --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption \
  --bucket $STATE_BUCKET \
  --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
aws s3api put-public-access-block \
  --bucket $STATE_BUCKET \
  --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

# Create DynamoDB lock table
aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST
```

## Step 2: Configure the Backend

Edit `labs/terraform/main.tf` and uncomment the backend block:
```hcl
backend "s3" {
  bucket         = "devops-lab-tfstate-YOUR_ACCOUNT"
  key            = "lab/terraform.tfstate"
  region         = "us-east-1"
  encrypt        = true
  dynamodb_table = "terraform-state-lock"
}
```

## Step 3: Create a tfvars file

```bash
cat > labs/terraform/dev.tfvars <<EOF
environment        = "dev"
app_name           = "devops-lab"
aws_region         = "us-east-1"
availability_zones = ["us-east-1a", "us-east-1b"]
vpc_cidr           = "10.0.0.0/16"
app_port           = 8080
desired_count      = 2
task_cpu           = 256
task_memory        = 512
app_environment_vars = {
  ENV = "dev"
}
EOF
```

## Step 4: Run Security Scan Before Apply

```bash
cd labs/terraform

# Install checkov
pip install checkov

# Scan the Terraform code
checkov -d . --compact --quiet \
  --skip-check CKV_AWS_91  # Skip ALB access log check if no log bucket yet

# Install tfsec (optional, additional checks)
brew install tfsec  # or snap install tfsec
tfsec . --minimum-severity HIGH
```

Review findings. Fix CRITICAL and HIGH issues before applying.

## Step 5: Plan and Apply

```bash
terraform init
terraform validate
terraform plan -var-file=dev.tfvars -out=tfplan

# Review the plan output carefully:
# - Check resource counts (should see ~20-30 resources)
# - Verify no unexpected destroys
# - Confirm tags are correct

terraform apply tfplan
```

## Step 6: Push an Image

```bash
# Get the ECR URL from Terraform output
ECR_URL=$(terraform output -raw ecr_repository_url)
echo "ECR: $ECR_URL"

# Build and push the image from Lab 2
cd /tmp/myapp
aws ecr get-login-password | docker login \
  --username AWS --password-stdin $ECR_URL
docker build -t $ECR_URL:latest .
docker push $ECR_URL:latest
```

## Step 7: Force ECS Redeployment

After pushing the image, force ECS to pull it:
```bash
CLUSTER=$(terraform -chdir=/path/to/labs/terraform output -raw ecs_cluster_name)
SERVICE=$(terraform -chdir=/path/to/labs/terraform output -raw ecs_service_name)

aws ecs update-service \
  --cluster $CLUSTER \
  --service $SERVICE \
  --force-new-deployment
```

## Step 8: Verify

```bash
ALB_DNS=$(terraform output -raw alb_dns_name)
curl http://$ALB_DNS
# Should return JSON from the app
```

## Step 9: Test Drift Detection

1. Manually change something in the AWS console (e.g., change ECS desired count to 3)
2. Run `terraform plan -var-file=dev.tfvars`
3. Observe Terraform detecting the drift and proposing to revert it
4. Run `terraform apply` to restore state

This demonstrates why "no manual changes in production" is a rule, not a preference.

## Step 10: Destroy

```bash
terraform destroy -var-file=dev.tfvars
# Type 'yes' to confirm
```

Verify all resources are cleaned up in the console.

## Reflection Questions

1. The ECS service has `ignore_changes = [task_definition]` — why? What happens without it?
2. Why is there a separate NAT Gateway per AZ instead of one shared NAT?
3. The VPC module creates flow logs — what would Checkov say without them?
4. How would you promote this configuration from dev to prod? What changes?
5. Why should Terraform state never be stored in Git?
