# Lab 3: GitHub Actions → ECR → ECS (OIDC, No Static Keys)

Set up a full CI/CD pipeline where every push to `main` builds, scans, and deploys to ECS — authenticated via OIDC.

**Estimated time:** 3–4 hours  
**Prerequisite:** ECS cluster and service from Lab 2

## Step 1: Create the GitHub OIDC Provider

```bash
export AWS_ACCOUNT=$(aws sts get-caller-identity --query Account --output text)

aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

## Step 2: Create the Deploy IAM Role

Replace `YOUR_ORG/YOUR_REPO` with your GitHub org and repo:

```bash
GITHUB_REPO="YOUR_ORG/YOUR_REPO"

aws iam create-role \
  --role-name github-actions-deploy \
  --assume-role-policy-document "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [{
      \"Effect\": \"Allow\",
      \"Principal\": {
        \"Federated\": \"arn:aws:iam::$AWS_ACCOUNT:oidc-provider/token.actions.githubusercontent.com\"
      },
      \"Action\": \"sts:AssumeRoleWithWebIdentity\",
      \"Condition\": {
        \"StringLike\": {
          \"token.actions.githubusercontent.com:sub\": \"repo:$GITHUB_REPO:ref:refs/heads/main\"
        },
        \"StringEquals\": {
          \"token.actions.githubusercontent.com:aud\": \"sts.amazonaws.com\"
        }
      }
    }]
  }"

# Attach minimum necessary permissions
aws iam put-role-policy \
  --role-name github-actions-deploy \
  --policy-name ecs-ecr-deploy \
  --policy-document "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [
      {
        \"Sid\": \"ECRAuth\",
        \"Effect\": \"Allow\",
        \"Action\": \"ecr:GetAuthorizationToken\",
        \"Resource\": \"*\"
      },
      {
        \"Sid\": \"ECRPush\",
        \"Effect\": \"Allow\",
        \"Action\": [
          \"ecr:BatchCheckLayerAvailability\",
          \"ecr:GetDownloadUrlForLayer\",
          \"ecr:BatchGetImage\",
          \"ecr:PutImage\",
          \"ecr:InitiateLayerUpload\",
          \"ecr:UploadLayerPart\",
          \"ecr:CompleteLayerUpload\"
        ],
        \"Resource\": \"arn:aws:ecr:us-east-1:$AWS_ACCOUNT:repository/devops-lab-app\"
      },
      {
        \"Sid\": \"ECSDescribe\",
        \"Effect\": \"Allow\",
        \"Action\": [
          \"ecs:DescribeServices\",
          \"ecs:DescribeTaskDefinition\",
          \"ecs:DescribeTasks\",
          \"ecs:ListTasks\",
          \"ecs:RegisterTaskDefinition\"
        ],
        \"Resource\": \"*\"
      },
      {
        \"Sid\": \"ECSUpdate\",
        \"Effect\": \"Allow\",
        \"Action\": \"ecs:UpdateService\",
        \"Resource\": \"arn:aws:ecs:us-east-1:$AWS_ACCOUNT:service/devops-lab/devops-lab-app\"
      },
      {
        \"Sid\": \"PassRole\",
        \"Effect\": \"Allow\",
        \"Action\": \"iam:PassRole\",
        \"Resource\": [
          \"arn:aws:iam::$AWS_ACCOUNT:role/ecsTaskExecutionRole\",
          \"arn:aws:iam::$AWS_ACCOUNT:role/devops-lab-app-task-role\"
        ]
      }
    ]
  }"

echo "Role ARN: arn:aws:iam::$AWS_ACCOUNT:role/github-actions-deploy"
```

## Step 3: Export Task Definition

```bash
# Export current task definition for use in the workflow
aws ecs describe-task-definition \
  --task-definition devops-lab-app \
  --query 'taskDefinition' > task-definition.json

