# Tiny Lambda + S3: Deployment Learning Project

Goal: learn how to deploy an AWS Lambda end-to-end. The "model" is a JSON file in S3, which keeps dependencies to **zero** (boto3 is already in the Lambda runtime). Once the deploy mechanics click, you can swap the JSON for a real pickle, ONNX file, etc. without changing the deployment shape.

## Files

| File | Purpose |
|---|---|
| `lambda_function.py` | The handler. Loads `model.json` from S3 once per cold start, then runs a toy "prediction." |
| `model.json` | The "model" — `weight`, `bias`, `threshold`. |
| `deploy.sh` | One-time setup: bucket, IAM role, package, create function, test invoke. |
| `update.sh` | Quick re-deploy after editing `lambda_function.py`. |

## Prereqs

- An AWS account.
- AWS CLI v2 installed and configured (`aws configure`) with credentials that can create IAM roles, S3 buckets, and Lambda functions.
- `zip` available on your shell.

## Steps

1. Open `deploy.sh` and edit the four variables at the top (most importantly `BUCKET` — it must be globally unique across all of AWS).
2. Run it:
   ```bash
   chmod +x deploy.sh update.sh
   ./deploy.sh
   ```
3. You should see a `response.json` with something like:
   ```json
   {"statusCode": 200, "body": "{\"input\": 3.0, \"score\": 6.5, \"label\": \"high\", \"model_version\": \"v1\"}"}
   ```

## Iterate

- **Edit the code** (`lambda_function.py`) → run `./update.sh` → re-invoke.
- **Edit the model** (`model.json`) → re-upload to S3 and re-invoke. *No redeploy needed* — that's the whole point of keeping the model in S3:
  ```bash
  aws s3 cp model.json s3://YOUR-BUCKET/model.json
  aws lambda invoke --function-name tiny-model-fn --payload '{"x": 3}' \
    --cli-binary-format raw-in-base64-out response.json && cat response.json
  ```
  Note: the in-memory cache means a **warm** container will keep serving the old model until it's recycled. To force a refresh during testing, update the function's env var (e.g. bump a `MODEL_VERSION` var) — that triggers a new container.

## What you're actually learning here

- **IAM trust policy vs. permissions policy.** Lambda must be allowed to *assume* the role (trust), and the role must be allowed to *do things* (permissions: logs + S3 read).
- **Packaging.** A Python Lambda is just a zip with your handler at the path `lambda_function.lambda_handler` declared via `--handler`.
- **Config via env vars.** Bucket and key are passed in `--environment`, not hardcoded.
- **Cold-start caching.** The module-level `_model_cache` is the canonical pattern for "load once, reuse across warm invokes."
- **Separation of code and data.** Code ships in the zip; the model lives in S3. You can update either independently.

## Cleanup (when you're done)

```bash
aws lambda delete-function --function-name tiny-model-fn
aws iam delete-role-policy --role-name tiny-model-fn-role --policy-name ReadModelBucket
aws iam detach-role-policy --role-name tiny-model-fn-role \
  --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole
aws iam delete-role --role-name tiny-model-fn-role
aws s3 rm s3://YOUR-BUCKET --recursive
aws s3 rb s3://YOUR-BUCKET
```

## Where to go next (after this works)

- 2. Add an API Gateway HTTP API trigger so you can `curl` the function.
- 3. Swap `model.json` for a real artifact (pickle, joblib, ONNX). If deps get heavy (numpy, scikit-learn), reach for a **Lambda layer** or a **container image** Lambda — that's the next deployment shape to learn.
- 4. Add `--tracing-config Mode=Active` for X-Ray.
 
Note: Step 3 and 4 are implemented.
