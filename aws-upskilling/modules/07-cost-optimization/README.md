# Module 7: Cost Optimization

**Duration:** 1 week | **Prerequisite:** Module 1

## Learning Objectives

- Use Cost Explorer to identify spend trends and top cost drivers
- Set Budget alerts before overspending
- Right-size resources using Compute Optimizer recommendations
- Design architectures that minimize data transfer and idle resource costs
- Build a tagging strategy that enables cost attribution by team/service

## The FinOps Cycle

```
Inform → Optimize → Operate → Inform → ...

Inform:   Cost Explorer, Budgets, Cost & Usage Report
Optimize: Right-size, Savings Plans, Spot, architecture changes
Operate:  Tagging enforcement, waste cleanup, show-back to teams
```

## Tagging Strategy

A consistent tag set is prerequisite to all cost attribution:

| Tag Key | Example Values | Purpose |
|---------|---------------|---------|
| `environment` | dev / staging / prod | Per-environment spend |
| `team` | platform / backend / data | Charge-back to teams |
| `service` | api-gateway / worker / db | Per-service spend |
| `cost-center` | eng-001 / data-002 | Finance charge code |

Enforce tags using AWS Config rules:
```bash
aws configservice put-config-rule --config-rule '{
  "ConfigRuleName": "required-tags",
  "Source": {
    "Owner": "AWS",
    "SourceIdentifier": "REQUIRED_TAGS"
  },
  "InputParameters": "{\"tag1Key\":\"environment\",\"tag2Key\":\"team\",\"tag3Key\":\"service\"}"
}'
```

Tag enforcement in Terraform using `default_tags` in the provider block (shown in the IaC module) — all resources inherit the standard tags automatically.

## Key Concepts

### Cost Explorer — Finding the Biggest Wins

```bash
# Get spend by service for the last month
aws ce get-cost-and-usage \
  --time-period Start=2024-01-01,End=2024-01-31 \
  --granularity MONTHLY \
  --metrics "UnblendedCost" \
  --group-by Type=DIMENSION,Key=SERVICE \
  --query 'ResultsByTime[0].Groups[*].{Service:Keys[0],Cost:Metrics.UnblendedCost.Amount}' \
  | sort -t'"' -k8 -rn | head -20

# Get spend by tag (requires Cost Allocation Tags enabled in billing console)
aws ce get-cost-and-usage \
  --time-period Start=2024-01-01,End=2024-01-31 \
  --granularity MONTHLY \
  --metrics "UnblendedCost" \
  --group-by Type=TAG,Key=team
```

### Budget Alerts

```bash
# Create a monthly budget with 80% and 100% alerts
aws budgets create-budget \
  --account-id $(aws sts get-caller-identity --query Account --output text) \
  --budget '{
    "BudgetName": "monthly-total",
    "BudgetLimit": {"Amount": "500", "Unit": "USD"},
    "TimeUnit": "MONTHLY",
    "BudgetType": "COST"
  }' \
  --notifications-with-subscribers '[
    {
      "Notification": {
        "NotificationType": "ACTUAL",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 80,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "devops-team@company.com"}]
    },
    {
      "Notification": {
        "NotificationType": "FORECASTED",
        "ComparisonOperator": "GREATER_THAN",
        "Threshold": 100,
        "ThresholdType": "PERCENTAGE"
      },
      "Subscribers": [{"SubscriptionType": "EMAIL", "Address": "devops-team@company.com"}]
    }
  ]'
```

### Compute Optimizer

```bash
# Get EC2 recommendations
aws compute-optimizer get-ec2-instance-recommendations \
  --query 'instanceRecommendations[*].{
    Instance:instanceArn,
    Finding:finding,
    Recommended:recommendationOptions[0].instanceType,
    CurrentType:currentInstanceType,
    MonthlySavings:recommendationOptions[0].estimatedMonthlySavings.value
  }' | sort -t'"' -k12 -rn

# Get ECS service recommendations
aws compute-optimizer get-ecs-service-recommendations \
  --query 'ecsServiceRecommendations[*].{
    Service:serviceArn,
    Finding:finding,
    CurrentCPU:currentServiceConfiguration.cpu,
    RecommendedCPU:serviceRecommendationOptions[0].containerRecommendations[0].cpuRecommendation
  }'
```

