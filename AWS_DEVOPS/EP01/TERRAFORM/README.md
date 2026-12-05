# BeyondCloudAI — VPC Terraform demo

Independent sandbox VPC in eu-west-2, 10.100.0.0/16, six /20 subnets, two AZs, three explicit tier route tables plus AWS-created main route table, one IGW and one public default route. No NAT or compute. DNS support and hostnames enabled. All subnet auto-public IPv4 assignment disabled.

## Run (Windows PowerShell)

Install Terraform and AWS CLI v2 if needed:

```powershell
winget install --id Hashicorp.Terraform -e
winget install --id Amazon.AWSCLI -e
```

Reopen PowerShell. Use your authorised temporary AWS credentials. If IAM Identity Center is already configured:

```powershell
aws configure sso --profile aws-training
aws sso login --profile aws-training
$env:AWS_PROFILE = "aws-training"
```

Verify the account and region privately. Do not show account IDs or credentials in recordings.

```powershell
aws sts get-caller-identity --region eu-west-2
terraform version
terraform init
terraform fmt
terraform validate
terraform plan -out=create.tfplan
terraform apply create.tfplan
terraform output
terraform plan
```

Expected initial plan: 18 to add, 0 to change, 0 to destroy. AWS creates the main route table, default SG and ACL implicitly. Four route tables will be visible in the demo VPC.

After recording, confirm the current workspace/state belongs only to the new demo VPC:

```powershell
terraform state list
terraform output -raw vpc_id
terraform plan -destroy -out=destroy.tfplan
terraform apply destroy.tfplan
```

Do not import or delete the original manually created VPC during this demo. Keep the state and lock file until cleanup is verified. Commit the provider lock file, but do not publish state, plans or credentials.

The code was reviewed against documentation, but was not deployed or validated by Terraform in the author's environment.
