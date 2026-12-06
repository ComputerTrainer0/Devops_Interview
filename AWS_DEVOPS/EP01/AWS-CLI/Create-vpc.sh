#!/usr/bin/env bash
set -euo pipefail

export AWS_PROFILE=aws-terraform
export AWS_DEFAULT_REGION=eu-west-2
export AWS_PAGER=""

PREFIX="demo1"
REGION="eu-west-2"
VPC_CIDR="10.100.0.0/16"

# Step 1 - Create the VPC
VPC_ID=$(aws ec2 create-vpc \
    --region "$REGION" \
    --cidr-block "$VPC_CIDR" \
    --instance-tenancy default \
    --tag-specifications \
    "ResourceType=vpc,Tags=[{Key=Name,Value=${PREFIX}-vpc},{Key=ManagedBy,Value=AWS-CLI},{Key=Environment,Value=demo},{Key=Project,Value=digital-health},{Key=Purpose,Value=AWS-Training}]" \
    --query 'Vpc.VpcId' \
    --output text)

echo "VPC ID: $VPC_ID"

aws ec2 wait vpc-available --vpc-ids "$VPC_ID"

# Step 2 - Enable DNS
aws ec2 modify-vpc-attribute \
    --vpc-id "$VPC_ID" \
    --enable-dns-support Value=true

aws ec2 modify-vpc-attribute \
    --vpc-id "$VPC_ID" \
    --enable-dns-hostnames Value=true

# Step 3 - Create six subnets
create_subnet() {
    aws ec2 create-subnet \
        --vpc-id "$VPC_ID" \
        --cidr-block "$1" \
        --availability-zone "$2" \
        --tag-specifications \
        "ResourceType=subnet,Tags=[{Key=Name,Value=${PREFIX}-${3}-${2}},{Key=Tier,Value=${3}},{Key=ManagedBy,Value=AWS-CLI}]" \
        --query 'Subnet.SubnetId' \
        --output text
}

PUBLIC_2A=$(create_subnet "10.100.0.0/20" "eu-west-2a" "public")
PUBLIC_2B=$(create_subnet "10.100.16.0/20" "eu-west-2b" "public")
APP_2A=$(create_subnet "10.100.32.0/20" "eu-west-2a" "app")
APP_2B=$(create_subnet "10.100.48.0/20" "eu-west-2b" "app")
DB_2A=$(create_subnet "10.100.64.0/20" "eu-west-2a" "db")
DB_2B=$(create_subnet "10.100.80.0/20" "eu-west-2b" "db")

aws ec2 wait subnet-available --subnet-ids \
    "$PUBLIC_2A" "$PUBLIC_2B" \
    "$APP_2A" "$APP_2B" \
    "$DB_2A" "$DB_2B"

echo "Public 2A: $PUBLIC_2A"
echo "Public 2B: $PUBLIC_2B"
echo "App 2A:    $APP_2A"
echo "App 2B:    $APP_2B"
echo "DB 2A:     $DB_2A"
echo "DB 2B:     $DB_2B"

for SUBNET_ID in \
    "$PUBLIC_2A" "$PUBLIC_2B" \
    "$APP_2A" "$APP_2B" \
    "$DB_2A" "$DB_2B"
do
    aws ec2 modify-subnet-attribute \
        --subnet-id "$SUBNET_ID" \
        --no-map-public-ip-on-launch
done

# Step 4 - Create and attach the Internet Gateway
IGW_ID=$(aws ec2 create-internet-gateway \
    --tag-specifications \
    "ResourceType=internet-gateway,Tags=[{Key=Name,Value=${PREFIX}-igw},{Key=ManagedBy,Value=AWS-CLI}]" \
    --query 'InternetGateway.InternetGatewayId' \
    --output text)

echo "Internet Gateway: $IGW_ID"

aws ec2 attach-internet-gateway \
    --internet-gateway-id "$IGW_ID" \
    --vpc-id "$VPC_ID"

# Step 5 - Create three route tables
create_route_table() {
    aws ec2 create-route-table \
        --vpc-id "$VPC_ID" \
        --tag-specifications \
        "ResourceType=route-table,Tags=[{Key=Name,Value=${PREFIX}-${1}-rt},{Key=ManagedBy,Value=AWS-CLI}]" \
        --query 'RouteTable.RouteTableId' \
        --output text
}

PUBLIC_RT=$(create_route_table "public")
APP_RT=$(create_route_table "app")
DB_RT=$(create_route_table "db")

echo "Public Route Table: $PUBLIC_RT"
echo "App Route Table:    $APP_RT"
echo "DB Route Table:     $DB_RT"

# Step 6 - Create the public internet route
aws ec2 create-route \
    --route-table-id "$PUBLIC_RT" \
    --destination-cidr-block 0.0.0.0/0 \
    --gateway-id "$IGW_ID"

# Step 7 - Associate the subnets with their route tables
aws ec2 associate-route-table \
    --subnet-id "$PUBLIC_2A" \
    --route-table-id "$PUBLIC_RT"

aws ec2 associate-route-table \
    --subnet-id "$PUBLIC_2B" \
    --route-table-id "$PUBLIC_RT"

aws ec2 associate-route-table \
    --subnet-id "$APP_2A" \
    --route-table-id "$APP_RT"

aws ec2 associate-route-table \
    --subnet-id "$APP_2B" \
    --route-table-id "$APP_RT"

aws ec2 associate-route-table \
    --subnet-id "$DB_2A" \
    --route-table-id "$DB_RT"

aws ec2 associate-route-table \
    --subnet-id "$DB_2B" \
    --route-table-id "$DB_RT"

echo "SUCCESS: CLI demo VPC created: $VPC_ID"
echo "Cleanup command: bash delete-vpc.sh $VPC_ID"
