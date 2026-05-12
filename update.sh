#!/usr/bin/env bash
# Re-deploy after editing lambda_function.py — much faster than re-running
# the full deploy.sh. Use this once the function already exists.
 
set -euo pipefail
 
REGION="us-west-2"
FUNCTION_NAME="tiny-model-fn"
 
rm -f function.zip
zip function.zip lambda_function.py
 
aws lambda update-function-code \
  --function-name "${FUNCTION_NAME}" \
  --zip-file fileb://function.zip \
  --region "${REGION}"