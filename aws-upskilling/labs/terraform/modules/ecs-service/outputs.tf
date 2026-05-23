output "service_name"          { value = aws_ecs_service.main.name }
output "task_definition_arn"   { value = aws_ecs_task_definition.main.arn }
output "security_group_id"     { value = aws_security_group.ecs.id }
