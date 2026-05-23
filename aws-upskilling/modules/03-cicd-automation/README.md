# Module 3: CI/CD & Automation

**Duration:** 2 weeks | **Prerequisite:** Module 2

## Learning Objectives

- Build a full CI/CD pipeline: code commit → build → test → scan → push to ECR → deploy to ECS
- Authenticate GitHub Actions to AWS using OIDC — zero static credentials
- Use CodeBuild with `buildspec.yml` for build and test stages
- Implement deployment strategies: rolling, blue/green
- Integrate security scanning (Checkov, Trivy) as pipeline gates

## Study Resources

| Topic | Resource | Time |
|-------|----------|------|
| GitHub Actions OIDC | [AWS OIDC docs](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_providers_create_oidc.html) | 1h |
| CodeBuild | [CodeBuild User Guide](https://docs.aws.amazon.com/codebuild/latest/userguide/welcome.html) | 2h |
| CodePipeline | [CodePipeline User Guide](https://docs.aws.amazon.com/codepipeline/latest/userguide/welcome.html) | 2h |
| CodeDeploy | [CodeDeploy ECS blue/green](https://docs.aws.amazon.com/codedeploy/latest/userguide/deployment-steps-ecs.html) | 1h |

## Key Concepts

### GitHub Actions OIDC — No Static Credentials

Instead of storing `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` in GitHub secrets, use OIDC federation:

```bash
# 1. Create OIDC provider (one-time per account)
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1

# 2. Create IAM role with trust policy scoped to your repo
# See labs/ for the full trust policy
```

Trust policy (scope to specific repo and branch):
```json
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {
      "Federated": "arn:aws:iam::ACCOUNT:oidc-provider/token.actions.githubusercontent.com"
    },
    "Action": "sts:AssumeRoleWithWebIdentity",
    "Condition": {
      "StringLike": {
        "token.actions.githubusercontent.com:sub": "repo:YOUR_ORG/YOUR_REPO:ref:refs/heads/main"
      },
      "StringEquals": {
        "token.actions.githubusercontent.com:aud": "sts.amazonaws.com"
      }
    }
  }]
}
```

### GitHub Actions Workflow — Build, Scan, Push, Deploy

```yaml
# .github/workflows/deploy.yml
name: Build and Deploy

on:
  push:
    branches: [main]

permissions:
  id-token: write   # Required for OIDC
  contents: read

env:
  AWS_REGION: us-east-1
  ECR_REPOSITORY: devops-lab-app
  ECS_CLUSTER: devops-lab
  ECS_SERVICE: devops-lab-app

jobs:
  build-and-deploy:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4

      - name: Configure AWS credentials (OIDC)
        uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: arn:aws:iam::${{ secrets.AWS_ACCOUNT_ID }}:role/github-actions-deploy
          aws-region: ${{ env.AWS_REGION }}

      - name: Login to ECR
        id: login-ecr
        uses: aws-actions/amazon-ecr-login@v2

      - name: Run Trivy scan on Dockerfile
        uses: aquasecurity/trivy-action@master
        with:
          scan-type: fs
          scan-ref: .
          severity: CRITICAL
          exit-code: 1   # Fail pipeline on CRITICAL CVEs

      - name: Build, tag, push image
        id: build-image
        env:
          ECR_REGISTRY: ${{ steps.login-ecr.outputs.registry }}
          IMAGE_TAG: ${{ github.sha }}
        run: |
          docker build -t $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG .
          docker push $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG
          echo "image=$ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG" >> $GITHUB_OUTPUT

      - name: Render ECS task definition with new image
        id: task-def
        uses: aws-actions/amazon-ecs-render-task-definition@v1
        with:
          task-definition: task-definition.json
          container-name: devops-lab-app
          image: ${{ steps.build-image.outputs.image }}

      - name: Deploy to ECS
        uses: aws-actions/amazon-ecs-deploy-task-definition@v1
        with:
          task-definition: ${{ steps.task-def.outputs.task-definition }}
          service: ${{ env.ECS_SERVICE }}
          cluster: ${{ env.ECS_CLUSTER }}
          wait-for-service-stability: true
```

### CodeBuild buildspec.yml

```yaml
version: 0.2

env:
  variables:
    AWS_REGION: us-east-1
  secrets-manager:
    DB_PASSWORD: myapp/db-password:password

phases:
  install:
    runtime-versions:
      python: 3.12
    commands:
      - pip install -r requirements.txt
      - pip install checkov trivy-python-client

  pre_build:
    commands:
      - echo "Running tests..."
      - python -m pytest tests/ -v --tb=short
      - echo "Scanning IaC..."
      - checkov -d terraform/ --compact --quiet
      - echo "Logging into ECR..."
      - aws ecr get-login-password | docker login --username AWS --password-stdin $ECR_URI

  build:
    commands:
      - docker build -t $ECR_URI:$CODEBUILD_RESOLVED_SOURCE_VERSION .
      - docker push $ECR_URI:$CODEBUILD_RESOLVED_SOURCE_VERSION
      - docker tag $ECR_URI:$CODEBUILD_RESOLVED_SOURCE_VERSION $ECR_URI:latest
      - docker push $ECR_URI:latest

  post_build:
    commands:
      - printf '[{"name":"myapp","imageUri":"%s"}]' \
          "$ECR_URI:$CODEBUILD_RESOLVED_SOURCE_VERSION" > imagedefinitions.json

artifacts:
  files:
    - imagedefinitions.json
    - appspec.yml
    - taskdef.json
```

### Deployment Strategy Comparison

| Strategy | Downtime | Rollback Speed | Risk | Best For |
|----------|----------|---------------|------|----------|
| In-place | Brief | Slow | High | Dev only |
| Rolling | None | Medium | Medium | Most services |
| Blue/Green | None | Fast (swap LB) | Low | Production |
| Canary | None | Fast | Very Low | High-traffic, risk-averse |

**ECS Blue/Green with CodeDeploy:**
- CodeDeploy creates a new task set (green)
- Routes test traffic to green, then shifts production traffic
- Keeps blue running for configurable time — instant rollback by swapping back

### EventBridge Automation Pattern

```bash
# Trigger a pipeline when an image is pushed to ECR
aws events put-rule \
  --name ecr-push-trigger \
  --event-pattern '{
    "source": ["aws.ecr"],
    "detail-type": ["ECR Image Action"],
    "detail": {
      "action-type": ["PUSH"],
      "repository-name": ["devops-lab-app"],
      "image-tag": ["latest"]
    }
  }'
```

## Assessment Checklist

- [ ] Created GitHub OIDC provider and role — workflow can assume it with no static keys
- [ ] Trivy scan runs in pipeline and blocks on CRITICAL CVEs
- [ ] Full pipeline: commit → build → test → ECR push → ECS deploy runs automatically
- [ ] Blue/green deployment configured for ECS service via CodeDeploy
- [ ] Can explain why OIDC is better than long-lived access keys for CI/CD

## Lab

See [labs/03-github-actions-ecs.md](labs/03-github-actions-ecs.md)
