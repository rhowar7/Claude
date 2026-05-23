# AWS Certification Roadmap — DevOps Team

## Recommended Path for DevOps Engineers

```
Foundation (optional, fast)
  └── AWS Cloud Practitioner (CLF-C02)  ← Skip if you've done any of modules 1-3

Associate (required for all)
  └── AWS Solutions Architect Associate (SAA-C03)  ← Primary target

Specialty (choose based on role)
  ├── AWS DevOps Engineer Professional (DOP-C02)    ← For platform engineers
  ├── AWS SysOps Administrator Associate (SOA-C02)  ← For ops-focused engineers
  └── AWS Security Specialty (SCS-C02)              ← For security-focused engineers
```

## SAA-C03 — Solutions Architect Associate

**Target date:** End of program (week 11)  
**Exam format:** 65 questions, 130 minutes, multiple choice / multiple response  
**Passing score:** 720/1000

### Domain Breakdown

| Domain | Weight | Maps to Module |
|--------|--------|---------------|
| Design Resilient Architectures | 26% | 1, 2 |
| Design High-Performing Architectures | 24% | 2, 5 |
| Design Secure Architectures | 26% | 6 |
| Design Cost-Optimized Architectures | 24% | 7 |

### Study Plan (3 weeks, alongside modules 5–7)

**Week 9:**
- Read AWS [Well-Architected Framework](https://docs.aws.amazon.com/wellarchitected/latest/framework/welcome.html) white papers: Reliability + Performance pillars
- Practice questions: EC2, VPC, RDS, S3, Auto Scaling, ALB

**Week 10:**
- Read Well-Architected: Security + Cost Optimization pillars
- Practice questions: IAM, KMS, CloudTrail, GuardDuty, Cost Explorer

**Week 11:**
- Full practice exam (65 questions, timed)
- Review wrong answers, re-read relevant docs
- Schedule and sit the exam

### Top Practice Question Sources

| Resource | Cost | Notes |
|----------|------|-------|
| [AWS Skill Builder](https://skillbuilder.aws) | Free (some paid) | Official AWS practice questions |
| [Tutorials Dojo](https://tutorialsdojo.com) | ~$15 | Best third-party practice exams |
| [Jon Bonso Udemy](https://www.udemy.com/course/aws-certified-solutions-architect-associate-amazon-practice-exams/) | ~$15 | 6 full practice exams |
| [Stephane Maarek Udemy](https://www.udemy.com/course/aws-certified-solutions-architect-associate-saa-c03/) | ~$15 | Best video course |

### Key Topics — Common Exam Traps

**RDS Multi-AZ vs. Read Replicas:**
- Multi-AZ = failover (HA) — synchronous replication, same region
- Read Replicas = performance (scale reads) — asynchronous, can be cross-region
- Multi-AZ does NOT improve read performance

**S3 storage classes:**
- Standard → Infrequent Access → Glacier Instant Retrieval → Glacier Flexible → Deep Archive
- Know the minimum storage duration and retrieval time for each

**NAT Gateway vs. NAT Instance:**
- Exam still tests this: NAT Gateway is managed (prefer it), NAT Instance is EC2 (you manage)
- NAT Gateway does not support security groups; NACLs apply at subnet level

**ECS vs. EKS:**
- Exam: ECS is simpler AWS-native; EKS for Kubernetes-native workloads
- Fargate = serverless containers (no EC2 to manage)

**SQS vs. SNS vs. EventBridge:**
- SQS = queue (pull, decoupling, retry)
- SNS = pub/sub (push, fan-out to multiple subscribers)
- EventBridge = event bus (rule-based routing, SaaS integrations)

**CloudFront:**
- Not just for static assets — can proxy dynamic APIs too
- Origin failover: primary + secondary origin
- Signed URLs vs. Signed Cookies: URLs for individual files, Cookies for multiple files

---

## DOP-C02 — DevOps Engineer Professional

**Target date:** 3 months after SAA-C03  
**Prerequisite:** SAA-C03 (required) or SOA-C02

### Domain Breakdown

| Domain | Weight |
|--------|--------|
| SDLC Automation | 22% |
| Configuration Management & IaC | 17% |
| Resilient Cloud Solutions | 15% |
| Monitoring & Logging | 15% |
| Incident & Event Response | 14% |
| Security & Compliance | 17% |

### Study Resources

- [Stephane Maarek DOP-C02 Udemy](https://www.udemy.com/course/aws-certified-devops-engineer-professional-hands-on/) — best video course
- [Tutorials Dojo DOP practice exams](https://tutorialsdojo.com/courses/aws-certified-devops-engineer-professional-practice-exams/)
- Work through this entire upskilling program — most content maps directly to exam domains

---

## Tracking Progress

| Engineer | SAA-C03 Target | SAA-C03 Achieved | DOP-C02 Target | DOP-C02 Achieved |
|----------|---------------|-----------------|----------------|-----------------|
| (name) | | | | |
| (name) | | | | |
| (name) | | | | |

## AWS Skill Builder Subscription

Sign up for [AWS Skill Builder](https://skillbuilder.aws) — free tier includes:
- Digital training courses
- AWS Cloud Quest (gamified learning)
- Exam Prep Official Practice Question Sets

Individual subscription ($29/month) adds:
- Full-length official practice exams
- Labs with real AWS environments
- Enhanced courses with hands-on labs

The team lead should evaluate whether individual subscriptions (vs. a team plan) makes sense based on headcount.
