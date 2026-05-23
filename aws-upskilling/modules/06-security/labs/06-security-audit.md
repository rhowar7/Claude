# Lab 6: Security Audit & Hardening

Audit a sandbox AWS account, enable threat detection, fix IAM findings, and set up secret rotation.

**Estimated time:** 3–4 hours  
**Note:** Some services (GuardDuty, Security Hub) have a free trial period — use your sandbox account.

## Step 1: Enable GuardDuty

```bash
# Create detector
DETECTOR_ID=$(aws guardduty create-detector \
  --enable \
  --finding-publishing-frequency FIFTEEN_MINUTES \
  --features '[
    {"Name":"S3_DATA_EVENTS","Status":"ENABLED"},
    {"Name":"EKS_AUDIT_LOGS","Status":"ENABLED"},
    {"Name":"MALWARE_PROTECTION","Status":"ENABLED"}
  ]' \
  --query DetectorId --output text)

echo "GuardDuty Detector: $DETECTOR_ID"

# Create a sample finding to verify it's working
aws guardduty create-sample-findings \
  --detector-id $DETECTOR_ID \
  --finding-types "UnauthorizedAccess:EC2/SSHBruteForce"

# Check findings
aws guardduty list-findings --detector-id $DETECTOR_ID \
  --query 'FindingIds' --output table
```

## Step 2: Enable Security Hub

```bash
aws securityhub enable-security-hub \
  --enable-default-standards

# Check which standards are enabled
aws securityhub describe-standards-controls \
  --standards-subscription-arn \
  "arn:aws:securityhub:us-east-1:$(aws sts get-caller-identity --query Account --output text):subscription/cis-aws-foundations-benchmark/v/1.4.0" \
  --query 'Controls[?ControlStatus==`FAILED`].{Title:Title,Status:ControlStatus}' \
  --output table | head -30
```

Note the failing controls — these are your hardening checklist.

## Step 3: Enable CloudTrail

```bash
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
TRAIL_BUCKET="cloudtrail-logs-${ACCOUNT}-us-east-1"

# Create bucket with policy for CloudTrail
aws s3api create-bucket --bucket $TRAIL_BUCKET --region us-east-1
aws s3api put-bucket-policy --bucket $TRAIL_BUCKET --policy "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [
    {
      \"Sid\": \"AWSCloudTrailAclCheck\",
      \"Effect\": \"Allow\",
      \"Principal\": {\"Service\": \"cloudtrail.amazonaws.com\"},
      \"Action\": \"s3:GetBucketAcl\",
      \"Resource\": \"arn:aws:s3:::$TRAIL_BUCKET\"
    },
    {
      \"Sid\": \"AWSCloudTrailWrite\",
      \"Effect\": \"Allow\",
      \"Principal\": {\"Service\": \"cloudtrail.amazonaws.com\"},
      \"Action\": \"s3:PutObject\",
      \"Resource\": \"arn:aws:s3:::$TRAIL_BUCKET/AWSLogs/$ACCOUNT/*\",
      \"Condition\": {
        \"StringEquals\": {\"s3:x-amz-acl\": \"bucket-owner-full-control\"}
      }
    }
  ]
}"

# Create and start trail
aws cloudtrail create-trail \
  --name main \
  --s3-bucket-name $TRAIL_BUCKET \
  --include-global-service-events \
  --is-multi-region-trail \
  --enable-log-file-validation

aws cloudtrail start-logging --name main
echo "CloudTrail enabled"
```

## Step 4: IAM Access Analyzer

```bash
# Create an analyzer for the account
aws accessanalyzer create-analyzer \
  --analyzer-name account-analyzer \
  --type ACCOUNT

# Wait a moment for initial scan
sleep 30

# List findings — these are resources accessible outside the account
aws accessanalyzer list-findings \
  --analyzer-name account-analyzer \
  --filter '{"status":{"eq":["ACTIVE"]}}' \
  --query 'findings[*].{Type:resourceType,Resource:resource,Principal:principal}' \
  --output table
```

