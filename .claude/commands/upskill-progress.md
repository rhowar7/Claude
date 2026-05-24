Check the team's progress through the AWS upskilling program. Read the module files and assessment checklists from the repository, then query AWS to verify which milestones have actually been completed in the sandbox account.

## Step 1 — Read the program structure
Read `aws-upskilling/LEARNING_PATH.md` and each `aws-upskilling/modules/*/README.md` to understand the 7 modules and their assessment checklists.

## Step 2 — Verify AWS environment evidence
Use the Bash tool to check for evidence of completed labs in the current AWS account:

```bash
# Module 1: VPC exists with correct structure?
aws ec2 describe-vpcs --query 'Vpcs[?Tags[?Key==`Name`]].{Name:Tags[?Key==`Name`]|[0].Value,CIDR:CidrBlock,ID:VpcId}' --output table

# Module 2: ECS cluster and ECR repos?
aws ecs list-clusters --output table
aws ecr describe-repositories --query 'repositories[*].{Name:repositoryName,Scanning:imageScanningConfiguration.scanOnPush}' --output table

# Module 3: OIDC provider configured?
aws iam list-open-id-connect-providers --query 'OpenIDConnectProviderList[*].Arn' --output table

# Module 4: Terraform state bucket?
aws s3api list-buckets --query 'Buckets[?contains(Name,`tfstate`) || contains(Name,`terraform`)].Name' --output table

# Module 5: CloudWatch dashboards?
aws cloudwatch list-dashboards --query 'DashboardEntries[*].DashboardName' --output table

# Module 5: Alarms configured?
aws cloudwatch describe-alarms --query 'MetricAlarms[*].{Name:AlarmName,State:StateValue}' --output table | head -20

# Module 6: GuardDuty enabled?
aws guardduty list-detectors --query 'DetectorIds' --output text | grep -q . && echo "ENABLED" || echo "NOT ENABLED"

# Module 6: Security Hub enabled?
aws securityhub describe-hub 2>/dev/null && echo "ENABLED" || echo "NOT ENABLED"

# Module 7: Budgets configured?
aws budgets describe-budgets \
  --account-id $(aws sts get-caller-identity --query Account --output text) \
  --query 'Budgets[*].{Name:BudgetName,Limit:BudgetLimit.Amount,Period:TimeUnit}' \
  --output table 2>/dev/null
```

## Step 3 — Build a progress report

Produce a progress dashboard in this format:

```
AWS UPSKILLING PROGRAM — PROGRESS REPORT
Generated: <date>
Account: <account-id> (<region>)

MODULE COMPLETION
─────────────────────────────────────────────────────────
Module 1: Foundations              [██████░░░░] 60% — VPC ✓, EC2 ✓, S3 pending
Module 2: Compute & Containers     [████░░░░░░] 40% — ECS ✓, EKS pending
...

MILESTONE VERIFICATION (from AWS account)
─────────────────────────────────────────────────────────
✓ VPC with public/private subnets found
✓ ECS cluster found with Container Insights
✗ OIDC provider not configured (Module 3 incomplete)
✓ GuardDuty enabled
✗ No CloudWatch dashboards found (Module 5 incomplete)
...

NEXT STEPS
─────────────────────────────────────────────────────────
1. Complete Module 3 lab — set up GitHub OIDC provider
2. Create CloudWatch dashboards (Module 5)
3. Configure AWS Budgets (Module 7)

CERTIFICATION READINESS
─────────────────────────────────────────────────────────
SAA-C03 recommended when: Modules 1, 2, 4, 6, 7 complete
Current readiness: ~40% — focus on IaC and Security modules first
```

If no AWS resources are found, note that the team should start with Module 1 and provide the first command to run from `aws-upskilling/modules/01-foundations/labs/01-vpc-ec2-alb.md`.
