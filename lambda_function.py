"""
Lambda handler: loads a scikit-learn model from S3 and returns predictions.

Requires the sklearn-layer Lambda Layer attached (sklearn + joblib + numpy + scipy).
boto3 is in the Lambda runtime; everything else comes from the layer.

Accepts:
  - Direct invoke / console test:   {"x": 3}
  - API Gateway HTTP API (GET):     ?x=3
  - API Gateway HTTP API (POST):    {"x": 3} as JSON body

Env vars:
    MODEL_BUCKET   S3 bucket holding the model file (required)
    MODEL_KEY      S3 key (default: model.joblib)
"""

import io
import json
import os

import boto3
import joblib

s3 = boto3.client("s3")

BUCKET = os.environ["MODEL_BUCKET"]
KEY = os.environ.get("MODEL_KEY", "model.joblib")

_model_cache = None


def load_model():
    """Download the joblib model from S3 once per cold start."""
    global _model_cache
    if _model_cache is None:
        obj = s3.get_object(Bucket=BUCKET, Key=KEY)
        _model_cache = joblib.load(io.BytesIO(obj["Body"].read()))
    return _model_cache


def extract_x(event):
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

    # sklearn expects a 2-D feature matrix
    features = [[x]]
    proba = float(model.predict_proba(features)[0, 1])
    predicted = int(model.predict(features)[0])

    return {
        "statusCode": 200,
        "headers": {"Content-Type": "application/json"},
        "body": json.dumps({
            "input": x,
            "predicted_class": predicted,
            "probability_class_1": round(proba, 4),
        }),
    }
