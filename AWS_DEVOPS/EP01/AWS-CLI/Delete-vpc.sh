
#!/usr/bin/env bash

set -euo pipefail

export AWS_PROFILE=aws-terraform
export AWS_DEFAULT_REGION=eu-west-2
export AWS_PAGER=""

REGION="eu-west-2"
PREFIX="dh-cli-demo"

ec2() {
    aws ec2 --region "$REGION" "$@"
}

# Require the exact VPC ID as an argument.

VPC_ID="${1:?Usage: bash delete-vpc.sh vpc-ID}"

# Verify that this is our CLI demo VPC.

MATCH=$(ec2 describe-vpcs \
    --filters "Name=vpc-id,Values=$VPC_ID" \
              "Name=tag:Name,Values=${PREFIX}-vpc" \
              "Name=tag:ManagedBy,Values=AWS-CLI" \
    --query 'length(Vpcs)' \
    --output text)

if [[ "$MATCH" != "1" ]]; then
    echo "ERROR: This is not the AWS CLI demo VPC."
    exit 1
fi

# Stop if network interfaces exist.

ENIS=$(ec2 describe-network-interfaces \
    --filters "Name=vpc-id,Values=$VPC_ID" \
    --query 'length(NetworkInterfaces)' \
    --output text)

if [[ "$ENIS" != "0" ]]; then
    echo "ERROR: VPC contains network interfaces."
    echo "Inspect dependent workloads before deleting."
    exit 1
fi

echo "Selected VPC: $VPC_ID"

read -r -p "Type $VPC_ID to confirm deletion: " CONFIRM

if [[ "$CONFIRM" != "$VPC_ID" ]]; then
    echo "Deletion cancelled."
    exit 1
fi

# 1. Disassociate custom route tables.

echo "Disassociating route tables..."

ASSOCIATIONS=$(ec2 describe-route-tables \
    --filters "Name=vpc-id,Values=$VPC_ID" \
              "Name=tag:ManagedBy,Values=AWS-CLI" \
    --query 'RouteTables[].Associations[] | [?Main==`false`].RouteTableAssociationId' \
    --output text)

for ASSOC_ID in $ASSOCIATIONS
do
    ec2 disassociate-route-table \
        --association-id "$ASSOC_ID"
done

# 2. Delete the public internet route.

echo "Deleting public internet route..."

PUBLIC_RT=$(ec2 describe-route-tables \
    --filters "Name=vpc-id,Values=$VPC_ID" \
              "Name=tag:Name,Values=${PREFIX}-public-rt" \
    --query 'RouteTables[0].RouteTableId' \
    --output text)

if [[ -n "$PUBLIC_RT" && "$PUBLIC_RT" != "None" ]]; then

    ROUTE_COUNT=$(ec2 describe-route-tables \
        --route-table-ids "$PUBLIC_RT" \
        --query 'length(RouteTables[0].Routes[?DestinationCidrBlock==`0.0.0.0/0`])' \
        --output text)

    if [[ "$ROUTE_COUNT" != "0" ]]; then
        ec2 delete-route \
            --route-table-id "$PUBLIC_RT" \
            --destination-cidr-block 0.0.0.0/0
    fi
fi

# 3. Delete custom route tables.

echo "Deleting custom route tables..."

ROUTE_TABLES=$(ec2 describe-route-tables \
    --filters "Name=vpc-id,Values=$VPC_ID" \
              "Name=tag:ManagedBy,Values=AWS-CLI" \
    --query 'RouteTables[].RouteTableId' \
    --output text)

for RT_ID in $ROUTE_TABLES
do
    ec2 delete-route-table --route-table-id "$RT_ID"
done

# 4. Delete subnets.

echo "Deleting subnets..."

SUBNETS=$(ec2 describe-subnets \
    --filters "Name=vpc-id,Values=$VPC_ID" \
              "Name=tag:ManagedBy,Values=AWS-CLI" \
    --query 'Subnets[].SubnetId' \
    --output text)

for SUBNET_ID in $SUBNETS
do
    ec2 delete-subnet --subnet-id "$SUBNET_ID"
done

# 5. Detach and delete the Internet Gateway.

echo "Deleting Internet Gateway..."

GATEWAYS=$(ec2 describe-internet-gateways \
    --filters "Name=attachment.vpc-id,Values=$VPC_ID" \
              "Name=tag:ManagedBy,Values=AWS-CLI" \
    --query 'InternetGateways[].InternetGatewayId' \
    --output text)

for IGW_ID in $GATEWAYS
do
    ec2 detach-internet-gateway \
        --internet-gateway-id "$IGW_ID" \
        --vpc-id "$VPC_ID"

    ec2 delete-internet-gateway \
        --internet-gateway-id "$IGW_ID"
done

# 6. Delete VPC.

echo "Deleting VPC..."

ec2 delete-vpc --vpc-id "$VPC_ID"

echo "SUCCESS: CLI demo VPC deleted: $VPC_ID"
