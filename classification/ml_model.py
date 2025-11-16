from __future__ import annotations

from dataclasses import dataclass
from typing import List, Tuple

import numpy as np
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import Pipeline


@dataclass
class HybridClassifier:
    tfidf_lr: Pipeline
    labels_: List[str]

    @classmethod
    def train(cls, texts: List[str], labels: List[str]) -> "HybridClassifier":
        pipe = Pipeline(
            steps=[
                ("tfidf", TfidfVectorizer(ngram_range=(1, 2), max_features=5000)),
                ("clf", LogisticRegression(max_iter=1000, n_jobs=-1)),
            ]
        )
        pipe.fit(texts, labels)
        return cls(tfidf_lr=pipe, labels_=list(sorted(set(labels))))

    def predict_with_confidence(self, text: str) -> Tuple[str, float]:
        proba = self.tfidf_lr.predict_proba([text])[0]
        idx = int(np.argmax(proba))
        label = self.tfidf_lr.classes_[idx]
        confidence = float(proba[idx])
        return label, confidence
