# AWS Upskilling Program — DevOps Team

A structured, hands-on upskilling program designed to take a DevOps team from AWS fundamentals to production-grade cloud engineering. Built around the DevOps infinity loop: **Plan → Code → Build → Test → Release → Deploy → Operate → Monitor**.

## Program Goals

| Goal | Outcome |
|------|---------|
| AWS Core Fluency | Every engineer can provision, operate, and troubleshoot core AWS services |
| IaC Discipline | All infrastructure managed via Terraform or CloudFormation — no click-ops |
| CI/CD on AWS | Automated pipelines using AWS-native and third-party tooling |
| Observability | Metrics, logs, and traces wired up from day one |
| Security Posture | IAM least-privilege, secrets management, compliance scanning in pipeline |
| Certification | Each engineer achieves at least AWS Solutions Architect Associate |

## Timeline Overview

| Phase | Module | Duration | Focus |
|-------|--------|----------|-------|
| 1 | Foundations | 2 weeks | IAM, VPC, EC2, S3, CLI/SDK |
| 2 | Compute & Containers | 2 weeks | ECS, EKS, Lambda, ECR |
| 3 | CI/CD & Automation | 2 weeks | CodePipeline, CodeBuild, GitHub Actions on AWS |
| 4 | Infrastructure as Code | 2 weeks | Terraform, CloudFormation, CDK |
| 5 | Observability | 1 week | CloudWatch, X-Ray, OpenTelemetry |
| 6 | Security | 1 week | IAM deep dive, GuardDuty, KMS, Secrets Manager |
| 7 | Cost Optimization | 1 week | Cost Explorer, Savings Plans, tagging strategy |

**Total:** ~11 weeks. Runs alongside normal sprint work — ~6–8 hours/week per engineer.

## How to Use This Program

1. Work through modules in order — each builds on the last
2. Complete the hands-on lab in each module before moving on
3. Use the assessment checklist to self-evaluate readiness
4. Track certification progress in `assessments/certification-paths.md`

## Prerequisites

- AWS account with admin access (use a sandbox/dev account)
- AWS CLI v2 installed and configured
- Terraform >= 1.6 installed
- Docker installed
- Git proficiency assumed

## Repository Structure

```
aws-upskilling/
├── README.md                        # This file
├── LEARNING_PATH.md                 # Detailed phase-by-phase roadmap
├── modules/
│   ├── 01-foundations/              # IAM, VPC, EC2, S3
│   ├── 02-compute-containers/       # ECS, EKS, Lambda
│   ├── 03-cicd-automation/          # CodePipeline, GitHub Actions
│   ├── 04-iac/                      # Terraform, CloudFormation, CDK
│   ├── 05-observability/            # CloudWatch, X-Ray, ADOT
│   ├── 06-security/                 # IAM, KMS, GuardDuty, Secrets Manager
│   └── 07-cost-optimization/        # Cost Explorer, tagging, Savings Plans
├── labs/
│   ├── terraform/                   # Reusable Terraform modules
│   └── cloudformation/              # CloudFormation templates
└── assessments/
    └── certification-paths.md       # AWS cert roadmap and study resources
```

## Team Roles & Recommended Focus

| Role | Priority Modules |
|------|-----------------|
| All engineers | 1, 4, 5, 6 |
| Platform/Infra | All, with depth in 4, 6 |
| App DevOps | 2, 3, 5 |
| Team Lead | 7 (cost) + certification path |
