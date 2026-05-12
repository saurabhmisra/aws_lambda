#!/usr/bin/env bash
# Learning-focused Lambda deploy script.
# Read it top-to-bottom — every step is a single AWS CLI call you can run
# manually to see what's actually happening.

set -euo pipefail

# ---- 0. EDIT THESE ----------------------------------------------------------
REGION="us-west-2"
BUCKET="tiny-lambda-saurabh-misra-20260510"
FUNCTION_NAME="tiny-model-fn"
ROLE_NAME="tiny-model-fn-role"

# ---- 1. Create an S3 bucket and upload the "model" --------------------------
aws s3 mb "s3://${BUCKET}" --region "${REGION}"
aws s3 cp model.json "s3://${BUCKET}/model.json"

# ---- 2. Create an IAM role Lambda can assume --------------------------------
cat > trust-policy.json <<'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "Service": "lambda.amazonaws.com" },
    "Action": "sts:AssumeRole"
  }]
}
EOF

aws iam create-role \
  --role-name "${ROLE_NAME}" \
  --assume-role-policy-document file://trust-policy.json

# Basic CloudWatch Logs perms (so you can see print() output).
aws iam attach-role-policy \
  --role-name "${ROLE_NAME}" \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole

# Scoped read access to ONLY this bucket (least-privilege practice).
cat > s3-read-policy.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Action": ["s3:GetObject"],
    "Resource": "arn:aws:s3:::${BUCKET}/*"
  }]
}
EOF

aws iam put-role-policy \
  --role-name "${ROLE_NAME}" \
  --policy-name "ReadModelBucket" \
  --policy-document file://s3-read-policy.json

ROLE_ARN=$(aws iam get-role --role-name "${ROLE_NAME}" --query 'Role.Arn' --output text)
echo "Role ARN: ${ROLE_ARN}"

# IAM is eventually consistent. If you skip this sleep, create-function may
# fail with "The role defined for the function cannot be assumed by Lambda".
sleep 10

# ---- 3. Package the Lambda --------------------------------------------------
# No deps to bundle — boto3 is in the runtime — so the zip is just the .py file.
rm -f function.zip
zip function.zip lambda_function.py

# ---- 4. Create the function -------------------------------------------------
aws lambda create-function \
  --function-name "${FUNCTION_NAME}" \
  --runtime python3.12 \
  --role "${ROLE_ARN}" \
  --handler lambda_function.lambda_handler \
  --zip-file fileb://function.zip \
  --environment "Variables={MODEL_BUCKET=${BUCKET},MODEL_KEY=model.json}" \
  --region "${REGION}"

# ---- 5. Invoke it -----------------------------------------------------------
aws lambda invoke \
  --function-name "${FUNCTION_NAME}" \
  --payload '{"x": 3}' \
  --cli-binary-format raw-in-base64-out \
  --region "${REGION}" \
  response.json

echo "--- response.json ---"
cat response.json
echo