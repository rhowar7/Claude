# Lab 5: CloudWatch Dashboards & Alarms

Wire up observability for the ECS service from Lab 2: dashboards, alarms, log queries.

**Estimated time:** 2–3 hours

## Setup

```bash
export AWS_REGION=us-east-1
export APP_NAME=devops-lab-app
export CLUSTER=devops-lab

# Get ALB name (used as CloudWatch dimension)
ALB_ARN=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[?contains(LoadBalancerName,`ecs-lab`)].LoadBalancerArn' \
  --output text)
# CloudWatch uses the short form: app/name/id
ALB_DIM=$(echo $ALB_ARN | sed 's|.*loadbalancer/||')
echo "ALB dimension: $ALB_DIM"
```

## Step 1: Create SNS Topic for Alerts

```bash
SNS_ARN=$(aws sns create-topic --name devops-lab-alerts \
  --query TopicArn --output text)

# Subscribe your email (replace with real address)
aws sns subscribe \
  --topic-arn $SNS_ARN \
  --protocol email \
  --notification-endpoint your-team@company.com

echo "Check your email and confirm the subscription"
```

## Step 2: Create the Four Golden Signal Alarms

```bash
# 1. Traffic — no threshold, informational metric filter
# (track RequestCount in dashboard)

# 2. Latency — P99 > 2 seconds for 5 minutes
aws cloudwatch put-metric-alarm \
  --alarm-name "${APP_NAME}-high-latency" \
  --alarm-description "P99 latency > 2s | Runbook: https://wiki.internal/devops-lab-runbook" \
  --namespace AWS/ApplicationELB \
  --metric-name TargetResponseTime \
  --dimensions Name=LoadBalancer,Value=$ALB_DIM \
  --statistic p99 \
  --extended-statistic p99 \
  --period 300 \
  --evaluation-periods 1 \
  --threshold 2.0 \
  --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions $SNS_ARN \
  --ok-actions $SNS_ARN

# 3. Errors — 5xx count > 10 in 5 minutes
aws cloudwatch put-metric-alarm \
  --alarm-name "${APP_NAME}-5xx-errors" \
  --alarm-description "5xx errors > 10 in 5min | Runbook: https://wiki.internal/devops-lab-runbook" \
  --namespace AWS/ApplicationELB \
  --metric-name HTTPCode_Target_5XX_Count \
  --dimensions Name=LoadBalancer,Value=$ALB_DIM \
  --statistic Sum \
  --period 300 \
  --evaluation-periods 1 \
  --threshold 10 \
  --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions $SNS_ARN

# 4. Saturation — ECS CPU > 80% for 10 minutes
aws cloudwatch put-metric-alarm \
  --alarm-name "${APP_NAME}-high-cpu" \
  --alarm-description "ECS CPU > 80% — consider scaling | Runbook: https://wiki.internal/devops-lab-runbook" \
  --namespace ECS/ContainerInsights \
  --metric-name CpuUtilized \
  --dimensions Name=ClusterName,Value=$CLUSTER Name=ServiceName,Value=$APP_NAME \
  --statistic Average \
  --period 300 \
  --evaluation-periods 2 \
  --threshold 80 \
  --comparison-operator GreaterThanThreshold \
  --treat-missing-data missing \
  --alarm-actions $SNS_ARN

# Bonus: unhealthy host count
aws cloudwatch put-metric-alarm \
  --alarm-name "${APP_NAME}-unhealthy-hosts" \
  --alarm-description "ALB reports unhealthy targets > 0 | Runbook: https://wiki.internal/devops-lab-runbook" \
  --namespace AWS/ApplicationELB \
  --metric-name UnHealthyHostCount \
  --dimensions Name=LoadBalancer,Value=$ALB_DIM \
  --statistic Maximum \
  --period 60 \
  --evaluation-periods 2 \
  --threshold 0 \
  --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions $SNS_ARN
```

## Step 3: Create the CloudWatch Dashboard

