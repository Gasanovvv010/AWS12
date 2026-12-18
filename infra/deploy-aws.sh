#!/usr/bin/env bash
# Creates: SQL Server (RDS), the discount-scheduler Lambda and an EventBridge rule (every 5 minutes).
# Run it in AWS CloudShell (or any shell with the AWS CLI logged in as an admin user).
#
#   DB_PASSWORD='Str0ng-Passw0rd!' ./infra/deploy-aws.sh path/to/discount-scheduler.zip
#
# Optional variables: REGION (eu-north-1), PREFIX (fsda-products), DB_USER (adminuser),
#                     DB_NAME (ProductsDb), MY_IP (your public IP, for connecting the API from your PC)
set -euo pipefail

ZIP="${1:?Usage: DB_PASSWORD=... $0 <discount-scheduler.zip>}"
REGION="${REGION:-eu-north-1}"
PREFIX="${PREFIX:-fsda-products}"
DB_USER="${DB_USER:-adminuser}"
DB_NAME="${DB_NAME:-ProductsDb}"
DB_PASSWORD="${DB_PASSWORD:?Set DB_PASSWORD (8+ chars, no / @ \" or spaces)}"
MY_IP="${MY_IP:-$(curl -s https://checkip.amazonaws.com | tr -d '[:space:]')}"
export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""

DB_ID="$PREFIX-db"
FN_NAME="$PREFIX-discount-scheduler"
ROLE_NAME="$PREFIX-discount-scheduler-role"
RULE_NAME="$PREFIX-discount-every-5-min"

echo "==> Default VPC and subnets"
VPC_ID=$(aws ec2 describe-vpcs --filters Name=isDefault,Values=true --query 'Vpcs[0].VpcId' --output text)
[ "$VPC_ID" != "None" ] || { echo "No default VPC in $REGION - create one or edit this script"; exit 1; }
SUBNETS=$(aws ec2 describe-subnets --filters Name=vpc-id,Values="$VPC_ID" --query 'Subnets[].SubnetId' --output text)
SUBNET_CSV=$(echo "$SUBNETS" | tr '\t' ',')

echo "==> Security groups"
LAMBDA_SG=$(aws ec2 create-security-group --group-name "$PREFIX-lambda-sg" \
  --description "discount scheduler lambda" --vpc-id "$VPC_ID" --query GroupId --output text)
RDS_SG=$(aws ec2 create-security-group --group-name "$PREFIX-rds-sg" \
  --description "products RDS SQL Server" --vpc-id "$VPC_ID" --query GroupId --output text)
# Lambda -> RDS
aws ec2 authorize-security-group-ingress --group-id "$RDS_SG" --protocol tcp --port 1433 --source-group "$LAMBDA_SG" >/dev/null
# your PC (API in development) -> RDS. For an API on EC2/Beanstalk add its security group the same way.
aws ec2 authorize-security-group-ingress --group-id "$RDS_SG" --protocol tcp --port 1433 --cidr "$MY_IP/32" >/dev/null

echo "==> RDS SQL Server Express ($DB_ID) - takes 10-20 minutes"
# shellcheck disable=SC2086
aws rds create-db-subnet-group --db-subnet-group-name "$PREFIX-subnets" \
  --db-subnet-group-description "products db subnets" --subnet-ids $SUBNETS >/dev/null
aws rds create-db-instance \
  --db-instance-identifier "$DB_ID" \
  --engine sqlserver-ex --license-model license-included \
  --db-instance-class db.t3.micro \
  --allocated-storage 20 --storage-type gp2 \
  --master-username "$DB_USER" --master-user-password "$DB_PASSWORD" \
  --vpc-security-group-ids "$RDS_SG" --db-subnet-group-name "$PREFIX-subnets" \
  --publicly-accessible --no-multi-az --backup-retention-period 1 >/dev/null
aws rds wait db-instance-available --db-instance-identifier "$DB_ID"
DB_HOST=$(aws rds describe-db-instances --db-instance-identifier "$DB_ID" \
  --query 'DBInstances[0].Endpoint.Address' --output text)

echo "==> IAM role for Lambda"
aws iam create-role --role-name "$ROLE_NAME" --assume-role-policy-document '{
  "Version":"2012-10-17",
  "Statement":[{"Effect":"Allow","Principal":{"Service":"lambda.amazonaws.com"},"Action":"sts:AssumeRole"}]}' >/dev/null
aws iam attach-role-policy --role-name "$ROLE_NAME" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole
ROLE_ARN=$(aws iam get-role --role-name "$ROLE_NAME" --query Role.Arn --output text)
sleep 15   # let IAM propagate

echo "==> Lambda $FN_NAME"
ENV_JSON=$(DB_HOST="$DB_HOST" DB_NAME="$DB_NAME" DB_USER="$DB_USER" DB_PASSWORD="$DB_PASSWORD" python3 - <<'PY'
import json, os
print(json.dumps({"Variables": {
    "DB_HOST": os.environ["DB_HOST"], "DB_PORT": "1433", "DB_NAME": os.environ["DB_NAME"],
    "DB_USER": os.environ["DB_USER"], "DB_PASSWORD": os.environ["DB_PASSWORD"],
    "DB_ENCRYPT": "true", "DB_TRUST_SERVER_CERTIFICATE": "true", "DISCOUNT_PERCENT": "30"}}))
PY
)
FN_ARN=$(aws lambda create-function --function-name "$FN_NAME" \
  --runtime nodejs20.x --handler src/index.handler --role "$ROLE_ARN" \
  --zip-file "fileb://$ZIP" --timeout 30 --memory-size 256 \
  --vpc-config "SubnetIds=$SUBNET_CSV,SecurityGroupIds=$LAMBDA_SG" \
  --environment "$ENV_JSON" --query FunctionArn --output text)
aws lambda wait function-active-v2 --function-name "$FN_NAME"

echo "==> EventBridge rule: every 5 minutes"
RULE_ARN=$(aws events put-rule --name "$RULE_NAME" --schedule-expression "rate(5 minutes)" \
  --state ENABLED --query RuleArn --output text)
aws lambda add-permission --function-name "$FN_NAME" --statement-id eventbridge-invoke \
  --action lambda:InvokeFunction --principal events.amazonaws.com --source-arn "$RULE_ARN" >/dev/null
aws events put-targets --rule "$RULE_NAME" --targets "Id=1,Arn=$FN_ARN" >/dev/null

cat <<DONE

Done.
RDS endpoint : $DB_HOST
API connection string (put it into the ConnectionStrings__DefaultConnection environment variable / user-secrets):

  Server=$DB_HOST,1433;Database=$DB_NAME;User Id=$DB_USER;Password=<DB_PASSWORD>;Encrypt=True;TrustServerCertificate=True

Start the API once: it creates the database '$DB_NAME' and the tables (EF migrations).
Until then the Lambda reports "Cannot open database" - that is expected.
DONE
