#!/usr/bin/env bash
# Add an API Gateway HTTP API trigger to the existing Lambda function so it
# can be reached over plain HTTPS with curl. Run AFTER deploy.sh.

set -euo pipefail

REGION="us-west-2"
FUNCTION_NAME="tiny-model-fn"
API_NAME="tiny-model-api"

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
FUNCTION_ARN="arn:aws:lambda:${REGION}:${ACCOUNT_ID}:function:${FUNCTION_NAME}"

# ---- 1. Create the HTTP API -------------------------------------------------
# Using --target is a shortcut that auto-creates:
#   - a Lambda proxy integration to FUNCTION_ARN
#   - a catch-all $default route
#   - a $default stage with auto-deploy enabled
API_ID=$(aws apigatewayv2 create-api \
  --name "${API_NAME}" \
  --protocol-type HTTP \
  --target "${FUNCTION_ARN}" \
  --region "${REGION}" \
  --query 'ApiId' --output text)

echo "API ID: ${API_ID}"

# ---- 2. Allow API Gateway to invoke the Lambda ------------------------------
aws lambda add-permission \
  --function-name "${FUNCTION_NAME}" \
  --statement-id "apigw-invoke-$(date +%s)" \
  --action lambda:InvokeFunction \
  --principal apigateway.amazonaws.com \
  --source-arn "arn:aws:execute-api:${REGION}:${ACCOUNT_ID}:${API_ID}/*/*" \
  --region "${REGION}" >/dev/null

# ---- 3. Show the endpoint ---------------------------------------------------
ENDPOINT="https://${API_ID}.execute-api.${REGION}.amazonaws.com"
echo
echo "Endpoint: ${ENDPOINT}"
echo
echo "Try it:"
echo "  curl '${ENDPOINT}?x=3'"
echo "  curl -X POST '${ENDPOINT}' -H 'Content-Type: application/json' -d '{\"x\": 7}'"