# Remove fields that can't be used for registration
# (the workflow action handles this automatically)
```

## Step 4: Create the GitHub Actions Workflow

In your repo, create `.github/workflows/deploy.yml`:

```yaml
name: Build and Deploy to ECS

on:
  push:
    branches: [main]

permissions:
  id-token: write
  contents: read

env:
  AWS_REGION: us-east-1
  ECR_REPOSITORY: devops-lab-app
  ECS_CLUSTER: devops-lab
  ECS_SERVICE: devops-lab-app
  CONTAINER_NAME: devops-lab-app

jobs:
  deploy:
    runs-on: ubuntu-latest

    steps:
      - name: Checkout
        uses: actions/checkout@v4

      - name: Configure AWS credentials via OIDC
        uses: aws-actions/configure-aws-credentials@v4
        with:
          role-to-assume: arn:aws:iam::${{ secrets.AWS_ACCOUNT_ID }}:role/github-actions-deploy
          aws-region: ${{ env.AWS_REGION }}

      - name: Verify AWS identity (debugging aid)
        run: aws sts get-caller-identity

      - name: Scan filesystem for vulnerabilities
        uses: aquasecurity/trivy-action@master
        with:
          scan-type: fs
          scan-ref: .
          severity: CRITICAL,HIGH
          exit-code: 1
          ignore-unfixed: true

      - name: Login to Amazon ECR
        id: login-ecr
        uses: aws-actions/amazon-ecr-login@v2

      - name: Build, tag, and push image
        id: build-image
        env:
          ECR_REGISTRY: ${{ steps.login-ecr.outputs.registry }}
          IMAGE_TAG: ${{ github.sha }}
        run: |
          docker build -t $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG .
          docker push $ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG
          echo "image=$ECR_REGISTRY/$ECR_REPOSITORY:$IMAGE_TAG" >> $GITHUB_OUTPUT

      - name: Render new task definition
        id: task-def
        uses: aws-actions/amazon-ecs-render-task-definition@v1
        with:
          task-definition: task-definition.json
          container-name: ${{ env.CONTAINER_NAME }}
          image: ${{ steps.build-image.outputs.image }}

      - name: Deploy to ECS
        uses: aws-actions/amazon-ecs-deploy-task-definition@v1
        with:
          task-definition: ${{ steps.task-def.outputs.task-definition }}
          service: ${{ env.ECS_SERVICE }}
          cluster: ${{ env.ECS_CLUSTER }}
          wait-for-service-stability: true
          wait-for-minutes: 10
```

## Step 5: Add GitHub Secret

In your GitHub repo → Settings → Secrets → Actions:
- Name: `AWS_ACCOUNT_ID`
- Value: your 12-digit AWS account ID

No access keys needed. That's the point.

## Step 6: Trigger and Verify

```bash
# Make a visible change to the app
cat > app.py <<'EOF'
# ... (update the version string or response body)
EOF

git add . && git commit -m "ci: test oidc pipeline"
git push origin main
```

Watch the GitHub Actions run. Verify:
- The `Configure AWS credentials` step succeeds with no `AWS_ACCESS_KEY_ID` secret
- Trivy scan passes (or fails cleanly with findings listed)
- Image is pushed to ECR with the commit SHA tag
- ECS service shows a new deployment in progress
- Service stabilizes with the new task version

## Step 7: Verify Image in ECR

```bash
aws ecr list-images \
  --repository-name devops-lab-app \
  --query 'imageIds[*].imageTag' --output table
```

You should see both `latest` and the commit SHA tag.

## Reflection Questions

1. What's the blast radius of the `github-actions-deploy` role if it were compromised?
2. The Trivy scan uses `exit-code: 1` — what happens if a CVE has no fix available?
3. How would you scope the OIDC trust to only the `main` branch, not all branches?
4. How would you add a manual approval gate before the ECS deploy step?
5. The task definition is stored in the repo — what risks does that introduce?