```bash
DASHBOARD_BODY=$(cat <<EOF
{
  "widgets": [
    {
      "type": "metric",
      "x": 0, "y": 0, "width": 12, "height": 6,
      "properties": {
        "title": "Traffic (Request Rate)",
        "metrics": [["AWS/ApplicationELB", "RequestCount", "LoadBalancer", "$ALB_DIM", {"stat": "Sum", "period": 60}]],
        "view": "timeSeries",
        "period": 60
      }
    },
    {
      "type": "metric",
      "x": 12, "y": 0, "width": 12, "height": 6,
      "properties": {
        "title": "Latency — P50 / P95 / P99",
        "metrics": [
          ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", "$ALB_DIM", {"stat": "p50", "label": "P50", "period": 60}],
          ["...", {"stat": "p95", "label": "P95", "period": 60}],
          ["...", {"stat": "p99", "label": "P99", "period": 60}]
        ],
        "view": "timeSeries"
      }
    },
    {
      "type": "metric",
      "x": 0, "y": 6, "width": 12, "height": 6,
      "properties": {
        "title": "Errors (2xx / 4xx / 5xx)",
        "metrics": [
          ["AWS/ApplicationELB", "HTTPCode_Target_2XX_Count", "LoadBalancer", "$ALB_DIM", {"stat": "Sum", "label": "2xx", "period": 60}],
          ["AWS/ApplicationELB", "HTTPCode_Target_4XX_Count", "LoadBalancer", "$ALB_DIM", {"stat": "Sum", "label": "4xx", "period": 60}],
          ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count", "LoadBalancer", "$ALB_DIM", {"stat": "Sum", "label": "5xx", "color": "#d62728", "period": 60}]
        ],
        "view": "timeSeries"
      }
    },
    {
      "type": "metric",
      "x": 12, "y": 6, "width": 12, "height": 6,
      "properties": {
        "title": "ECS CPU & Memory Utilization",
        "metrics": [
          ["ECS/ContainerInsights", "CpuUtilized", "ClusterName", "$CLUSTER", "ServiceName", "$APP_NAME", {"stat": "Average", "label": "CPU %", "period": 60}],
          ["ECS/ContainerInsights", "MemoryUtilized", "ClusterName", "$CLUSTER", "ServiceName", "$APP_NAME", {"stat": "Average", "label": "Memory %", "period": 60}]
        ],
        "view": "timeSeries"
      }
    },
    {
      "type": "metric",
      "x": 0, "y": 12, "width": 12, "height": 6,
      "properties": {
        "title": "ECS Running Task Count",
        "metrics": [["ECS/ContainerInsights", "RunningTaskCount", "ClusterName", "$CLUSTER", "ServiceName", "$APP_NAME", {"stat": "Average", "period": 60}]],
        "view": "timeSeries"
      }
    },
    {
      "type": "alarm",
      "x": 12, "y": 12, "width": 12, "height": 6,
      "properties": {
        "title": "Alarm Status",
        "alarms": [
          "arn:aws:cloudwatch:$AWS_REGION:$(aws sts get-caller-identity --query Account --output text):alarm:${APP_NAME}-high-latency",
          "arn:aws:cloudwatch:$AWS_REGION:$(aws sts get-caller-identity --query Account --output text):alarm:${APP_NAME}-5xx-errors",
          "arn:aws:cloudwatch:$AWS_REGION:$(aws sts get-caller-identity --query Account --output text):alarm:${APP_NAME}-high-cpu",
          "arn:aws:cloudwatch:$AWS_REGION:$(aws sts get-caller-identity --query Account --output text):alarm:${APP_NAME}-unhealthy-hosts"
        ]
      }
    }
  ]
}
EOF
)

aws cloudwatch put-dashboard \
  --dashboard-name "${APP_NAME}-operations" \
  --dashboard-body "$DASHBOARD_BODY"

echo "Dashboard created"
```

## Step 4: Logs Insights Queries

```bash
# Query 1: Error summary — top error messages
aws logs start-query \
  --log-group-name /ecs/$APP_NAME \
  --start-time $(date -d '1 hour ago' +%s) \
  --end-time $(date +%s) \
  --query-string '
    fields @timestamp, @message
    | filter @message like /[Ee]rror/
    | stats count(*) as count by @message
    | sort count desc
    | limit 20
  '

# Wait a few seconds, then get results
QUERY_ID=$(aws logs start-query ... --query queryId --output text)
sleep 3
aws logs get-query-results --query-id $QUERY_ID

# Query 2: Request volume by minute
aws logs start-query \
  --log-group-name /ecs/$APP_NAME \
  --start-time $(date -d '1 hour ago' +%s) \
  --end-time $(date +%s) \
  --query-string '
    fields @timestamp
    | stats count(*) as requests by bin(1m)
    | sort @timestamp asc
  '

# Query 3: Container restarts
aws logs start-query \
  --log-group-name /ecs/$APP_NAME \
  --start-time $(date -d '24 hours ago' +%s) \
  --end-time $(date +%s) \
  --query-string '
    fields @timestamp, @message
    | filter @message like /HealthCheck/
    | stats count(*) as restarts by bin(1h)
  '
```

## Step 5: Trigger an Alarm (Chaos Test)

Generate enough 5xx errors to fire the alarm:
```bash
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --query 'LoadBalancers[0].DNSName' --output text)

# Hit a non-existent path to generate 404s (ALB returns these as 4xx)
for i in $(seq 1 100); do
  curl -s http://$ALB_DNS/error-trigger > /dev/null
done

# Check alarm state
aws cloudwatch describe-alarms \
  --alarm-names "${APP_NAME}-5xx-errors" \
  --query 'MetricAlarms[0].StateValue'
```

## Reflection Questions

1. Why are the alarms set to fire after 5 minutes rather than 1 minute?
2. What's the difference between `treat-missing-data notBreaching` vs. `breaching`?
3. How would you set a rate-based alarm (% of requests that are errors) rather than absolute count?
4. The alarm description includes a runbook link — why is this important at 3am?
5. Container Insights costs extra — how would you estimate the cost vs. benefit?
