Find and report wasteful AWS resources in the current account that are costing money without being used. Run each check using the Bash tool and produce a prioritised report.

Check for all of the following:

1. **Unattached EBS volumes** (status=available)
   ```
   aws ec2 describe-volumes --filters Name=status,Values=available \
     --query 'Volumes[*].{ID:VolumeId,GB:Size,Type:VolumeType,AZ:AvailabilityZone,Created:CreateTime}' \
     --output table
   ```

2. **Unused Elastic IPs** (not associated with any instance)
   ```
   aws ec2 describe-addresses \
     --query 'Addresses[?AssociationId==null].{IP:PublicIp,ID:AllocationId}' \
     --output table
   ```

3. **Stopped EC2 instances** (still incurring EBS and EIP charges)
   ```
   aws ec2 describe-instances \
     --filters Name=instance-state-name,Values=stopped \
     --query 'Reservations[*].Instances[*].{ID:InstanceId,Type:InstanceType,Name:Tags[?Key==`Name`]|[0].Value,Stopped:StateTransitionReason}' \
     --output table
   ```

4. **Old EBS snapshots** (older than 90 days, owned by this account)
   ```
   ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
   aws ec2 describe-snapshots --owner-ids $ACCOUNT \
     --query "Snapshots[?StartTime<'$(date -d '90 days ago' --iso-8601=date)'].{ID:SnapshotId,GB:VolumeSize,Date:StartTime}" \
     --output table
   ```

5. **Idle NAT Gateways** — list all NAT gateways and flag any with state=available that may not be needed
   ```
   aws ec2 describe-nat-gateways --filter Name=state,Values=available \
     --query 'NatGateways[*].{ID:NatGatewayId,VPC:VpcId,Subnet:SubnetId,State:State}' \
     --output table
   ```

6. **Load balancers with no targets** — ALBs/NLBs where all target groups have 0 healthy targets
   ```
   aws elbv2 describe-load-balancers \
     --query 'LoadBalancers[*].{Name:LoadBalancerName,ARN:LoadBalancerArn,State:State.Code}' \
     --output table
   ```

After running all checks, produce a report with:
- A summary table: resource type | count | estimated monthly cost
- For each finding, show the resource ID and a one-line remediation action
- Sort by estimated cost impact (highest first)
- End with a total estimated monthly savings if all findings are addressed

Use approximate AWS pricing (us-east-1): EBS gp3 $0.08/GB/month, EIP $0.005/hr (~$3.60/month), stopped EC2 EBS costs still apply, snapshots $0.05/GB/month, NAT Gateway $0.045/hr (~$32/month) + data processing.
