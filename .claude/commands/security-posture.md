Run a quick security posture check against the current AWS account. Use the Bash tool to run each check and produce a colour-coded findings report (PASS / WARN / FAIL).

Run these checks in order:

### 1. Root account MFA
```bash
aws iam get-account-summary \
  --query 'SummaryMap.AccountMFAEnabled'
```
FAIL if result is 0.

### 2. IAM users with console access but no MFA
```bash
aws iam generate-credential-report 2>/dev/null; sleep 3
aws iam get-credential-report --query 'Content' --output text | base64 -d | \
  awk -F',' 'NR>1 && $4=="true" && $8=="false" {print $1, "- no MFA"}'
```
FAIL if any users listed.

### 3. Access keys older than 90 days
```bash
aws iam generate-credential-report 2>/dev/null; sleep 2
aws iam get-credential-report --query 'Content' --output text | base64 -d | \
  awk -F',' -v cutoff="$(date -d '90 days ago' --iso-8601)" \
  'NR>1 && $10!="N/A" && $10<cutoff {print $1, "key1:", $10}
   NR>1 && $13!="N/A" && $13<cutoff {print $1, "key2:", $13}'
```
WARN if any keys listed.

### 4. S3 buckets with public access not blocked
```bash
for bucket in $(aws s3api list-buckets --query 'Buckets[*].Name' --output text); do
  result=$(aws s3api get-public-access-block --bucket $bucket 2>/dev/null | \
    python3 -c "import sys,json; d=json.load(sys.stdin)['PublicAccessBlockConfiguration']; \
    print('OK' if all(d.values()) else 'OPEN')" 2>/dev/null || echo "NO-BLOCK")
  [ "$result" != "OK" ] && echo "FAIL: $bucket ($result)"
done
```

### 5. GuardDuty enabled
```bash
aws guardduty list-detectors --query 'DetectorIds' --output text | \
  grep -q . && echo "ENABLED" || echo "NOT ENABLED"
```
FAIL if not enabled.

### 6. CloudTrail active and multi-region
```bash
aws cloudtrail describe-trails --include-shadow-trails \
  --query 'trailList[?IsMultiRegionTrail==`true` && HasCustomEventSelectors!=null].{Name:Name,Logging:LoggingEnabled}' \
  --output table
```
FAIL if no multi-region trail.

### 7. Any IAM policies with `"Action":"*"` and `"Resource":"*"`
```bash
aws iam list-policies --scope Local \
  --query 'Policies[*].{Name:PolicyName,ARN:Arn}' --output text | \
while read name arn; do
  doc=$(aws iam get-policy-version \
    --policy-arn $arn \
    --version-id $(aws iam get-policy --policy-arn $arn \
      --query 'Policy.DefaultVersionId' --output text) \
    --query 'PolicyVersion.Document' --output json 2>/dev/null)
  echo "$doc" | python3 -c "
import sys,json
doc=json.load(sys.stdin)
for s in doc.get('Statement',[]):
  a=s.get('Action',''); r=s.get('Resource','')
  if (a=='*' or a==['*']) and (r=='*' or r==['*']) and s.get('Effect')=='Allow':
    print('WARN: $name has Action:* Resource:*')
" 2>/dev/null
done
```

### 8. Secrets in SSM Parameter Store as plain String (not SecureString)
```bash
aws ssm describe-parameters \
  --parameter-filters "Key=Type,Values=String" \
  --query 'Parameters[?contains(Name, `password`) || contains(Name, `secret`) || contains(Name, `key`) || contains(Name, `token`)].{Name:Name,Type:Type}' \
  --output table
```
WARN if any plaintext sensitive-looking parameters found.

---

After all checks, produce:
- A summary table with CHECK | STATUS | DETAIL
- Count of FAIL / WARN / PASS
- Top 3 highest-priority remediation steps with the exact CLI commands to fix them
- Overall posture rating: CRITICAL (any FAIL) / AT-RISK (any WARN) / GOOD (all PASS)
