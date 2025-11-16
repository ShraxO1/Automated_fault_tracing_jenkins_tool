import os
from typing import Dict

from fastapi import FastAPI, HTTPException
from fastapi.responses import PlainTextResponse
from models.pydantic_models import IngestRequest, TrainingSample
from normalization.normalizer import normalize_log, NormalizedLog
from classification.rules import classify_by_rules, load_taxonomy
from summarization.summarizer import summarize
from attribution.commit_attributor import CommitAttributor, Commit, AttributionInput
from reporting.reporter import to_markdown
try:
    from classification.ml_model import HybridClassifier  # optional
except Exception:  # pragma: no cover - ml is optional
    HybridClassifier = None  # type: ignore

app = FastAPI(title="Automated Fault Tracing")

# in-memory store for builds
BUILDS: Dict[str, dict] = {}
hybrid_model = None
ML_ENABLED = bool(int(os.getenv("ENABLE_ML", "0")))


@app.get("/health")
def health():
    return {"status": "ok", "ml_enabled": ML_ENABLED}


@app.get("/taxonomy", response_class=PlainTextResponse)
def get_taxonomy():
    # return raw YAML content as text
    path = os.path.join(os.path.dirname(__file__), "taxonomy.yaml")
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


@app.get("/features")
def features():
    return {
        "rules": "active",
        "ml": "active" if (ML_ENABLED and hybrid_model is not None) else "available",
        "reporting_pdf": "deferred",
        "attribution": "active",
    }


@app.post("/train")
def train_model(samples: list[TrainingSample]):
    global hybrid_model
    if not ML_ENABLED:
        raise HTTPException(status_code=400, detail="ML disabled. Set ENABLE_ML=1 to enable training.")

    if HybridClassifier is None:
        raise HTTPException(status_code=500, detail="ML stack not available in this environment.")

    texts = [s.text for s in samples]
    labels = [s.label for s in samples]
    hybrid_model = HybridClassifier.train(texts, labels)
    return {"status": "ok", "num_samples": len(samples)}


def _run_rules(log: NormalizedLog, raw_text: str):
    label, conf_rule, snippets = classify_by_rules(log)
    return {"label": label, "confidence_rule": conf_rule, "rule_snippets": snippets}


def _run_ml(raw_text: str):
    if not (ML_ENABLED and hybrid_model is not None):
        return {"label_ml": None, "confidence_ml": None}
    label_ml, conf_ml = hybrid_model.predict_with_confidence(raw_text)
    return {"label_ml": label_ml, "confidence_ml": conf_ml}


def _run_attribution(req: IngestRequest, summary: dict):
    if not req.commits:
        return []

    commits = [
        Commit(
            sha=c.sha,
            author=c.author,
            message=c.message,
            changed_files=c.changed_files,
            lines_changed=c.lines_changed,
            is_dependency_change=c.is_dependency_change,
            is_config_change=c.is_config_change,
            build_index=c.build_index,
        )
        for c in req.commits
    ]

    ctx = AttributionInput(
        stack_files=summary.get("stack_files", []),
        test_names=[t for t in ([summary.get("test_name")] if summary.get("test_name") else [])],
        failing_module=summary.get("primary_file"),
        author_history={},
    )
    attributor = CommitAttributor()
    return attributor.score_commits(commits, ctx)


@app.post("/ingest")
def ingest(req: IngestRequest):
    raw_text = req.log
    log = normalize_log(raw_text)

    # rules
    rules_result = _run_rules(log, raw_text)

    # summarization
    summ = summarize(log)

    # ml (optional)
    ml_result = _run_ml(raw_text)
    label_final = rules_result["label"] or ml_result.get("label_ml")
    confidence_ml = ml_result.get("confidence_ml")

    # attribution
    attribution = _run_attribution(req, summ)

    # markdown report preview
    report_md = to_markdown(
        req.build_id,
        {
            "label": label_final,
            "confidence_rule": rules_result["confidence_rule"],
            "confidence_ml": confidence_ml,
            "summary": summ,
            "attribution": attribution if attribution else [{"sha": "n/a", "score": 0}],
            "rule_snippets": rules_result["rule_snippets"],
        },
    )

    payload = {
        "build_id": req.build_id,
        "metadata": req.metadata,
        "label": label_final,
        "confidence_rule": rules_result["confidence_rule"],
        "confidence_ml": confidence_ml,
        "summary": summ,
        "attribution": attribution,
        "rule_snippets": rules_result["rule_snippets"],
        "report_markdown": report_md,
    }

    BUILDS[req.build_id] = payload
    return payload


@app.get("/build/{build_id}")
def get_build(build_id: str):
    if build_id not in BUILDS:
        raise HTTPException(status_code=404, detail="build not found")
    return BUILDS[build_id]


@app.get("/build/{build_id}/report.md", response_class=PlainTextResponse)
def get_build_report_md(build_id: str):
    if build_id not in BUILDS:
        raise HTTPException(status_code=404, detail="build not found")
    return BUILDS[build_id]["report_markdown"]
