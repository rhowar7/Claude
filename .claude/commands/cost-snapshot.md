Generate a cost snapshot for the current AWS account covering the last 30 days and current month forecast. Use the Bash tool for all AWS CLI calls.

## Data Collection

```bash
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
TODAY=$(date --iso-8601)
FIRST_OF_MONTH=$(date --iso-8601 -d "$(date +%Y-%m-01)")
THIRTY_DAYS_AGO=$(date --iso-8601 -d "30 days ago")
LAST_MONTH_START=$(date --iso-8601 -d "$(date +%Y-%m-01) -1 month")
LAST_MONTH_END=$(date --iso-8601 -d "$(date +%Y-%m-01) -1 day")
```

### 1. Total spend — last 30 days vs. prior 30 days
```bash
aws ce get-cost-and-usage \
  --time-period Start=$THIRTY_DAYS_AGO,End=$TODAY \
  --granularity MONTHLY \
  --metrics "UnblendedCost" \
  --query 'ResultsByTime[*].{Period:TimePeriod.Start,Cost:Total.UnblendedCost.Amount}' \
  --output table
```

### 2. Current month forecast
```bash
aws ce get-cost-forecast \
  --time-period Start=$TODAY,End=$(date --iso-8601 -d "$(date +%Y-%m-01) +1 month -1 day") \
  --metric UNBLENDED_COST \
  --granularity MONTHLY \
  --query '{Forecast:Total.Amount,Unit:Total.Unit}' \
  --output table 2>/dev/null || echo "Forecast not available (need 3+ days of data)"
```

### 3. Top 10 services by spend this month
```bash
aws ce get-cost-and-usage \
  --time-period Start=$FIRST_OF_MONTH,End=$TODAY \
  --granularity MONTHLY \
  --metrics "UnblendedCost" \
  --group-by Type=DIMENSION,Key=SERVICE \
  --query 'ResultsByTime[0].Groups[*].{Service:Keys[0],Cost:Metrics.UnblendedCost.Amount}' \
  --output json | python3 -c "
import sys, json
data = json.load(sys.stdin)
data.sort(key=lambda x: float(x['Cost']), reverse=True)
print(f'{'Service':<45} {'Cost (USD)':>12}')
print('-' * 59)
for item in data[:10]:
    print(f'{item[\"Service\"]:<45} \${float(item[\"Cost\"]):>11.2f}')
"
```

### 4. Spend by environment tag (if tagging is set up)
```bash
aws ce get-cost-and-usage \
  --time-period Start=$FIRST_OF_MONTH,End=$TODAY \
  --granularity MONTHLY \
  --metrics "UnblendedCost" \
  --group-by Type=TAG,Key=environment \
  --query 'ResultsByTime[0].Groups[*].{Tag:Keys[0],Cost:Metrics.UnblendedCost.Amount}' \
  --output table 2>/dev/null || echo "environment tag not activated as Cost Allocation Tag"
```

### 5. Untagged resource spend
```bash
aws ce get-cost-and-usage \
  --time-period Start=$FIRST_OF_MONTH,End=$TODAY \
  --granularity MONTHLY \
  --metrics "UnblendedCost" \
  --filter '{"Tags":{"Key":"environment","MatchOptions":["ABSENT"]}}' \
  --query 'ResultsByTime[0].Total.UnblendedCost.Amount' \
  --output text 2>/dev/null
```

### 6. Any active Budget alerts
```bash
aws budgets describe-budgets --account-id $ACCOUNT \
  --query 'Budgets[*].{Name:BudgetName,Limit:BudgetLimit.Amount,Actual:CalculatedSpend.ActualSpend.Amount,Forecast:CalculatedSpend.ForecastedSpend.Amount}' \
  --output table 2>/dev/null
```

## Report Format

Produce a clean cost snapshot report:

```
╔══════════════════════════════════════════════════════════╗
║          AWS COST SNAPSHOT — Account: <id>               ║
║          Generated: <date> | Region: <region>            ║
╚══════════════════════════════════════════════════════════╝

MONTHLY SPEND SUMMARY
  Last 30 days:        $XXX.XX
  Current month:       $XXX.XX (forecast: $XXX.XX)
  Month-over-month:    +X.X% ↑ / -X.X% ↓

TOP COST DRIVERS (this month)
  1. Amazon EC2          $XX.XX  (XX%)
  2. Amazon RDS          $XX.XX  (XX%)
  ...

TAGGING COVERAGE
  Tagged spend:    $XX.XX (XX% of total)
  Untagged spend:  $XX.XX — resources not attributed to any team/service

BUDGET STATUS
  [Budget name]: $XX / $XX limit — XX% used  ✓/⚠/✗

RECOMMENDATIONS
  • [Specific actionable cost reduction based on findings]
  • [e.g. "EC2 accounts for 45% — run Compute Optimizer to find right-sizing opportunities"]
  • [e.g. "40% of spend is untagged — activate Cost Allocation Tags and enforce tagging"]
```

End with the single highest-impact action the team should take this week to reduce costs.
