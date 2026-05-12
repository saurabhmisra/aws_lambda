"""
Train a tiny LogisticRegression on synthetic 1-D data and save as model.joblib.

In a real project this would be a notebook, a SageMaker job, or a script in your
training repo. Here it's just a placeholder so the artifact going to S3 is a
real sklearn estimator, not a hand-written JSON.

Run from CloudShell (or anywhere with Python 3 + pip):

    pip install --user scikit-learn joblib numpy
    python3 train_model.py
"""

import joblib
import numpy as np
from sklearn.linear_model import LogisticRegression

# Synthetic dataset: x ~ -2 is class 0, x ~ +2 is class 1
rng = np.random.default_rng(42)
X_low = rng.normal(loc=-2, scale=1, size=(50, 1))
X_high = rng.normal(loc=2, scale=1, size=(50, 1))
X = np.vstack([X_low, X_high])
y = np.array([0] * 50 + [1] * 50)

model = LogisticRegression()
model.fit(X, y)

joblib.dump(model, "model.joblib")

print(
    f"Saved model.joblib  "
    f"coef={model.coef_.ravel()[0]:.4f}  "
    f"intercept={model.intercept_[0]:.4f}  "
    f"train_acc={model.score(X, y):.3f}"
)