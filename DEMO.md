# End-to-End Demo Guide

This guide shows how to demo the project end to end: rules classification, summarization, attribution, reporting, and optional ML training + inference.

## Prerequisites

```powershell
python -m venv .\venv
.\venv\Scripts\pip.exe install -r requirements.txt
```

For ML (optional):
```powershell
.\venv\Scripts\pip.exe install -r requirements-ml.txt
```

## Option A: Manual (two windows)

- Window 1 — start server:
```powershell
.\venv\Scripts\python.exe -m uvicorn main:app --reload
```
- Window 2 — run demos:
```powershell
.\demo.ps1      # Rules + attribution + report
.\demo_ml.ps1   # ML training + ML inference (server must run with ENABLE_ML=1)
```

To enable ML for the server in Window 1:
```powershell
$env:ENABLE_ML = "1"
.\venv\Scripts\python.exe -m uvicorn main:app --reload
```

## Option B: One-shot Orchestrated Script

Run the full demo script that starts/stops the server for you.

- Rules + attribution only:
```powershell
.\full_demo.ps1
```
- Include ML phase too:
```powershell
.\full_demo.ps1 -WithML
```

What it does:
- Starts API, verifies `/health`, prints `/features`, previews `/taxonomy`
- Ingests a sample log with commits to show attribution
- Retrieves stored build and report markdown
- (With `-WithML`) ensures ML deps, restarts with `ENABLE_ML=1`, trains tiny model, ingests ML-oriented log, shows ML label and report

## Endpoints

- `GET /health` — status + ML enabled flag
- `GET /taxonomy` — YAML taxonomy for rule classification
- `GET /features` — feature availability
- `POST /train` — train ML (requires `ENABLE_ML=1`)
- `POST /ingest` — full pipeline: normalize, classify (rules + ML), summarize, attribute, report
- `GET /build/{id}` — stored payload
- `GET /build/{id}/report.md` — markdown report
