Bootstrap a fresh AWS sandbox account for the upskilling program labs. Sets up the prerequisites so engineers can start Lab 1 immediately.

Read `aws-upskilling/README.md` and `aws-upskilling/LEARNING_PATH.md` first to understand what's being set up and why.

Then use the Bash tool to run each step:

## Step 1 — Verify AWS credentials and region
```bash
aws sts get-caller-identity
aws configure get region || echo "No default region set"
```
If no credentials are configured, stop and instruct the user to run `aws configure` or set up AWS CLI SSO.

## Step 2 — Set working variables
```bash
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
REGION=$(aws configure get region || echo "us-east-1")
echo "Account: $ACCOUNT | Region: $REGION"
```

## Step 3 — Enable IAM Access Analyzer
```bash
aws accessanalyzer create-analyzer \
  --analyzer-name sandbox-analyzer \
  --type ACCOUNT 2>/dev/null || echo "Analyzer already exists"
```

## Step 4 — Enable CloudTrail (if not already active)
```bash
TRAIL_EXISTS=$(aws cloudtrail describe-trails --query 'trailList[0].Name' --output text 2>/dev/null)
if [ -z "$TRAIL_EXISTS" ] || [ "$TRAIL_EXISTS" = "None" ]; then
  # Create a trail bucket
  TRAIL_BUCKET="cloudtrail-${ACCOUNT}-${REGION}"
  aws s3api create-bucket --bucket $TRAIL_BUCKET --region $REGION \
    $([ "$REGION" != "us-east-1" ] && echo "--create-bucket-configuration LocationConstraint=$REGION")
  
  # Apply bucket policy for CloudTrail
  aws s3api put-bucket-policy --bucket $TRAIL_BUCKET --policy "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [
      {\"Sid\":\"CloudTrailAclCheck\",\"Effect\":\"Allow\",
       \"Principal\":{\"Service\":\"cloudtrail.amazonaws.com\"},
       \"Action\":\"s3:GetBucketAcl\",\"Resource\":\"arn:aws:s3:::$TRAIL_BUCKET\"},
      {\"Sid\":\"CloudTrailWrite\",\"Effect\":\"Allow\",
       \"Principal\":{\"Service\":\"cloudtrail.amazonaws.com\"},
       \"Action\":\"s3:PutObject\",
       \"Resource\":\"arn:aws:s3:::$TRAIL_BUCKET/AWSLogs/$ACCOUNT/*\",
       \"Condition\":{\"StringEquals\":{\"s3:x-amz-acl\":\"bucket-owner-full-control\"}}}
    ]
  }"
  
  aws cloudtrail create-trail --name sandbox --s3-bucket-name $TRAIL_BUCKET \
    --include-global-service-events --is-multi-region-trail --enable-log-file-validation
  aws cloudtrail start-logging --name sandbox
  echo "CloudTrail enabled → s3://$TRAIL_BUCKET"
else
  echo "CloudTrail already configured: $TRAIL_EXISTS"
fi
```

## Step 5 — Create Terraform state backend
```bash
STATE_BUCKET="tfstate-${ACCOUNT}-${REGION}"

# Create S3 bucket for state
aws s3api create-bucket --bucket $STATE_BUCKET --region $REGION \
  $([ "$REGION" != "us-east-1" ] && echo "--create-bucket-configuration LocationConstraint=$REGION") \
  2>/dev/null || echo "State bucket already exists"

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

# DynamoDB lock table
aws dynamodb create-table \
  --table-name terraform-state-lock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region $REGION 2>/dev/null || echo "Lock table already exists"

echo "Terraform backend: s3://$STATE_BUCKET | dynamodb: terraform-state-lock"
```

## Step 6 — Activate Cost Allocation Tags
```bash
# These must be activated in the billing console — CLI cannot do this
# Remind the user
echo "MANUAL STEP REQUIRED:"
echo "Go to: AWS Console → Billing → Cost Allocation Tags"
echo "Activate these tags: environment, team, service, cost-center"
echo "Tags must exist on resources before they can be activated"
```

## Step 7 — Set a safety budget
```bash
aws budgets create-budget \
  --account-id $ACCOUNT \
  --budget "{
    \"BudgetName\": \"sandbox-monthly-limit\",
    \"BudgetLimit\": {\"Amount\": \"50\", \"Unit\": \"USD\"},
    \"TimeUnit\": \"MONTHLY\",
    \"BudgetType\": \"COST\"
  }" \
  --notifications-with-subscribers "[{
    \"Notification\": {
      \"NotificationType\": \"ACTUAL\",
      \"ComparisonOperator\": \"GREATER_THAN\",
      \"Threshold\": 80,
      \"ThresholdType\": \"PERCENTAGE\"
    },
    \"Subscribers\": [{\"SubscriptionType\": \"EMAIL\", \"Address\": \"devops-team@company.com\"}]
  }]" 2>/dev/null || echo "Budget already exists"
```

## Step 8 — Verify prerequisites installed locally
```bash
echo "=== Local Tool Check ==="
aws --version
terraform version 2>/dev/null | head -1 || echo "MISSING: terraform"
docker --version 2>/dev/null || echo "MISSING: docker"
kubectl version --client 2>/dev/null | head -1 || echo "MISSING: kubectl (needed for Module 2)"
eksctl version 2>/dev/null | head -1 || echo "MISSING: eksctl (needed for Module 2)"
```

## Summary Report

After all steps, report:
- Account ID and region confirmed
- Each setup step: ✓ completed / ✓ already existed / ✗ failed (with error)
- Terraform backend: `s3://<bucket>` — update `backend.tf` in `labs/terraform/` with this bucket name
- **First command to run**: `cd aws-upskilling/modules/01-foundations/labs && cat 01-vpc-ec2-alb.md`
- Estimated lab costs per module (remind to destroy resources after each lab)
