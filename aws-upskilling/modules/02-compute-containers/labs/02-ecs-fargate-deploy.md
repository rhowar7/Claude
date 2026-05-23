# Lab 2: ECS Fargate Deployment

Deploy a containerized web app to ECS Fargate with ECR, ALB, CloudWatch logs, and secrets from Secrets Manager.

**Estimated time:** 3–4 hours  
**Prerequisite:** Lab 1 (VPC must exist, or recreate it)

## Setup

```bash
export AWS_REGION=us-east-1
export AWS_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
export APP_NAME=devops-lab-app
```

## Step 1: Create ECR Repository

```bash
aws ecr create-repository \
  --repository-name $APP_NAME \
  --image-scanning-configuration scanOnPush=true \
  --encryption-configuration encryptionType=AES256 \
  --tags Key=environment,Value=lab

ECR_URI="$AWS_ACCOUNT.dkr.ecr.$AWS_REGION.amazonaws.com/$APP_NAME"
echo "ECR URI: $ECR_URI"
```

## Step 2: Build and Push a Docker Image

```bash
mkdir /tmp/myapp && cat > /tmp/myapp/Dockerfile <<'EOF'
FROM python:3.12-slim
WORKDIR /app
COPY app.py .
EXPOSE 8080
CMD ["python", "app.py"]
EOF

cat > /tmp/myapp/app.py <<'EOF'
import http.server
import os
import json

class Handler(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == '/health':
            self.send_response(200)
            self.end_headers()
            self.wfile.write(b'OK')
        else:
            body = json.dumps({
                "service": "devops-lab",
                "env": os.environ.get("ENV", "unknown"),
                "hostname": os.uname().nodename
            }).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            self.wfile.write(body)
    def log_message(self, *args): pass

server = http.server.HTTPServer(('0.0.0.0', 8080), Handler)
print("Listening on :8080")
server.serve_forever()
EOF

cd /tmp/myapp

# Authenticate to ECR
aws ecr get-login-password | docker login \
  --username AWS --password-stdin $ECR_URI

docker build -t $APP_NAME .
docker tag $APP_NAME:latest $ECR_URI:latest
docker push $ECR_URI:latest

echo "Image pushed: $ECR_URI:latest"
```

## Step 3: Create a Secret in Secrets Manager

```bash
aws secretsmanager create-secret \
  --name "$APP_NAME/db-password" \
  --description "Fake DB password for lab" \
  --secret-string '{"password":"super-secret-lab-value"}'
```

## Step 4: IAM Roles

```bash
# Task execution role (ECS agent permissions)
aws iam create-role \
  --role-name ecsTaskExecutionRole \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Principal": {"Service": "ecs-tasks.amazonaws.com"},
      "Action": "sts:AssumeRole"
    }]
  }' 2>/dev/null || echo "Role already exists"

aws iam attach-role-policy \
  --role-name ecsTaskExecutionRole \
  --policy-arn arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy

# Grant execution role access to our secret
SECRET_ARN=$(aws secretsmanager describe-secret \
  --secret-id "$APP_NAME/db-password" \
  --query ARN --output text)

aws iam put-role-policy \
  --role-name ecsTaskExecutionRole \
  --policy-name secrets-access \
  --policy-document "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [{
      \"Effect\": \"Allow\",
      \"Action\": [\"secretsmanager:GetSecretValue\"],
      \"Resource\": \"$SECRET_ARN\"
    }]
  }"

# Task role (application permissions — minimal for this lab)
aws iam create-role \
  --role-name $APP_NAME-task-role \
  --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{
      "Effect": "Allow",
      "Principal": {"Service": "ecs-tasks.amazonaws.com"},
      "Action": "sts:AssumeRole"
    }]
  }' 2>/dev/null || echo "Role already exists"
```

## Step 5: CloudWatch Log Group

```bash
aws logs create-log-group --log-group-name /ecs/$APP_NAME
aws logs put-retention-policy \
  --log-group-name /ecs/$APP_NAME \
  --retention-in-days 7
```

## Step 6: ECS Cluster and Task Definition

