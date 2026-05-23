# Module 5: Observability

**Duration:** 1 week | **Prerequisite:** Module 2 (running ECS service)

## Learning Objectives

- Enable Container Insights on ECS and EKS clusters
- Create CloudWatch dashboards covering the four golden signals
- Write CloudWatch Logs Insights queries for operational debugging
- Set up actionable alarms that page on symptom, not cause
- Instrument apps with X-Ray tracing

## The Four Golden Signals (Google SRE)

| Signal | What it Measures | CloudWatch Metric Examples |
|--------|-----------------|---------------------------|
| **Latency** | Time to serve a request | `TargetResponseTime` (ALB) |
| **Traffic** | Request rate | `RequestCount` (ALB) |
| **Errors** | Error rate | `HTTPCode_Target_5XX_Count` (ALB) |
| **Saturation** | How full the service is | `CPUUtilization`, `MemoryUtilization` |

Build dashboards and alerts around these four signals — not individual service metrics.

## Key Concepts

### Container Insights for ECS

```bash
# Enable Container Insights on an ECS cluster
aws ecs update-cluster-settings \
  --cluster devops-lab \
  --settings name=containerInsights,value=enabled
```

This adds detailed metrics to CloudWatch:
- `ECS/ContainerInsights` namespace
- Metrics: `CpuUtilized`, `MemoryUtilized`, `NetworkRxBytes`, `NetworkTxBytes`
- Dimensions: ClusterName, ServiceName, TaskDefinitionFamily

### CloudWatch Dashboard — Four Golden Signals

```python
# Create a dashboard via CLI
import json
dashboard = {
  "widgets": [
    {
      "type": "metric",
      "properties": {
        "title": "ALB Request Rate (Traffic)",
        "metrics": [["AWS/ApplicationELB", "RequestCount",
          "LoadBalancer", "YOUR_ALB_NAME", {"stat": "Sum", "period": 60}]],
        "view": "timeSeries"
      }
    },
    {
      "type": "metric",
      "properties": {
        "title": "ALB P99 Latency",
        "metrics": [["AWS/ApplicationELB", "TargetResponseTime",
          "LoadBalancer", "YOUR_ALB_NAME", {"stat": "p99", "period": 60}]],
        "view": "timeSeries"
      }
    },
    {
      "type": "metric",
      "properties": {
        "title": "5xx Error Rate",
        "metrics": [
          ["AWS/ApplicationELB", "HTTPCode_Target_5XX_Count",
            "LoadBalancer", "YOUR_ALB_NAME", {"stat": "Sum"}],
          ["AWS/ApplicationELB", "RequestCount",
            "LoadBalancer", "YOUR_ALB_NAME", {"stat": "Sum", "id": "requests", "visible": false}]
        ],
        "view": "timeSeries"
      }
    },
    {
      "type": "metric",
      "properties": {
        "title": "ECS CPU & Memory Utilization (Saturation)",
        "metrics": [
          ["ECS/ContainerInsights", "CpuUtilized",
            "ClusterName", "devops-lab", "ServiceName", "devops-lab-app",
            {"stat": "Average"}],
          ["ECS/ContainerInsights", "MemoryUtilized",
            "ClusterName", "devops-lab", "ServiceName", "devops-lab-app",
            {"stat": "Average"}]
        ],
        "view": "timeSeries"
      }
    }
  ]
}
# aws cloudwatch put-dashboard --dashboard-name devops-lab --dashboard-body $(echo $dashboard | python3 -c "import json,sys; print(json.dumps(json.load(sys.stdin)))")
```

### Alarm Design Rules

**Bad alarm (too noisy):**
```
CPU > 70% for 1 minute → alert
```
This fires constantly during normal load spikes and trains engineers to ignore it.

**Good alarm (symptom-based):**
```
5xx error rate > 1% for 5 minutes → alert
ALB P99 latency > 2s for 5 minutes → alert
Healthy host count < 2 for 1 minute → alert (this one IS cause-based, but actionable)
```

```bash
# Create an error rate alarm
aws cloudwatch put-metric-alarm \
  --alarm-name "devops-lab-5xx-errors" \
  --alarm-description "5xx errors > 1% — runbook: https://wiki/devops-lab-runbook" \
  --metric-name HTTPCode_Target_5XX_Count \
  --namespace AWS/ApplicationELB \
  --dimensions Name=LoadBalancer,Value=YOUR_ALB_NAME \
  --statistic Sum \
  --period 300 \
  --evaluation-periods 1 \
  --threshold 10 \
  --comparison-operator GreaterThanThreshold \
  --treat-missing-data notBreaching \
  --alarm-actions arn:aws:sns:us-east-1:ACCOUNT:devops-pagerduty
```

Always include a **runbook link** in the alarm description.

### Logs Insights Queries

```sql
-- Top 10 slowest requests in the last hour
fields @timestamp, @message
| filter @message like /HTTP/
| parse @message "* * * * *ms" as method, path, status, _, duration
| sort duration desc
| limit 10

-- Error rate by path
fields @timestamp, @message
| filter @logStream like /ecs/
| parse @message '"method":"*","path":"*","status":*' as method, path, status
| filter status >= 500
| stats count(*) as errors by path
| sort errors desc

-- Task restarts (container health failures)
fields @timestamp, @message
| filter @message like /HealthCheck/
| stats count(*) as restarts by bin(5m)
```

### X-Ray Tracing on ECS

```python
# Python Flask example with X-Ray
from aws_xray_sdk.core import xray_recorder
from aws_xray_sdk.ext.flask.middleware import XRayMiddleware

app = Flask(__name__)
xray_recorder.configure(service='devops-lab')
XRayMiddleware(app, xray_recorder)

@app.route('/api/users/<id>')
def get_user(id):
    with xray_recorder.in_subsegment('dynamodb'):
        # DynamoDB call automatically traced if using boto3 patch
        return db.get_user(id)
```

Enable active tracing in task definition:
```json
{
  "name": "xray-daemon",
  "image": "amazon/aws-xray-daemon",
  "portMappings": [{"containerPort": 2000, "protocol": "udp"}],
  "cpu": 32,
  "memory": 256,
  "essential": false
}
```

### Structured Logging

Always log JSON — Logs Insights can query structured fields directly:

```python
import logging, json

logger = logging.getLogger()

def log(level, message, **kwargs):
    logger.log(level, json.dumps({
        "message": message,
        "service": "devops-lab",
        **kwargs
    }))

# Usage
log(logging.INFO, "Request processed",
    method="GET", path="/api/health",
    status=200, duration_ms=12, request_id="abc-123")
```

## Assessment Checklist

- [ ] Container Insights enabled — ECS CPU and memory visible in CloudWatch
- [ ] Dashboard created covering all four golden signals
- [ ] Alarms set for 5xx rate and P99 latency — both linked to an SNS topic
- [ ] Can write a Logs Insights query to find top error-producing paths
- [ ] X-Ray traces visible for at least one endpoint
- [ ] Can explain the difference between alerting on CPU vs. alerting on error rate

## Lab

See [labs/05-dashboards-alarms.md](labs/05-dashboards-alarms.md)
