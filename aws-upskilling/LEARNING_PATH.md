# AWS Upskilling — Learning Path

## Phase 1: Foundations (Weeks 1–2)

**Goal:** Every engineer can navigate the AWS console, use the CLI, and understand the fundamental building blocks.

### Week 1 — Identity, Networking, Storage

**IAM (Identity & Access Management)**
- Users, Groups, Roles, Policies
- Least-privilege principle
- IAM policy simulator
- Service roles vs. instance profiles
- MFA enforcement

**VPC (Virtual Private Cloud)**
- CIDR blocks and subnetting
- Public vs. private subnets
- Internet Gateway, NAT Gateway
- Security Groups vs. NACLs
- VPC Peering and Transit Gateway (concepts)

**S3**
- Bucket policies and ACLs
- Versioning and lifecycle rules
- Encryption at rest (SSE-S3, SSE-KMS, SSE-C)
- S3 event notifications
- Presigned URLs

**Lab:** [01-foundations/labs/](modules/01-foundations/labs/)

---

### Week 2 — Compute and CLI Proficiency

**EC2**
- Instance types and purchasing options (On-Demand, Reserved, Spot)
- AMIs and launch templates
- User data scripts
- Elastic IPs and placement groups
- Auto Scaling Groups + Application Load Balancer

**AWS CLI & SDKs**
- `aws configure` and named profiles
- Common patterns: `--query`, `--output`, `--filter`
- AWS CLI v2 SSO integration
- Boto3 basics (Python SDK)

**CloudShell**
- Browser-based shell with pre-configured credentials
- Good for quick operational tasks

**Lab:** EC2 + ALB + Auto Scaling via CLI only (no console)

---

## Phase 2: Compute & Containers (Weeks 3–4)

**Goal:** Run containerized workloads on AWS using ECS and EKS. Understand when to use Lambda for serverless.

### ECS (Elastic Container Service)
- Task definitions and container definitions
- ECS on Fargate vs. EC2 launch type
- Service auto-scaling
- Service discovery with Cloud Map
- ECS Exec for debugging

### ECR (Elastic Container Registry)
- Pushing/pulling images
- Lifecycle policies to control image retention
- Image scanning (basic + enhanced)

### EKS (Elastic Kubernetes Service)
- Managed control plane
- Node groups (managed, self-managed, Fargate profiles)
- EKS Add-ons: CoreDNS, kube-proxy, VPC CNI, EBS CSI
- IRSA (IAM Roles for Service Accounts)
- eksctl and kubectl basics
- Cluster autoscaler and Karpenter

### Lambda
- Execution model and cold starts
- Layers and container image packaging
- Event sources: API Gateway, S3, SQS, EventBridge
- Lambda Power Tuning
- Concurrency: reserved vs. provisioned

**Lab:** Deploy a containerized app to ECS Fargate + expose via ALB. Then port the same app to EKS.

---

## Phase 3: CI/CD & Automation (Weeks 5–6)

**Goal:** Automate build → test → deploy pipelines that run on every commit.

### AWS-Native CI/CD
- **CodeCommit**: Git repositories (or use GitHub/GitLab as source)
- **CodeBuild**: Managed build service, `buildspec.yml`
- **CodeDeploy**: Blue/green and rolling deployments to EC2, ECS, Lambda
- **CodePipeline**: Orchestrating the full pipeline with stages and actions

### GitHub Actions on AWS
- OIDC federation — no long-lived credentials in GitHub secrets
- `aws-actions/configure-aws-credentials` action
- Building and pushing to ECR from GitHub Actions
- Deploying to ECS or EKS from GitHub Actions

### EventBridge & Automation
- Event-driven pipelines triggered by ECR pushes, S3 uploads, etc.
- Systems Manager (SSM) Run Command and Automation documents
- AWS Step Functions for complex workflows

### Pipeline Security
- Least-privilege IAM roles for CI/CD
- SAST integration (Semgrep, Checkov in pipeline)
- Container image scanning before push
- Secrets in AWS Secrets Manager — never in env vars or code

**Lab:** Full pipeline: GitHub → CodeBuild (build + test + scan) → ECR → ECS deploy. OIDC auth, no static credentials.

---

## Phase 4: Infrastructure as Code (Weeks 7–8)

**Goal:** Every resource is declared as code. No manual changes in production.

### Terraform on AWS
- Provider configuration and state backends (S3 + DynamoDB lock)
- Resource lifecycle: `plan`, `apply`, `destroy`
- Modules: local and registry
- Workspaces vs. directory-per-environment
- `terraform import` for existing resources
- Terragrunt for DRY multi-environment setups
- `tflint`, `checkov`, `tfsec` for linting and security scanning

### CloudFormation
- Template anatomy: Parameters, Resources, Outputs, Conditions
- Stacks and StackSets
- Change sets — always preview before apply
- Nested stacks and cross-stack references
- cfn-lint for validation
- When to prefer CFN over Terraform (AWS-native services, StackSets)

### AWS CDK
- Infrastructure as real code (TypeScript, Python, Java)
- Constructs: L1 (Cfn*), L2 (opinionated), L3 (patterns)
- CDK Pipelines for self-mutating CI/CD
- CDK vs. Terraform decision guide

