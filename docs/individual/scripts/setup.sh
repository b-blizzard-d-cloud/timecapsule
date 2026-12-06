#!/usr/bin/env bash
# Создаёт IAM-ресурсы практики и после КАЖДОГО шага проверяет результат независимой командой.
# Запуск: AWS_PROFILE=<профиль> bash scripts/setup.sh   (регион eu-central-1)
set -euo pipefail
export AWS_REGION=eu-central-1 AWS_DEFAULT_REGION=eu-central-1
ACCT=$(aws sts get-caller-identity --query Account --output text)
TAGS='Key=Lab,Value=individual'
step() { printf '\n== %s\n' "$*"; }

step "1. Политика ind-text-reader-policy: только rekognition:DetectText"
aws iam create-policy --policy-name ind-text-reader-policy \
  --policy-document '{"Version":"2012-10-17","Statement":[{"Sid":"OnlyDetectText","Effect":"Allow","Action":"rekognition:DetectText","Resource":"*"}]}' \
  --tags $TAGS Key=Name,Value=ind-text-reader-policy --query 'Policy.PolicyName' --output text
echo "-- проверка: get-policy-version"
aws iam get-policy-version --policy-arn "arn:aws:iam::$ACCT:policy/ind-text-reader-policy" --version-id v1 \
  --query 'PolicyVersion.Document.Statement[0].[Effect,Action]' --output text

step "2. Политика ind-text-denied-policy: только rekognition:DetectLabels (для проверки отказа)"
aws iam create-policy --policy-name ind-text-denied-policy \
  --policy-document '{"Version":"2012-10-17","Statement":[{"Sid":"NoDetectText","Effect":"Allow","Action":"rekognition:DetectLabels","Resource":"*"}]}' \
  --tags $TAGS Key=Name,Value=ind-text-denied-policy --query 'Policy.PolicyName' --output text
aws iam get-policy-version --policy-arn "arn:aws:iam::$ACCT:policy/ind-text-denied-policy" --version-id v1 \
  --query 'PolicyVersion.Document.Statement[0].[Effect,Action]' --output text

TRUST=$(printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":"arn:aws:iam::%s:root"},"Action":"sts:AssumeRole"}]}' "$ACCT")
for R in ind-text-reader ind-text-denied; do
  step "3. Роль $R"
  aws iam create-role --role-name "$R" --assume-role-policy-document "$TRUST" \
    --description "Individual work: Rekognition DetectText practice" --max-session-duration 3600 \
    --tags $TAGS Key=Name,Value="$R" --query 'Role.RoleName' --output text
  aws iam attach-role-policy --role-name "$R" --policy-arn "arn:aws:iam::$ACCT:policy/${R}-policy"
  echo "-- проверка: list-attached-role-policies"
  aws iam list-attached-role-policies --role-name "$R" --query 'AttachedPolicies[].PolicyName' --output text
  echo "-- проверка: теги роли"
  aws iam list-role-tags --role-name "$R" --query 'Tags[].[Key,Value]' --output text
done
echo; echo "setup: готово"
