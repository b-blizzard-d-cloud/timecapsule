#!/usr/bin/env bash
# Удаляет ВСЁ, что создала практика. Tag Editor IAM-ресурсы не показывает, поэтому явно.
# Запуск: AWS_PROFILE=<профиль> bash scripts/teardown.sh
set -uo pipefail
export AWS_REGION=eu-central-1 AWS_DEFAULT_REGION=eu-central-1
ACCT=$(aws sts get-caller-identity --query Account --output text)
for R in ind-text-reader ind-text-denied; do
  P="arn:aws:iam::$ACCT:policy/${R}-policy"
  aws iam detach-role-policy --role-name "$R" --policy-arn "$P" 2>&1 | grep -v NoSuchEntity
  aws iam delete-role --role-name "$R" 2>&1 | grep -v NoSuchEntity
  aws iam delete-policy --policy-arn "$P" 2>&1 | grep -v NoSuchEntity
done
echo "-- проверка (ожидается пусто):"
aws iam list-roles --query 'Roles[?starts_with(RoleName,`ind-text`)].RoleName' --output text
aws iam list-policies --scope Local --query 'Policies[?starts_with(PolicyName,`ind-text`)].PolicyName' --output text
echo "ресурсов Rekognition, S3, Lambda и log groups практика не создаёт"