### Drift Detection
- CloudFormation drift detection
- `terraform plan` in CI to catch manual changes

**Lab:** Deploy the full ECS app stack from Phase 2 using Terraform (S3 backend, modular, multi-env). Run `checkov` and `tfsec` in CI.

---

## Phase 5: Observability (Week 9)

**Goal:** Know what your systems are doing at all times. Alerts fire before users notice.

### CloudWatch
- Metrics: standard vs. custom metrics
- Alarms: static thresholds vs. anomaly detection
- Dashboards: operational and executive views
- Logs: log groups, retention policies, metric filters
- Logs Insights: query language for ad-hoc analysis
- Container Insights for ECS/EKS

### X-Ray (Distributed Tracing)
- Instrumentation: SDK vs. X-Ray daemon vs. ADOT
- Service maps and trace analysis
- Sampling rules
- Integration with API Gateway, Lambda, ECS

### AWS Distro for OpenTelemetry (ADOT)
- OpenTelemetry collector on ECS/EKS
- Sending traces to X-Ray, metrics to CloudWatch
- Standard instrumentation for containerized apps

### Alerting Strategy
- Alarm fatigue: alert on symptoms, not causes
- SNS → PagerDuty/OpsGenie integration
- Runbook links in alarm descriptions

**Lab:** Add CloudWatch Container Insights to the ECS cluster from Phase 2. Create dashboards for CPU, memory, request count, error rate. Set alarms with SNS notifications.

---

## Phase 6: Security (Week 10)

**Goal:** Security is built in, not bolted on. Shift left — catch issues in the pipeline.

### IAM Deep Dive
- Permission boundaries
- SCPs (Service Control Policies) in AWS Organizations
- Cross-account role assumption
- IAM Access Analyzer — find over-permissive policies
- AWS Identity Center (SSO) for team access

### Secrets Management
- AWS Secrets Manager: rotation, cross-account access
- AWS Systems Manager Parameter Store (SecureString)
- Never put secrets in environment variables, user data, or code

### Encryption
- KMS: CMKs, key policies, key grants
- Envelope encryption pattern
- EBS, RDS, S3 encryption with KMS

### Threat Detection & Compliance
- GuardDuty: threat detection (anomaly, crypto mining, exfiltration signals)
- Security Hub: aggregated findings, compliance standards (CIS, PCI DSS)
- Config: resource compliance rules and conformance packs
- Inspector: EC2 and container vulnerability scanning
- CloudTrail: API audit log — never disable, send to centralized S3

### Network Security
- WAF: managed rule groups, rate limiting
- Shield Standard vs. Advanced
- VPC Flow Logs

**Lab:** Audit an existing IAM setup with Access Analyzer. Enable GuardDuty, Security Hub (CIS benchmark), and CloudTrail in the sandbox account. Rotate a secret in Secrets Manager.

---

## Phase 7: Cost Optimization (Week 11)

**Goal:** Build cost awareness into every deployment decision. No surprise bills.

### Cost Visibility
- Cost Explorer: trends, service breakdown, forecasting
- AWS Budgets: alerts before you overspend
- Cost and Usage Report (CUR) → Athena for deep analysis
- Resource tagging strategy (environment, team, service, cost-center)

### Right-Sizing
- Compute Optimizer: EC2, ECS, Lambda recommendations
- RDS instance recommendations
- Spot Instances for non-critical and batch workloads
- Fargate Spot for ECS tasks

### Purchasing Options
- Reserved Instances vs. Savings Plans (prefer Savings Plans for flexibility)
- 1-year vs. 3-year commitment trade-offs
- Convertible vs. Standard RIs

### Architecture for Cost
- Use S3 Intelligent-Tiering for unknown access patterns
- Set S3 lifecycle rules (Standard → Glacier after 90 days)
- Delete unattached EBS volumes, unused EIPs, idle NAT Gateways
- Lambda vs. ECS: cost model differences at scale
- Data transfer costs: keep traffic within a region/AZ where possible

**Lab:** Enable Cost Explorer, create a tagging policy, set a Budget alert, and run Compute Optimizer on the sandbox account. Identify and clean up at least 3 wasteful resources.

---

## Milestone Checkpoints

| Milestone | Criteria |
|-----------|----------|
| Phase 1 Complete | Can provision a 3-tier architecture (ALB + EC2 + RDS) using the CLI only |
| Phase 2 Complete | Running app on ECS Fargate and EKS, images in ECR with scanning enabled |
| Phase 3 Complete | Zero-touch deploy from GitHub commit to ECS using OIDC — no static secrets |
| Phase 4 Complete | Entire stack provisioned via Terraform with S3 backend, checked by Checkov in CI |
| Phase 5 Complete | Dashboards live, alarms set, traces visible in X-Ray |
| Phase 6 Complete | IAM Access Analyzer clean, GuardDuty enabled, no plaintext secrets in codebase |
| Phase 7 Complete | Budgets set, resources tagged, Compute Optimizer reviewed, at least 10% cost reduction identified |
| Program Complete | AWS SAA-C03 certification achieved |
