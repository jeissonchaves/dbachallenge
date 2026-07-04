# =============================================================================
# Terraform Outputs
# Description: Output values exposing resource attributes after provisioning.
# =============================================================================

output "rds_endpoint" {
  value       = aws_db_instance.rds_postgres.endpoint
  description = "The database endpoint connection string (host:port)."
}

output "rds_address" {
  value       = aws_db_instance.rds_postgres.address
  description = "The database address DNS name."
}

output "rds_port" {
  value       = aws_db_instance.rds_postgres.port
  description = "The database listening port."
}

output "secrets_manager_secret_arn" {
  value       = aws_secretsmanager_secret.db_secret.arn
  description = "The ARN of the AWS Secrets Manager Secret containing the master credentials."
}

output "vpc_id" {
  value       = aws_vpc.dba_vpc.id
  description = "The ID of the provisioned VPC."
}
