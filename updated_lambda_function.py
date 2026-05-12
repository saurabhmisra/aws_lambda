"""
Tiny Lambda that loads a "model" (JSON config) from S3 and returns a prediction.

Accepts both invocation styles:
  - Direct invoke / console test:  {"x": 3}
  - API Gateway HTTP API (GET):    ?x=3                       (query string)
  - API Gateway HTTP API (POST):   {"x": 3} as JSON body

No external dependencies — boto3 is preinstalled in the Lambda runtime.

Environment variables (set on the Lambda):
    MODEL_BUCKET   S3 bucket holding the model file (required)
    MODEL_KEY      S3 key for the model file (default: model.json)
"""

import json
import os

import boto3

s3 = boto3.client("s3")

BUCKET = os.environ["MODEL_BUCKET"]
KEY = os.environ.get("MODEL_KEY", "model.json")

# Module-level cache: persists across warm invocations of the same container,
# so we only hit S3 on a cold start.
_model_cache = None


def load_model():
    global _model_cache
    if _model_cache is None:
        obj = s3.get_object(Bucket=BUCKET, Key=KEY)
        _model_cache = json.loads(obj["Body"].read())
    return _model_cache


def extract_x(event):
    """Return x from any of: direct payload, query string, or JSON body."""
    if "x" in event:
        return event["x"]

    qs = event.get("queryStringParameters") or {}
    if "x" in qs:
        return qs["x"]

    body = event.get("body")
    if body:
        try:
            return json.loads(body).get("x", 0)
        except (json.JSONDecodeError, TypeError):
            return 0

    return 0


def lambda_handler(event, context):
    model = load_model()

    try:
        x = float(extract_x(event))
    except (TypeError, ValueError):
        return {
            "statusCode": 400,
            "headers": {"Content-Type": "application/json"},
            "body": json.dumps({"error": "x must be a number"}),
        }

    score = x * model["weight"] + model["bias"]
    label = "high" if score >= model["threshold"] else "low"

    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps({
            "input": x,
            "score": score,
            "label": label,
            "model_version": model.get("version", "unknown"),
        }),
    }