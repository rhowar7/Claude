Run a full Terraform quality check on the infrastructure code in this repository. Use the Bash tool for all steps.

## Step 1 — Find Terraform directories
```bash
find . -name "*.tf" -not -path "*/.terraform/*" | xargs -I{} dirname {} | sort -u
```
List the directories found and identify the root modules vs. child modules.

## Step 2 — Validate each root module
For each root module directory (those containing a `terraform {}` block or `provider` block):
```bash
cd <dir> && terraform init -backend=false -input=false 2>&1 | tail -5
terraform validate 2>&1
```
Report any validation errors.

## Step 3 — Run tflint (if installed)
```bash
which tflint && tflint --version || echo "tflint not installed — skipping"
tflint --recursive 2>&1 | grep -v "^$"
```

## Step 4 — Run checkov security scan
```bash
which checkov && checkov --version || pip install checkov -q
checkov -d . \
  --framework terraform \
  --compact \
  --quiet \
  --output cli \
  --skip-path .terraform \
  2>&1 | grep -E "(FAILED|PASSED|ERROR|Check:|File:)" | head -60
```

## Step 5 — Check for common bad patterns
Search for these anti-patterns and flag each one found:

```bash
# Hardcoded account IDs (should use data.aws_caller_identity)
grep -rn "[0-9]\{12\}" --include="*.tf" | grep -v "# " | grep -v ".terraform"

# Hardcoded regions (should use var.region or data.aws_region)
grep -rn '"us-east-1"\|"eu-west-1"\|"ap-southeast' --include="*.tf" | grep -v ".terraform" | grep -v "variables.tf"

# Resources without tags block
grep -rn "^resource " --include="*.tf" | grep -v ".terraform" | while read line; do
  file=$(echo $line | cut -d: -f1)
  grep -A20 "^resource" $file | grep -q "tags" || echo "WARN: possibly untagged resource in $file"
done 2>/dev/null | head -20

# terraform.tfvars or *.tfvars committed with sensitive values
grep -rn "password\|secret\|private_key" --include="*.tfvars" 2>/dev/null | grep -v ".terraform"
```

## Step 6 — Check state configuration
```bash
# Is remote state configured?
grep -rn "backend" --include="*.tf" | grep -v ".terraform" | grep -v "#"

# Is DynamoDB locking configured?
grep -rn "dynamodb_table" --include="*.tf" | grep -v ".terraform"
```

## Report
Produce a structured report:
- **Validation**: PASS/FAIL per module
- **Security findings**: CRITICAL / HIGH / MEDIUM counts from checkov, with top 5 listed
- **Anti-patterns**: list each occurrence with file:line
- **State config**: remote state + locking configured? YES/NO
- **Recommended next steps**: ordered list of what to fix first
