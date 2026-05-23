# Module 6: Security

**Duration:** 1 week | **Prerequisite:** Module 1

## Learning Objectives

- Apply least-privilege IAM using permission boundaries and Access Analyzer
- Manage secrets rotation with Secrets Manager — zero plaintext secrets anywhere
- Encrypt data at rest with KMS customer-managed keys
- Enable GuardDuty, Security Hub, and CloudTrail in a sandbox account
- Integrate security scanning (SAST, IaC scanning, container scanning) into CI/CD

## Shift-Left Security Principle

Security checks should fail fast in the pipeline, not in production:

```
Code commit
  → Pre-commit hooks (secret scanning: truffleHog, detect-secrets)
  → PR checks (SAST: Semgrep, CodeQL)
  → Build stage (SCA: Trivy, Grype — check container CVEs)
  → IaC stage (Checkov, tfsec — check Terraform/CFN)
  → Deploy stage (least-privilege role, no admin)
  → Runtime (GuardDuty, Inspector — continuous)
```

## Key Concepts

### IAM Least Privilege — The Right Way

**Step 1: Start with nothing, add what's needed**
```bash
# Use IAM Access Analyzer to generate a least-privilege policy
# from CloudTrail events after a period of normal operation
aws accessanalyzer start-policy-generation \
  --policy-generation-details '{"principalArn":"arn:aws:iam::ACCOUNT:role/my-app-role"}' \
  --cloud-trail-details '{"trailArn":"arn:aws:cloudtrail:us-east-1:ACCOUNT:trail/main","startTime":"2024-01-01T00:00:00Z","endTime":"2024-01-31T00:00:00Z"}'
```

**Step 2: Permission Boundaries (limit max permissions for human IAM roles)**
```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["s3:*", "ec2:Describe*", "ecs:*"],
      "Resource": "*",
      "Condition": {
        "StringEquals": {"aws:RequestedRegion": "us-east-1"}
      }
    },
    {
      "Effect": "Deny",
      "Action": ["iam:CreateUser", "iam:DeleteUser", "organizations:*"],
      "Resource": "*"
    }
  ]
}
```

**Step 3: Run Access Analyzer to find over-permissive policies**
```bash
aws accessanalyzer list-findings \
  --analyzer-name my-analyzer \
  --query 'findings[?status==`ACTIVE`]' \
  --output table
```

### Secrets Manager — No Plaintext Secrets

**Creating and rotating a secret:**
```bash
# Create a secret
aws secretsmanager create-secret \
  --name "prod/myapp/db-credentials" \
  --description "RDS credentials for myapp" \
  --secret-string '{
    "username": "myapp_user",
    "password": "ROTATE_ME",
    "host": "mydb.cluster.us-east-1.rds.amazonaws.com",
    "port": 5432,
    "dbname": "myapp"
  }'

# Enable automatic rotation (requires a rotation Lambda)
aws secretsmanager rotate-secret \
  --secret-id "prod/myapp/db-credentials" \
  --rotation-lambda-arn arn:aws:lambda:us-east-1:ACCOUNT:function:SecretsManagerRDSRotation \
  --rotation-rules AutomaticallyAfterDays=30
```

**Reading a secret in application code (never store locally):**
```python
import boto3, json
from functools import lru_cache

@lru_cache(maxsize=1)
def get_db_credentials():
    client = boto3.client('secretsmanager')
    response = client.get_secret_value(SecretId='prod/myapp/db-credentials')
    return json.loads(response['SecretString'])
```

**Never do this:**
```bash
# BAD — secret in environment variable visible in ECS console, logs, etc.
environment:
  - DB_PASSWORD=mypassword

# BAD — secret in code
DB_PASSWORD = "mypassword"

# BAD — secret in parameter without SecureString
aws ssm put-parameter --name /myapp/db-password --value "mypassword" --type String
```

**Always do this:**
```json
"secrets": [{
  "name": "DB_PASSWORD",
  "valueFrom": "arn:aws:secretsmanager:us-east-1:ACCOUNT:secret:prod/myapp/db-credentials:password::"
}]
```

