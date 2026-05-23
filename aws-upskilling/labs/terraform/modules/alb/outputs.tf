output "dns_name"         { value = aws_lb.main.dns_name }
output "arn"              { value = aws_lb.main.arn }
output "security_group_id" { value = aws_security_group.alb.id }
output "target_group_arn" { value = aws_lb_target_group.main.arn }
