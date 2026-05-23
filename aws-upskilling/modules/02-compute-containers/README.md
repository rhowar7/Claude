# Module 2: Compute & Containers

**Duration:** 2 weeks | **Prerequisite:** Module 1

## Learning Objectives

- Build and push Docker images to Amazon ECR with vulnerability scanning
- Deploy containerized applications on ECS Fargate behind an ALB
- Stand up an EKS cluster and deploy workloads using kubectl
- Configure IRSA (IAM Roles for Service Accounts) for pod-level permissions
- Know when to choose Lambda, ECS Fargate, or EKS

## Study Resources

| Topic | Resource | Time |
|-------|----------|------|
| ECS | [ECS Developer Guide](https://docs.aws.amazon.com/AmazonECS/latest/developerguide/Welcome.html) | 3h |
| EKS | [EKS Best Practices Guide](https://aws.github.io/aws-eks-best-practices/) | 4h |
| Lambda | [Lambda Developer Guide](https://docs.aws.amazon.com/lambda/latest/dg/welcome.html) | 2h |
| Karpenter | [Karpenter Docs](https://karpenter.sh/docs/) | 1h |

## Decision Guide: ECS vs EKS vs Lambda

```
Is the workload event-driven and short-lived (<15 min)?
  └── Yes → Lambda

Is the team already Kubernetes-native?
  └── Yes → EKS
  └── No  → ECS Fargate (simpler ops, no control plane to manage)

Do you need advanced scheduling, custom resource definitions, or multi-cluster federation?
  └── Yes → EKS

Default: ECS Fargate — lowest operational overhead
```

## Key Concepts

### ECS Task Definition (Fargate)

```json
{
  "family": "myapp",
  "networkMode": "awsvpc",
  "requiresCompatibilities": ["FARGATE"],
  "cpu": "512",
  "memory": "1024",
  "executionRoleArn": "arn:aws:iam::ACCOUNT:role/ecsTaskExecutionRole",
  "taskRoleArn": "arn:aws:iam::ACCOUNT:role/myapp-task-role",
  "containerDefinitions": [
    {
      "name": "myapp",
      "image": "ACCOUNT.dkr.ecr.us-east-1.amazonaws.com/myapp:latest",
      "portMappings": [{"containerPort": 8080, "protocol": "tcp"}],
      "logConfiguration": {
        "logDriver": "awslogs",
        "options": {
          "awslogs-group": "/ecs/myapp",
          "awslogs-region": "us-east-1",
          "awslogs-stream-prefix": "ecs"
        }
      },
      "environment": [
        {"name": "ENV", "value": "production"}
      ],
      "secrets": [
        {
          "name": "DB_PASSWORD",
          "valueFrom": "arn:aws:secretsmanager:us-east-1:ACCOUNT:secret:myapp/db-password"
        }
      ],
      "healthCheck": {
        "command": ["CMD-SHELL", "curl -f http://localhost:8080/health || exit 1"],
        "interval": 30,
        "timeout": 5,
        "retries": 3,
        "startPeriod": 60
      }
    }
  ]
}
```

**Key points:**
- `executionRoleArn`: allows ECS agent to pull images and write logs
- `taskRoleArn`: permissions your *application code* needs (S3, DynamoDB, etc.)
- Never use static credentials in environment variables — use `secrets` with Secrets Manager

### IRSA (IAM Roles for Service Accounts) on EKS

IRSA lets pods assume an IAM role without static credentials:

```bash
# 1. Create OIDC provider for the cluster
eksctl utils associate-iam-oidc-provider \
  --cluster my-cluster --approve

# 2. Create IAM role with trust policy for the service account
eksctl create iamserviceaccount \
  --cluster my-cluster \
  --namespace default \
  --name myapp-sa \
  --attach-policy-arn arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess \
  --approve

# 3. Reference in your pod spec
# spec:
#   serviceAccountName: myapp-sa
```

Trust policy pattern:
```json
{
  "Principal": {
    "Federated": "arn:aws:iam::ACCOUNT:oidc-provider/oidc.eks.REGION.amazonaws.com/id/CLUSTER_ID"
  },
  "Action": "sts:AssumeRoleWithWebIdentity",
  "Condition": {
    "StringEquals": {
      "oidc.eks.REGION.amazonaws.com/id/CLUSTER_ID:sub": "system:serviceaccount:NAMESPACE:SA_NAME"
    }
  }
}
```

### ECR Image Scanning

```bash
# Enable enhanced scanning on a repository (uses Inspector)
aws ecr put-registry-scanning-configuration \
  --scan-type ENHANCED \
  --rules '[{
    "repositoryFilters": [{"filter": "*", "filterType": "WILDCARD"}],
    "scanFrequency": "CONTINUOUS_SCAN"
  }]'

# Check scan findings
aws ecr describe-image-scan-findings \
  --repository-name myapp \
  --image-id imageTag=latest \
  --query 'imageScanFindings.findings[?severity==`CRITICAL`]'
```

**Policy:** Block deployments of images with CRITICAL CVEs. Wire this check into CI.

### Karpenter vs. Cluster Autoscaler

| | Cluster Autoscaler | Karpenter |
|-|-------------------|-----------|
| Scales | Node groups | Individual nodes |
| Speed | Slower (ASG) | Faster (direct EC2) |
| Flexibility | Limited to pre-defined node groups | Any instance type matching constraints |
| Cost optimization | Manual spot config | Automatic spot/on-demand mix |
| Recommendation | Legacy clusters | New EKS clusters |

## Assessment Checklist

- [ ] Built a Docker image, pushed to ECR, verified scan results
- [ ] Deployed an ECS Fargate service with ALB, secrets from Secrets Manager
- [ ] Used ECS Exec to shell into a running container for debugging
- [ ] Created an EKS cluster with eksctl, deployed a workload with kubectl
- [ ] Configured IRSA — verified the pod can access S3 without static credentials
- [ ] Can explain why you'd choose ECS Fargate over EKS for a new project

## Lab

See [labs/02-ecs-fargate-deploy.md](labs/02-ecs-fargate-deploy.md)
