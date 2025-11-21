# Automated Fault Tracing for CI Pipelines

FastAPI service that ingests continuous-integration (CI) logs, normalizes noise, classifies failures, summarizes the root cause, and ranks the most likely culprit commits. The project ships with both deterministic rule-based classification and an optional TF–IDF + Logistic Regression model, plus demonstration scripts you can run live in a viva/exam setting.

---

## Table of Contents
1. [Why This Project Exists](#why-this-project-exists)
2. [Architecture Overview](#architecture-overview)
3. [Key Features](#key-features)
4. [Project Structure](#project-structure)
5. [Getting Started](#getting-started)
6. [Running the API](#running-the-api)
7. [Demo Playbooks](#demo-playbooks)
8. [API Reference](#api-reference)
9. [Machine Learning Workflow](#machine-learning-workflow)
10. [Testing & Quality](#testing--quality)
11. [Troubleshooting](#troubleshooting)
12. [License](#license)

---

## Why This Project Exists
Modern CI pipelines generate massive, noisy logs. Manually triaging failures slows down engineers and increases MTTR. This tool focuses on **automated fault tracing** by combining:
- Lightweight normalization to isolate signal from log noise.
- Deterministic rules built from a YAML taxonomy (great for known patterns).
- Optional ML classifier to handle previously unseen failures.
- Commit attribution that highlights which change is most likely responsible.
- Markdown reporting so the insights can be pasted directly into tickets or chat.

---

## Architecture Overview
End-to-end flow when you call `POST /ingest`:
1. **Normalization (`normalization/normalizer.py`)** – Splits raw logs into structured events.
2. **Rules Classification (`classification/rules.py`)** – Loads `taxonomy.yaml`, runs regex patterns, and produces label + confidence + matched snippets.
3. **Summarization (`summarization/summarizer.py`)** – Extracts exception names, failing tests, and primary stack files.
4. **Optional ML (`classification/ml_model.py`)** – When `ENABLE_ML=1`, uses a TF–IDF + Logistic Regression pipeline for probabilistic labels.
5. **Attribution (`attribution/commit_attributor.py`)** – Scores the provided commits against the summary context.
6. **Reporting (`reporting/reporter.py`)** – Emits a Markdown report that combines label, summary, attribution, and supporting snippets.
7. **Storage** – The response is saved in-memory under `BUILDS[build_id]` for later retrieval.

---

## Key Features
- ✅ **FastAPI** service exposing REST endpoints for health, taxonomy, ingestion, report download, and optional ML training.
- ✅ **Rule-driven taxonomy** (`taxonomy.yaml`) that is easy to edit and extend.
- ✅ **Optional ML classifier** (TF–IDF + Logistic Regression) trained via `/train`.
- ✅ **Commit attribution** scoring to pinpoint the most suspicious change.
- ✅ **Markdown reports** ready to copy into Jira/Slack/MS Teams.
- ✅ **PowerShell demo scripts**: `demo.ps1`, `demo_ml.ps1`, `full_demo.ps1` for viva-ready walkthroughs.

---

## Project Structure
```
├── main.py                     # FastAPI app + endpoints
├── taxonomy.yaml               # Rule taxonomy
├── demo.ps1                    # Rules + attribution demo (manual server)
├── demo_ml.ps1                 # ML-enabled demo (manual server)
├── full_demo.ps1               # Orchestrated end-to-end demo
├── DEMO.md                     # Detailed demo instructions
├── requirements.txt            # Base dependencies
├── requirements-ml.txt         # ML extras (scikit-learn, numpy)
├── attribution/
│   └── commit_attributor.py    # Commit scoring logic
├── classification/
│   ├── rules.py                # Rule engine backed by taxonomy
│   └── ml_model.py             # TF–IDF + Logistic Regression classifier
├── models/
│   └── pydantic_models.py      # Request/response schemas
├── normalization/
│   └── normalizer.py           # Log normalization utilities
├── summarization/
│   └── summarizer.py           # Exception + stack summarization
├── reporting/
│   └── reporter.py             # Markdown report builder
└── tests (sample stubs)        # `test_api.py`, `test_ingest.py`
```

---

## Getting Started
### 1. Prerequisites
- Python 3.10+
- PowerShell 5+ (scripts use PS syntax)
- Git (if you plan to push changes)

### 2. Create Virtual Environment & Install Dependencies
```powershell
cd "C:\\Users\\shray\\Downloads\\enhanced"
python -m venv .\\venv
.\\venv\\Scripts\\pip.exe install --upgrade pip
.\\venv\\Scripts\\pip.exe install -r requirements.txt
```
Optional ML dependencies:
```powershell
.\\venv\\Scripts\\pip.exe install -r requirements-ml.txt
```

---

## Running the API
### Basic server (rules-only)
```powershell
.\\venv\\Scripts\\python.exe -m uvicorn main:app --reload
```
Browse to <http://127.0.0.1:8000/docs> for Swagger UI.

### Enable ML mode
```powershell
$env:ENABLE_ML = "1"
.\\venv\\Scripts\\python.exe -m uvicorn main:app --reload
```
With ML enabled you can call `/train` and get ML labels alongside rule results.

---

## Demo Playbooks
The repo includes multiple PowerShell scripts and a dedicated `DEMO.md` for viva-ready walkthroughs.

### Option A – Manual (two terminals)
1. Terminal #1: start server (with or without `ENABLE_ML`).
2. Terminal #2:
	 ```powershell
	 .\\demo.ps1      # Health, taxonomy, ingest, report, attribution
	 .\\demo_ml.ps1   # Train + ML inference (requires ENABLE_ML=1)
	 ```

### Option B – One-shot orchestrated
```powershell
# Rules + attribution only
.\\full_demo.ps1

# Include ML phase (installs ML deps if missing, restarts server with ENABLE_ML=1)
.\\full_demo.ps1 -WithML
```
What the orchestrated script shows:
1. Starts FastAPI via uvicorn.
2. Calls `/health`, `/features`, `/taxonomy`.
3. Ingests a sample log with commits so attribution prints a top suspect.
4. Fetches the stored build + markdown report preview.
5. (With `-WithML`) ensures ML deps, restarts server with ML, trains a tiny model, and ingests a log that avoids rule matches so you can prove the ML label is used.

See [`DEMO.md`](DEMO.md) for screenshots, expected outputs, and talking points.

---

## API Reference
| Endpoint | Method | Description |
|----------|--------|-------------|
| `/health` | GET | Returns `{ "status": "ok", "ml_enabled": bool }`. |
| `/taxonomy` | GET | Raw YAML taxonomy (useful to show rules to stakeholders). |
| `/features` | GET | Indicates which subsystems are active (`rules`, `ml`, `attribution`, etc.). |
| `/train` | POST | `List[TrainingSample]` → trains the TF–IDF + LR classifier (requires `ENABLE_ML=1`). |
| `/ingest` | POST | Core pipeline: normalize log, classify (rules + ML), summarize, attribute, produce markdown report. |
| `/build/{build_id}` | GET | Retrieve stored analysis for a build id. |
| `/build/{build_id}/report.md` | GET | Download markdown report (easy to paste into tickets). |

### Sample `/ingest` request
```json
{
	"build_id": "build-123",
	"log": "AssertionError: expected 1 == 2\ntraceback info...",
	"metadata": {
		"job_name": "demo-ci",
		"platform": "windows",
		"language": "python",
		"build_tool": "uvicorn"
	},
	"commits": [
		{
			"sha": "c0ffee01",
			"author": "alice",
			"message": "fix test_demo_case failing on file.py",
			"changed_files": ["file.py", "tests/test_demo.py"],
			"lines_changed": 120,
			"is_dependency_change": false,
			"is_config_change": false,
			"build_index": 0
		}
	]
}
```
Response fields include `label`, `confidence_rule`, `confidence_ml`, `summary`, `attribution[]`, `rule_snippets[]`, and `report_markdown`.

---

## Machine Learning Workflow
1. **Install ML requirements** – `pip install -r requirements-ml.txt`.
2. **Start server with ML** – set `ENABLE_ML=1` before running uvicorn.
3. **Train** – call `/train` with labeled text samples (see `demo_ml.ps1`).
4. **Ingest** – future `/ingest` calls will include `confidence_ml` and can fall back to ML labels if rules return `None`.
5. **Demo** – `demo_ml.ps1` handles training + inference and prints out the ML-driven label for viva demonstrations.

---

## Testing & Quality
- Placeholder test files (`test_api.py`, `test_ingest.py`) are included so you can add `pytest` suites.
- Suggested commands:
	```powershell
	.\\venv\\Scripts\\pip.exe install pytest
	.\\venv\\Scripts\\pytest
	```
- Linting (optional): `pip install ruff` or `pip install black` and run against the `*.py` modules.

---

## Troubleshooting
| Issue | Fix |
|-------|-----|
| `ModuleNotFoundError` when running demos | Ensure you activated the virtual environment and installed `requirements.txt` (and `requirements-ml.txt` if running ML demos). |
| `/train` endpoint returns 400 “ML disabled” | Start uvicorn with `ENABLE_ML=1`. |
| Demo script says “Cannot reach API” | Run `.\\full_demo.ps1` first or manually start uvicorn in another window. |
| `git push` fails with “publickey” | Add your SSH public key to GitHub (`ssh-keygen -t ed25519`). |
| Markdown report lacks attribution | Provide at least one commit in the `/ingest` payload. |

---

## License
Distributed under the terms of the [MIT License](LICENSE).