### Savings Plans vs. Reserved Instances

| | Reserved Instances | Savings Plans |
|-|-------------------|---------------|
| Commitment | Specific instance family + region | $/hour of compute usage |
| Flexibility | Lower (locked to family) | Higher (any EC2, Fargate, Lambda) |
| Discount | Up to 72% | Up to 66% |
| Recommendation | Legacy, specific use cases | Default choice |

**Decision:** Start with 1-year Compute Savings Plans at ~60% of your baseline spend. Review quarterly and adjust.

### Common Waste Patterns to Find and Fix

```bash
# Unattached EBS volumes
aws ec2 describe-volumes \
  --filters Name=status,Values=available \
  --query 'Volumes[*].{ID:VolumeId,Size:Size,Type:VolumeType,AZ:AvailabilityZone}'

# Unused Elastic IPs
aws ec2 describe-addresses \
  --query 'Addresses[?AssociationId==null].{IP:PublicIp,AllocationId:AllocationId}'

# Old EBS snapshots (older than 90 days, not associated with an AMI)
aws ec2 describe-snapshots --owner-ids self \
  --query 'Snapshots[?StartTime<`2024-01-01`].{ID:SnapshotId,Date:StartTime,Size:VolumeSize}'

# Idle NAT Gateways (no bytes processed in 7 days)
aws cloudwatch get-metric-statistics \
  --namespace AWS/NATGateway \
  --metric-name BytesOutToDestination \
  --start-time $(date -d '7 days ago' --iso-8601=seconds) \
  --end-time $(date --iso-8601=seconds) \
  --period 604800 \
  --statistics Sum \
  --dimensions Name=NatGatewayId,Value=nat-YOUR_ID

# RDS instances with low connections (under-utilized)
aws cloudwatch get-metric-statistics \
  --namespace AWS/RDS \
  --metric-name DatabaseConnections \
  --start-time $(date -d '7 days ago' --iso-8601=seconds) \
  --end-time $(date --iso-8601=seconds) \
  --period 604800 \
  --statistics Maximum \
  --dimensions Name=DBInstanceIdentifier,Value=YOUR_DB_ID
```

### Data Transfer Cost Reduction

Data transfer is often an invisible cost driver:

| Transfer Type | Cost |
|--------------|------|
| Within same AZ | Free |
| Cross-AZ (same region) | ~$0.01/GB each direction |
| Cross-region | ~$0.02–0.08/GB |
| Internet egress | ~$0.09/GB (first 10TB) |
| CloudFront egress | ~$0.0085–0.012/GB |

**Actions:**
- Put frequently communicating services in the same AZ
- Use VPC endpoints for S3, DynamoDB, ECR — avoids NAT Gateway costs
- Use CloudFront to serve static assets — cheaper than S3 direct

```bash
# Create VPC endpoint for S3 (no cost, saves NAT Gateway charges)
aws ec2 create-vpc-endpoint \
  --vpc-id $VPC_ID \
  --service-name com.amazonaws.us-east-1.s3 \
  --route-table-ids $PRIV_RT \
  --vpc-endpoint-type Gateway
```

## Assessment Checklist

- [ ] Cost Explorer enabled and top 5 cost drivers identified
- [ ] Monthly Budget alert configured at 80% and 100%
- [ ] All resources tagged with environment, team, service tags
- [ ] Compute Optimizer reviewed — at least one right-sizing recommendation actioned
- [ ] Unattached EBS volumes and unused EIPs cleaned up
- [ ] VPC Gateway endpoints for S3 and DynamoDB created
- [ ] Can explain the difference between Reserved Instances and Savings Plans