```bash
# Create cluster
aws ecs create-cluster \
  --cluster-name devops-lab \
  --capacity-providers FARGATE FARGATE_SPOT \
  --default-capacity-provider-strategy \
    capacityProvider=FARGATE,weight=1

# Register task definition
aws ecs register-task-definition --cli-input-json "{
  \"family\": \"$APP_NAME\",
  \"networkMode\": \"awsvpc\",
  \"requiresCompatibilities\": [\"FARGATE\"],
  \"cpu\": \"256\",
  \"memory\": \"512\",
  \"executionRoleArn\": \"arn:aws:iam::$AWS_ACCOUNT:role/ecsTaskExecutionRole\",
  \"taskRoleArn\": \"arn:aws:iam::$AWS_ACCOUNT:role/$APP_NAME-task-role\",
  \"containerDefinitions\": [{
    \"name\": \"$APP_NAME\",
    \"image\": \"$ECR_URI:latest\",
    \"portMappings\": [{\"containerPort\": 8080, \"protocol\": \"tcp\"}],
    \"logConfiguration\": {
      \"logDriver\": \"awslogs\",
      \"options\": {
        \"awslogs-group\": \"/ecs/$APP_NAME\",
        \"awslogs-region\": \"$AWS_REGION\",
        \"awslogs-stream-prefix\": \"ecs\"
      }
    },
    \"environment\": [{\"name\": \"ENV\", \"value\": \"lab\"}],
    \"secrets\": [{
      \"name\": \"DB_PASSWORD\",
      \"valueFrom\": \"$SECRET_ARN\"
    }],
    \"healthCheck\": {
      \"command\": [\"CMD-SHELL\", \"curl -f http://localhost:8080/health || exit 1\"],
      \"interval\": 30,
      \"timeout\": 5,
      \"retries\": 3,
      \"startPeriod\": 30
    }
  }]
}"
```

## Step 7: ALB and Target Group for ECS

```bash
# Reuse VPC from Lab 1 or set these manually:
# VPC_ID=vpc-xxx  PUB_SUB_A=subnet-xxx  PUB_SUB_B=subnet-xxx
# PRIV_SUB_A=subnet-xxx  PRIV_SUB_B=subnet-xxx

# ALB security group
ALB_SG=$(aws ec2 create-security-group \
  --group-name ecs-alb-sg --description "ECS ALB" --vpc-id $VPC_ID \
  --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $ALB_SG \
  --protocol tcp --port 80 --cidr 0.0.0.0/0

# ECS task security group (allow from ALB only)
ECS_SG=$(aws ec2 create-security-group \
  --group-name ecs-task-sg --description "ECS tasks" --vpc-id $VPC_ID \
  --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $ECS_SG \
  --protocol tcp --port 8080 --source-group $ALB_SG

# ALB
ALB_ARN=$(aws elbv2 create-load-balancer \
  --name ecs-lab-alb \
  --subnets $PUB_SUB_A $PUB_SUB_B \
  --security-groups $ALB_SG \
  --query 'LoadBalancers[0].LoadBalancerArn' --output text)

# Target group (IP type for Fargate)
TG_ARN=$(aws elbv2 create-target-group \
  --name ecs-lab-tg \
  --protocol HTTP --port 8080 \
  --vpc-id $VPC_ID \
  --target-type ip \
  --health-check-path /health \
  --query 'TargetGroups[0].TargetGroupArn' --output text)

aws elbv2 create-listener \
  --load-balancer-arn $ALB_ARN \
  --protocol HTTP --port 80 \
  --default-actions Type=forward,TargetGroupArn=$TG_ARN
```

## Step 8: Create ECS Service

```bash
aws ecs create-service \
  --cluster devops-lab \
  --service-name $APP_NAME \
  --task-definition $APP_NAME \
  --desired-count 2 \
  --launch-type FARGATE \
  --network-configuration "awsvpcConfiguration={
    subnets=[$PRIV_SUB_A,$PRIV_SUB_B],
    securityGroups=[$ECS_SG],
    assignPublicIp=DISABLED
  }" \
  --load-balancers "targetGroupArn=$TG_ARN,containerName=$APP_NAME,containerPort=8080" \
  --enable-execute-command \
  --deployment-configuration "minimumHealthyPercent=50,maximumPercent=200,deploymentCircuitBreaker={enable=true,rollback=true}"

echo "Waiting for service to stabilize..."
aws ecs wait services-stable --cluster devops-lab --services $APP_NAME
```

## Step 9: Test

```bash
ALB_DNS=$(aws elbv2 describe-load-balancers \
  --load-balancer-arns $ALB_ARN \
  --query 'LoadBalancers[0].DNSName' --output text)

curl http://$ALB_DNS
# Should return JSON with service name, env, and hostname

# Check logs
aws logs tail /ecs/$APP_NAME --follow
```

## Step 10: ECS Exec (Container Debugging)

```bash
# Get a task ARN
TASK_ARN=$(aws ecs list-tasks \
  --cluster devops-lab --service-name $APP_NAME \
  --query 'taskArns[0]' --output text)

# Shell into the running container
aws ecs execute-command \
  --cluster devops-lab \
  --task $TASK_ARN \
  --container $APP_NAME \
  --interactive \
  --command "/bin/sh"
```

Note: ECS Exec requires the SSM agent in the container image and the task role to have `ssmmessages:*` permissions.

## Reflection Questions

1. Why is the target type `ip` (not `instance`) for Fargate?
2. What's the difference between `executionRoleArn` and `taskRoleArn`?
3. The deployment circuit breaker is enabled — what happens if the new task fails health checks?
4. How would you do a zero-downtime rolling deploy after updating the image?
5. How would you add auto-scaling to the ECS service based on ALB request count?
