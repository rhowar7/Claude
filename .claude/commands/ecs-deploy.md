Deploy a new image to an ECS service with safety checks. Prompts for required information if not provided as arguments.

Usage: /ecs-deploy [cluster] [service] [image-uri]

## Step 1 — Gather parameters

If cluster, service, or image-uri were not provided in the command arguments, ask the user for them. Then confirm:

```bash
# List available clusters if not specified
aws ecs list-clusters --query 'clusterArns[*]' --output table

# List services in the cluster
aws ecs list-services --cluster <cluster> --output table

# Show current running task definition
aws ecs describe-services --cluster <cluster> --services <service> \
  --query 'services[0].{TaskDef:taskDefinition,Running:runningCount,Desired:desiredCount,Status:status}' \
  --output table
```

## Step 2 — Pre-deploy safety checks

Run these checks and STOP if any fail:

```bash
# 1. Is the image in ECR and has it been scanned?
aws ecr describe-image-scan-findings \
  --repository-name $(echo <image-uri> | cut -d/ -f2 | cut -d: -f1) \
  --image-id imageTag=$(echo <image-uri> | cut -d: -f2) \
  --query 'imageScanFindings.findingSeverityCounts' \
  --output table 2>/dev/null || echo "Image scan results not available"

# 2. Are there CRITICAL vulnerabilities?
CRITICAL=$(aws ecr describe-image-scan-findings \
  --repository-name $(echo <image-uri> | cut -d/ -f2 | cut -d: -f1) \
  --image-id imageTag=$(echo <image-uri> | cut -d: -f2) \
  --query 'imageScanFindings.findingSeverityCounts.CRITICAL' \
  --output text 2>/dev/null || echo 0)
[ "$CRITICAL" -gt 0 ] && echo "WARN: $CRITICAL CRITICAL CVEs found"

# 3. Is the service healthy right now?
aws ecs describe-services --cluster <cluster> --services <service> \
  --query 'services[0].{Running:runningCount,Healthy:healthCheckGracePeriodSeconds,Status:status,Deployments:deployments[*].status}' \
  --output table

# 4. Is there already an in-progress deployment?
IN_PROGRESS=$(aws ecs describe-services --cluster <cluster> --services <service> \
  --query 'length(services[0].deployments[?status!=`PRIMARY`])' --output text)
[ "$IN_PROGRESS" -gt 0 ] && echo "WARN: deployment already in progress"
```

If CRITICAL CVEs > 0 or another deployment is in progress, ask the user to confirm before proceeding.

## Step 3 — Register new task definition

```bash
# Get current task definition
CURRENT_TD=$(aws ecs describe-services --cluster <cluster> --services <service> \
  --query 'services[0].taskDefinition' --output text)

# Get the task def JSON and update the image
aws ecs describe-task-definition \
  --task-definition $CURRENT_TD \
  --query 'taskDefinition' > /tmp/current-td.json

# Update the container image (for the first container by default)
CONTAINER_NAME=$(cat /tmp/current-td.json | python3 -c \
  "import json,sys; print(json.load(sys.stdin)['containerDefinitions'][0]['name'])")

cat /tmp/current-td.json | python3 -c "
import json, sys
td = json.load(sys.stdin)
# Remove fields that can't be used for registration
for field in ['taskDefinitionArn','revision','status','requiresAttributes',
              'compatibilities','registeredAt','registeredBy']:
    td.pop(field, None)
for cd in td['containerDefinitions']:
    if cd['name'] == '$CONTAINER_NAME':
        cd['image'] = '<image-uri>'
print(json.dumps(td))
" > /tmp/new-td.json

NEW_TD_ARN=$(aws ecs register-task-definition \
  --cli-input-json file:///tmp/new-td.json \
  --query 'taskDefinition.taskDefinitionArn' --output text)
echo "New task definition: $NEW_TD_ARN"
```

## Step 4 — Deploy

```bash
aws ecs update-service \
  --cluster <cluster> \
  --service <service> \
  --task-definition $NEW_TD_ARN \
  --force-new-deployment

echo "Deployment started. Waiting for service to stabilize (up to 10 minutes)..."
aws ecs wait services-stable --cluster <cluster> --services <service>
```

## Step 5 — Post-deploy verification

```bash
# Confirm new task definition is running
aws ecs describe-services --cluster <cluster> --services <service> \
  --query 'services[0].{Running:runningCount,TaskDef:taskDefinition,Status:status}' \
  --output table

# Show recent events
aws ecs describe-services --cluster <cluster> --services <service> \
  --query 'services[0].events[:5].{Time:createdAt,Message:message}' \
  --output table

# Check ALB target health
TG_ARN=$(aws elbv2 describe-target-groups \
  --query "TargetGroups[?contains(TargetGroupName,'$(echo <service> | cut -c1-20)')].TargetGroupArn" \
  --output text | head -1)
[ -n "$TG_ARN" ] && aws elbv2 describe-target-health \
  --target-group-arn $TG_ARN \
  --query 'TargetHealthDescriptions[*].{Target:Target.Id,Health:TargetHealth.State}' \
  --output table
```

## Outcome

Report:
- Whether the deployment succeeded or failed
- The old vs. new task definition revision numbers
- Current running/healthy task count
- If it failed: the last 3 service events explaining why, and the rollback command:
  ```bash
  aws ecs update-service --cluster <cluster> --service <service> \
    --task-definition <previous-td-arn>
  ```
