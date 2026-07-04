# =============================================================================
# Terraform Main Configuration
# Description: Provisions a VPC, public subnets, a security group, a custom
#              DB Parameter Group, AWS Secrets Manager credentials, and a
#              publicly accessible PostgreSQL 16 RDS instance.
# =============================================================================

terraform {
  required_version = ">= 1.7"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

# -----------------------------------------------------------------------------
# 1. Network Infrastructure
# -----------------------------------------------------------------------------

resource "aws_vpc" "dba_vpc" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "dba-challenge-vpc"
  }
}

resource "aws_internet_gateway" "dba_igw" {
  vpc_id = aws_vpc.dba_vpc.id

  tags = {
    Name = "dba-challenge-igw"
  }
}

# Fetch available Availability Zones in the region
data "aws_availability_zones" "available" {
  state = "available"
}

resource "aws_subnet" "public_subnet_a" {
  vpc_id            = aws_vpc.dba_vpc.id
  cidr_block        = var.public_subnet_a_cidr
  availability_zone = data.aws_availability_zones.available.names[0]
  map_public_ip_on_launch = true

  tags = {
    Name = "dba-public-subnet-a"
  }
}

resource "aws_subnet" "public_subnet_b" {
  vpc_id            = aws_vpc.dba_vpc.id
  cidr_block        = var.public_subnet_b_cidr
  availability_zone = data.aws_availability_zones.available.names[1]
  map_public_ip_on_launch = true

  tags = {
    Name = "dba-public-subnet-b"
  }
}

resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.dba_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.dba_igw.id
  }

  tags = {
    Name = "dba-public-rt"
  }
}

resource "aws_route_table_association" "rt_assoc_a" {
  subnet_id      = aws_subnet.public_subnet_a.id
  route_table_id = aws_route_table.public_rt.id
}

resource "aws_route_table_association" "rt_assoc_b" {
  subnet_id      = aws_subnet.public_subnet_b.id
  route_table_id = aws_route_table.public_rt.id
}

# -----------------------------------------------------------------------------
# 2. Database Network and Security Groups
# -----------------------------------------------------------------------------

resource "aws_db_subnet_group" "db_subnet_group" {
  name        = "dba-db-subnet-group"
  description = "DB Subnet Group containing public subnets in multiple AZs"
  subnet_ids  = [aws_subnet.public_subnet_a.id, aws_subnet.public_subnet_b.id]

  tags = {
    Name = "dba-db-subnet-group"
  }
}

resource "aws_security_group" "db_sg" {
  name        = "dba-db-sg"
  description = "Allows incoming PostgreSQL traffic on port 5432"
  vpc_id      = aws_vpc.dba_vpc.id

  ingress {
    description = "Allow incoming connection from allowed CIDR blocks"
    from_port   = 5432
    to_port     = 5432
    protocol    = "tcp"
    cidr_blocks = var.allowed_cidr_blocks
  }

  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "dba-db-security-group"
  }
}

# -----------------------------------------------------------------------------
# 3. Database Custom Parameter Group
# -----------------------------------------------------------------------------

resource "aws_db_parameter_group" "pg16_custom" {
  name   = "dba-pg16-custom-params"
  family = "postgres16"

  # Connection logs
  parameter {
    name  = "log_connections"
    value = "1"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  # Slow query log threshold (log queries taking longer than 1 second)
  parameter {
    name  = "log_min_duration_statement"
    value = "1000"
  }

  # Autovacuum logging
  parameter {
    name  = "log_autovacuum_min_duration"
    value = "0"
  }

  # Force SSL
  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }

  tags = {
    Name = "dba-postgres16-parameter-group"
  }
}

# -----------------------------------------------------------------------------
# 4. Credentials Management (AWS Secrets Manager)
# -----------------------------------------------------------------------------

resource "random_password" "master_password" {
  length           = 16
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

resource "aws_secretsmanager_secret" "db_secret" {
  name                    = "dba-challenge-rds-credentials"
  description             = "Master user credentials for the RDS PostgreSQL database"
  recovery_window_in_days = 0 # Forces immediate deletion upon terraform destroy

  tags = {
    Name = "dba-rds-credentials-secret"
  }
}

resource "aws_secretsmanager_secret_version" "db_secret_val" {
  secret_id = aws_secretsmanager_secret.db_secret.id
  secret_string = jsonencode({
    username             = var.db_username
    password             = random_password.master_password.result
    engine               = "postgres"
    port                 = 5432
    dbClusterIdentifier  = ""
    dbname               = var.db_name
  })
}

# -----------------------------------------------------------------------------
# 5. RDS DB Instance
# -----------------------------------------------------------------------------

resource "aws_db_instance" "rds_postgres" {
  identifier           = "dba-challenge-rds"
  allocated_storage     = var.db_allocated_storage
  max_allocated_storage = 100 # Habilitar Auto-scaling de almacenamiento
  storage_type         = "gp3"
  engine               = "postgres"
  engine_version       = var.db_engine_version
  instance_class       = var.db_instance_class
  
  db_name  = var.db_name
  username = var.db_username
  password = random_password.master_password.result

  db_subnet_group_name   = aws_db_subnet_group.db_subnet_group.name
  vpc_security_group_ids = [aws_security_group.db_sg.id]
  parameter_group_name   = aws_db_parameter_group.pg16_custom.name

  publicly_accessible = true # Enable direct access for evaluation
  skip_final_snapshot = true # Required to allow destroy without failures

  backup_retention_period = 7
  backup_window           = "03:00-04:00"
  maintenance_window      = "Sun:04:30-Sun:05:30"

  storage_encrypted = true

  tags = {
    Name        = "dba-challenge-rds-instance"
    Environment = "production"
  }
}
