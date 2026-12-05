terraform {
  required_version = ">= 1.6.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

variable "name_prefix" {
  description = "Unique prefix for this independent demo VPC"
  type        = string
  default     = "dh-tf-demo"
}

variable "aws_region" {
  description = "AWS region for the demo"
  type        = string
  default     = "eu-west-2"
}

variable "vpc_cidr" {
  description = "IPv4 CIDR; must be a /16 for this /20 subnet layout"
  type        = string
  default     = "10.100.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.vpc_cidr)) && endswith(var.vpc_cidr, "/16")
    error_message = "Provide a valid IPv4 /16 CIDR block."
  }
}

variable "availability_zones" {
  description = "Two distinct available AZs in the selected region"
  type        = list(string)
  default     = ["eu-west-2a", "eu-west-2b"]
  validation {
    condition     = length(var.availability_zones) == 2 && length(distinct(var.availability_zones)) == 2
    error_message = "Specify exactly two distinct Availability Zones."
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "digital-health"
      Environment = "demo"
      ManagedBy   = "Terraform"
      Purpose     = "AWS-Training"
    }
  }
}

# Each /16 is split into sixteen /20 blocks. Allocate the first six.
locals {
  subnets = {
    public-2a = { tier = "public", az = 0, number = 0 }
    public-2b = { tier = "public", az = 1, number = 1 }
    app-2a    = { tier = "app", az = 0, number = 2 }
    app-2b    = { tier = "app", az = 1, number = 3 }
    db-2a     = { tier = "db", az = 0, number = 4 }
    db-2b     = { tier = "db", az = 1, number = 5 }
  }
}

# AWS automatically creates a separate main route table, default ACL and SG.
# Leave the main route table local-only and explicitly associate every subnet.
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  instance_tenancy     = "default"

  tags = {
    Name = "${var.name_prefix}-vpc"
  }
}

resource "aws_subnet" "main" {
  for_each = local.subnets

  vpc_id                  = aws_vpc.main.id
  availability_zone       = var.availability_zones[each.value.az]
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, each.value.number)
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-${each.value.tier}-${var.availability_zones[each.value.az]}"
    Tier = each.value.tier
  }
}

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.name_prefix}-igw"
  }
}

resource "aws_route_table" "tier" {
  for_each = toset(["public", "app", "db"])

  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.name_prefix}-${each.key}-rt"
  }
}

# Only the public route table has an internet route.
resource "aws_route" "public_internet" {
  route_table_id         = aws_route_table.tier["public"].id
  destination_cidr_block = "0.0.0.0/0"
  gateway_id             = aws_internet_gateway.main.id
}

resource "aws_route_table_association" "main" {
  for_each = local.subnets

  subnet_id      = aws_subnet.main[each.key].id
  route_table_id = aws_route_table.tier[each.value.tier].id
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "vpc_cidr" {
  value = aws_vpc.main.cidr_block
}

output "main_route_table_id" {
  value = aws_vpc.main.main_route_table_id
}

output "subnets" {
  value = {
    for key, subnet in aws_subnet.main : key => {
      id   = subnet.id
      cidr = subnet.cidr_block
      az   = subnet.availability_zone
    }
  }
}

output "route_table_ids" {
  value = { for key, rt in aws_route_table.tier : key => rt.id }
}

output "internet_gateway_id" {
  value = aws_internet_gateway.main.id
}
