# Module 1: Foundations

**Duration:** 2 weeks | **Prerequisite:** None

## Learning Objectives

By the end of this module you will be able to:
- Create and manage IAM users, groups, roles, and policies following least-privilege
- Design a VPC with public/private subnets, routing, and security groups
- Launch EC2 instances via launch templates and put them behind an ALB with Auto Scaling
- Manage S3 buckets with versioning, lifecycle, and encryption
- Use the AWS CLI for all of the above — no console required

## Study Resources

| Topic | Resource | Time |
|-------|----------|------|
| IAM | [IAM User Guide](https://docs.aws.amazon.com/IAM/latest/UserGuide/) — Policies and Permissions section | 3h |
| VPC | [VPC Getting Started](https://docs.aws.amazon.com/vpc/latest/userguide/getting-started-ipv4.html) | 2h |
| EC2 | [EC2 User Guide — Instances](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/concepts.html) | 3h |
| S3 | [S3 Developer Guide](https://docs.aws.amazon.com/AmazonS3/latest/userguide/Welcome.html) | 2h |
| AWS CLI | [AWS CLI v2 Reference](https://awscli.amazonaws.com/v2/documentation/api/latest/index.html) | 1h |

## Key Concepts

### IAM Policy Anatomy

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowS3ReadOnSpecificBucket",
      "Effect": "Allow",
      "Action": [
        "s3:GetObject",
        "s3:ListBucket"
      ],
      "Resource": [
        "arn:aws:s3:::my-bucket",
        "arn:aws:s3:::my-bucket/*"
      ],
      "Condition": {
        "StringEquals": {
          "aws:RequestedRegion": "us-east-1"
        }
      }
    }
  ]
}
```

**Rules of thumb:**
- Always specify `Resource` — avoid `"Resource": "*"` wherever possible
- Use `Condition` blocks to scope by IP, MFA, region, or tag
- Deny always wins over Allow
- Use the IAM Policy Simulator before deploying policies

### VPC Design Pattern

```
10.0.0.0/16  (VPC)
├── 10.0.1.0/24  Public Subnet  AZ-a  → Internet Gateway
├── 10.0.2.0/24  Public Subnet  AZ-b  → Internet Gateway
├── 10.0.10.0/24 Private Subnet AZ-a  → NAT Gateway (in public AZ-a)
└── 10.0.11.0/24 Private Subnet AZ-b  → NAT Gateway (in public AZ-b)
```

- Load balancers go in **public** subnets
- Application servers go in **private** subnets
- RDS goes in **private** subnets
- Never put NAT Gateways in private subnets

### Security Groups vs. NACLs

| | Security Group | NACL |
|-|---------------|------|
| Level | Instance/ENI | Subnet |
| State | Stateful (return traffic auto-allowed) | Stateless (must allow both directions) |
| Rules | Allow only | Allow and Deny |
| Evaluation | All rules evaluated | Rules evaluated in order (lowest number first) |

Use SGs as your primary control. Use NACLs only for subnet-level emergency blocks.

### EC2 Auto Scaling + ALB Pattern

```
Internet → ALB (public subnets) → Target Group → ASG (private subnets)
```

Key ASG concepts:
- **Min/Max/Desired** capacity
- **Scaling policies**: Target tracking (preferred), step, scheduled
- **Health checks**: EC2 health check + ELB health check (enable both)
- **Instance refresh**: Rolling replacement with a min healthy percentage

### S3 Encryption Options

| Type | Key Management | Use When |
|------|---------------|----------|
| SSE-S3 | AWS manages keys | Default — fine for non-sensitive data |
| SSE-KMS | Your KMS key | Audit trail, cross-account access, compliance |
| SSE-C | You provide key on each request | Rarely needed |
| Client-side | Encrypt before upload | Data must be encrypted before leaving your network |

## Assessment Checklist

- [ ] Created an IAM role with a custom least-privilege policy and attached it to an EC2 instance
- [ ] Built a VPC with 2 public + 2 private subnets across 2 AZs using the CLI
- [ ] Deployed an ALB + Auto Scaling Group in the VPC, verified health checks pass
- [ ] Created an S3 bucket with SSE-KMS encryption, versioning, and a lifecycle rule
- [ ] Used `aws s3`, `aws ec2`, `aws iam` CLI commands to manage all of the above
- [ ] Can explain the difference between a role, a policy, and a permission boundary

## Lab

See [labs/01-vpc-ec2-alb.md](labs/01-vpc-ec2-alb.md)