### KMS Encryption Pattern

```bash
# Create a customer-managed key
KEY_ID=$(aws kms create-key \
  --description "myapp production data encryption key" \
  --key-usage ENCRYPT_DECRYPT \
  --query 'KeyMetadata.KeyId' --output text)

# Create an alias
aws kms create-alias \
  --alias-name alias/myapp-prod \
  --target-key-id $KEY_ID

# Enable key rotation (annually)
aws kms enable-key-rotation --key-id $KEY_ID

# Key policy — restrict to specific principals
aws kms put-key-policy \
  --key-id $KEY_ID \
  --policy-name default \
  --policy '{
    "Version": "2012-10-17",
    "Statement": [
      {
        "Sid": "Enable IAM User Permissions",
        "Effect": "Allow",
        "Principal": {"AWS": "arn:aws:iam::ACCOUNT:root"},
        "Action": "kms:*",
        "Resource": "*"
      },
      {
        "Sid": "Allow myapp task role to use the key",
        "Effect": "Allow",
        "Principal": {"AWS": "arn:aws:iam::ACCOUNT:role/myapp-task-role"},
        "Action": ["kms:Decrypt", "kms:GenerateDataKey"],
        "Resource": "*"
      }
    ]
  }'
```

### Enabling Security Services

```bash
# GuardDuty — threat detection
aws guardduty create-detector --enable --finding-publishing-frequency FIFTEEN_MINUTES
DETECTOR_ID=$(aws guardduty list-detectors --query 'DetectorIds[0]' --output text)
# Enable S3 protection, EKS audit log monitoring
aws guardduty update-detector --detector-id $DETECTOR_ID \
  --data-sources '{
    "S3Logs": {"Enable": true},
    "Kubernetes": {"AuditLogs": {"Enable": true}},
    "MalwareProtection": {"ScanEc2InstanceWithFindings": {"EbsVolumes": true}}
  }'

# Security Hub — aggregated findings
aws securityhub enable-security-hub \
  --enable-default-standards   # Enables CIS AWS Foundations Benchmark

# CloudTrail — API audit log (should already be on)
aws cloudtrail create-trail \
  --name main \
  --s3-bucket-name mycompany-cloudtrail-logs \
  --include-global-service-events \
  --is-multi-region-trail \
  --enable-log-file-validation
aws cloudtrail start-logging --name main

# Config — resource compliance tracking
aws configservice put-configuration-recorder \
  --configuration-recorder name=default,roleARN=arn:aws:iam::ACCOUNT:role/AWSConfigRole
aws configservice put-delivery-channel \
  --delivery-channel name=default,s3BucketName=mycompany-config-logs
aws configservice start-configuration-recorder --configuration-recorder-name default
```

### Pre-commit Secret Scanning

```bash
# Install detect-secrets
pip install detect-secrets

# Initialize baseline
detect-secrets scan > .secrets.baseline

# Add pre-commit hook
cat > .pre-commit-config.yaml <<'EOF'
repos:
  - repo: https://github.com/Yelp/detect-secrets
    rev: v1.4.0
    hooks:
      - id: detect-secrets
        args: ['--baseline', '.secrets.baseline']
  - repo: https://github.com/trufflesecurity/trufflehog
    rev: v3.63.7
    hooks:
      - id: trufflehog
        entry: trufflehog git file://. --since-commit HEAD --only-verified --fail
EOF

pre-commit install
```

## Assessment Checklist

- [ ] IAM Access Analyzer enabled — reviewed and resolved all active findings
- [ ] GuardDuty enabled — S3 and Kubernetes protection on
- [ ] Security Hub enabled — CIS benchmark score visible
- [ ] CloudTrail active in all regions — logs sent to S3
- [ ] No plaintext secrets in any codebase, env vars, or parameter store (String type)
- [ ] At least one KMS CMK created with rotation enabled and a scoped key policy
- [ ] detect-secrets pre-commit hook installed in at least one repo
- [ ] Can explain the difference between a resource policy and an identity policy

## Lab

See [labs/06-security-audit.md](labs/06-security-audit.md)