Review each finding:
- S3 bucket public access → Fix or archive if intentional
- IAM role accessible from another account → Verify trust relationship is intended
- KMS key accessible from outside account → Verify intended

## Step 5: Create and Rotate a Secret

```bash
# Create a secret for a "database"
SECRET_ARN=$(aws secretsmanager create-secret \
  --name "lab/myapp/db-credentials" \
  --secret-string '{"username":"myapp","password":"initial-password","host":"localhost"}' \
  --query ARN --output text)

echo "Secret ARN: $SECRET_ARN"

# Manually rotate the secret (update the value)
aws secretsmanager put-secret-value \
  --secret-id "lab/myapp/db-credentials" \
  --secret-string '{"username":"myapp","password":"rotated-password-v2","host":"localhost"}'

# Retrieve the secret to confirm rotation
aws secretsmanager get-secret-value \
  --secret-id "lab/myapp/db-credentials" \
  --query 'SecretString' --output text | python3 -m json.tool

# Check version history
aws secretsmanager list-secret-version-ids \
  --secret-id "lab/myapp/db-credentials" \
  --query 'Versions[*].{Stage:VersionStages,Date:CreatedDate}'
```

## Step 6: Find Secrets in Code (detect-secrets)

```bash
pip install detect-secrets

# Scan a directory for committed secrets
detect-secrets scan /home/user/Claude \
  --all-files \
  --exclude-files '\.git' > secrets-baseline.json

cat secrets-baseline.json | python3 -m json.tool | grep -A5 '"results"'
```

If findings exist, they represent potential secrets in the codebase — review each one.

## Step 7: Scan IAM Policies with IAM Access Analyzer Policy Validation

```bash
# Validate a policy for overly permissive statements
aws accessanalyzer validate-policy \
  --policy-type IDENTITY_POLICY \
  --policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Action": "*",
      "Resource": "*"
    }]
  }' \
  --query 'findings[*].{Type:findingType,Issue:issueCode,Details:learnMoreLink}'
```

Notice the SECURITY_WARNING findings — use these to understand what makes a policy too permissive.

## Step 8: Create a KMS Key with Rotation

```bash
KEY_ID=$(aws kms create-key \
  --description "Lab encryption key" \
  --key-usage ENCRYPT_DECRYPT \
  --query 'KeyMetadata.KeyId' --output text)

aws kms create-alias \
  --alias-name alias/devops-lab-key \
  --target-key-id $KEY_ID

# Enable automatic annual rotation
aws kms enable-key-rotation --key-id $KEY_ID

# Verify rotation is enabled
aws kms get-key-rotation-status --key-id $KEY_ID \
  --query 'KeyRotationEnabled'
```

## Review: Security Hub Findings

```bash
# Count findings by severity
aws securityhub get-findings \
  --filters '{"WorkflowStatus":[{"Value":"NEW","Comparison":"EQUALS"}]}' \
  --query 'Findings[*].Severity.Label' \
  --output text | sort | uniq -c | sort -rn
```

Pick 3 HIGH or CRITICAL findings and work through remediation for each.

## Cleanup

```bash
# GuardDuty (keep during the lab period for experience)
# aws guardduty delete-detector --detector-id $DETECTOR_ID

# Secret
aws secretsmanager delete-secret \
  --secret-id "lab/myapp/db-credentials" \
  --force-delete-without-recovery

# KMS key (must be scheduled, minimum 7 days)
aws kms schedule-key-deletion \
  --key-id $KEY_ID \
  --pending-window-in-days 7
```

## Reflection Questions

1. Access Analyzer found a public S3 bucket — how do you determine if it's intentional?
2. Why should CloudTrail be multi-region even if you only operate in one region?
3. The KMS key requires a 7-day deletion window — what problem does this prevent?
4. What's the difference between GuardDuty findings and Security Hub findings?
5. How would you enforce MFA for all human IAM users in the account?
