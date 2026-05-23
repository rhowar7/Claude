variable "cluster_id"         { type = string }
variable "service_name"       { type = string }
variable "task_family"        { type = string }
variable "container_name"     { type = string }
variable "container_image"    { type = string }
variable "container_port"     { type = number }
variable "cpu"                { type = number; default = 256 }
variable "memory"             { type = number; default = 512 }
variable "desired_count"      { type = number; default = 2 }
variable "min_count"          { type = number; default = 2 }
variable "max_count"          { type = number; default = 10 }
variable "execution_role_arn" { type = string }
variable "task_role_arn"      { type = string }
variable "private_subnets"    { type = list(string) }
variable "alb_security_group" { type = string }
variable "target_group_arn"   { type = string }
variable "log_group_name"     { type = string }
variable "aws_region"         { type = string }
variable "environment_vars"   { type = map(string); default = {} }
