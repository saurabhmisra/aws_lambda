#!/usr/bin/env bash
# Build a Lambda Layer containing scikit-learn (+ joblib + numpy + scipy),
# publish it, attach it to the function, and point MODEL_KEY at model.joblib.
# Run from CloudShell. Requires the function to already exist (deploy.sh first).

set -euo pipefail

REGION="us-west-2"
FUNCTION_NAME="tiny-model-fn"
LAYER_NAME="sklearn-layer"
PY_MAJOR_MINOR="3.12"

# Reuse the same bucket the model lives in to stage the layer zip.
BUCKET=$(aws lambda get-function-configuration \
  --function-name "${FUNCTION_NAME}" --region "${REGION}" \
  --query 'Environment.Variables.MODEL_BUCKET' --output text)
echo "Using bucket: ${BUCKET}"

# ---- 1. Install Lambda-compatible wheels into ./layer_build/python ---------
# Lambda Python 3.12 runs on Amazon Linux 2023 (manylinux2014_x86_64 wheels).
# Force that platform + version so wheels match the runtime, even if CloudShell
# is running a different Python or arch under the hood.
rm -rf layer_build layer.zip
mkdir -p layer_build/python

pip install \
  --platform manylinux2014_x86_64 \
  --target layer_build/python \
  --implementation cp \
  --python-version "${PY_MAJOR_MINOR}" \
  --only-binary=:all: \
  --upgrade \
  scikit-learn joblib

# Strip junk that bloats the layer
find layer_build/python -type d -name "__pycache__" -exec rm -rf {} + 2>/dev/null || true
find layer_build/python -type f \( -name "*.pyc" -o -name "*.pyo" \) -delete 2>/dev/null || true

# ---- 2. Zip ----------------------------------------------------------------
( cd layer_build && zip -r ../layer.zip python -q )
echo "Layer zip size: $(du -sh layer.zip | cut -f1)"

# ---- 3. Stage to S3 (publish-layer-version with --zip-file maxes at 50MB) --
aws s3 cp layer.zip "s3://${BUCKET}/layer.zip"

LAYER_ARN=$(aws lambda publish-layer-version \
  --layer-name "${LAYER_NAME}" \
  --compatible-runtimes "python${PY_MAJOR_MINOR}" \
  --content "S3Bucket=${BUCKET},S3Key=layer.zip" \
  --region "${REGION}" \
  --query 'LayerVersionArn' --output text)
echo "Published layer: ${LAYER_ARN}"

# ---- 4. Attach to the function + point MODEL_KEY at the new artifact -------
aws lambda update-function-configuration \
  --function-name "${FUNCTION_NAME}" \
  --layers "${LAYER_ARN}" \
  --environment "Variables={MODEL_BUCKET=${BUCKET},MODEL_KEY=model.joblib}" \
  --region "${REGION}" \
  --query '[FunctionName,Layers[0].Arn,Environment.Variables.MODEL_KEY]' --output table

aws lambda wait function-updated --function-name "${FUNCTION_NAME}" --region "${REGION}"
echo "Done."