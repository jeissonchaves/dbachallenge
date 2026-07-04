# =============================================================================
# Terraform Variables
# Description: Parameter definitions for provisioning the AWS RDS PostgreSQL
#              database instance and network requirements.
# =============================================================================

variable "aws_region" {
  type        = string
  description = "The target AWS Region for all resources."
  default     = "us-east-1"
}

variable "vpc_cidr" {
  type        = string
  description = "The CIDR block for the dedicated VPC."
  default     = "10.0.0.0/16"
}

variable "public_subnet_a_cidr" {
  type        = string
  description = "The CIDR block for public subnet A (AZ 1)."
  default     = "10.0.1.0/24"
}

variable "public_subnet_b_cidr" {
  type        = string
  description = "The CIDR block for public subnet B (AZ 2)."
  default     = "10.0.2.0/24"
}

variable "db_instance_class" {
  type        = string
  description = "The database instance class (size) to provision."
  default     = "db.t3.micro"
}

variable "db_allocated_storage" {
  type        = number
  description = "The allocated storage capacity in gigabytes."
  default     = 20
}

variable "db_engine_version" {
  type        = string
  description = "The database engine version for PostgreSQL."
  default     = "16"
}

variable "db_name" {
  type        = string
  description = "The name of the database to create inside the instance."
  default     = "ecommerce"
}

variable "db_username" {
  type        = string
  description = "The master database username."
  default     = "pgadmin"
}

variable "allowed_cidr_blocks" {
  type        = list(string)
  description = "List of CIDR blocks permitted to connect directly to the RDS instance."
  default     = ["0.0.0.0/0"] # Open for validation. In production, restrict to specific IPs/bastion.
}
