#!/usr/bin/env bash
# Deletes everything created by deploy-aws.sh (RDS is billed while it exists!).
set -uo pipefail
REGION="${REGION:-eu-north-1}"; PREFIX="${PREFIX:-fsda-products}"
export AWS_DEFAULT_REGION="$REGION" AWS_PAGER=""
RULE="$PREFIX-discount-every-5-min"; FN="$PREFIX-discount-scheduler"; ROLE="$PREFIX-discount-scheduler-role"

aws events remove-targets --rule "$RULE" --ids 1
aws events delete-rule --name "$RULE"
aws lambda delete-function --function-name "$FN"
aws iam detach-role-policy --role-name "$ROLE" --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole
aws iam delete-role --role-name "$ROLE"
aws rds delete-db-instance --db-instance-identifier "$PREFIX-db" --skip-final-snapshot --delete-automated-backups
aws rds wait db-instance-deleted --db-instance-identifier "$PREFIX-db"
aws rds delete-db-subnet-group --db-subnet-group-name "$PREFIX-subnets"
# Lambda ENIs can take a few minutes to be released; retry if the groups are still "in use"
for sg in "$PREFIX-rds-sg" "$PREFIX-lambda-sg"; do
  id=$(aws ec2 describe-security-groups --filters Name=group-name,Values="$sg" --query 'SecurityGroups[0].GroupId' --output text)
  [ "$id" != "None" ] && aws ec2 delete-security-group --group-id "$id"
done
