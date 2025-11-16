# Demo script for ML-enabled flow
# Prerequisites:
# 1) Install ML deps once: .\venv\Scripts\pip.exe install -r requirements-ml.txt
# 2) Start server in another window with ML enabled:
#    cd "C:\Users\shray\Downloads\enhanced"
#    $env:ENABLE_ML = "1"; .\venv\Scripts\python.exe -m uvicorn main:app --reload
# 3) Run this script from project root after server is up: .\demo_ml.ps1

$ErrorActionPreference = "Stop"

Write-Host "[1/5] Checking health (ML must be enabled)..." -ForegroundColor Cyan
$health = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health"
Write-Host "Health:" ($health | ConvertTo-Json -Depth 5)
if (-not $health.ml_enabled) {
    Write-Host "ERROR: ML is not enabled. In server window, set $env:ENABLE_ML=1 before starting uvicorn." -ForegroundColor Red
    throw "ML disabled"
}

Write-Host "[2/5] Training the ML classifier with tiny samples..." -ForegroundColor Cyan
$samples = @(
    @{ text = "flaky network timeout connecting to service"; label = "ML:NetworkTimeout" },
    @{ text = "dependency resolution failed in build step"; label = "ML:DependencyIssue" },
    @{ text = "null pointer dereference occurred at runtime"; label = "ML:RuntimeNullPointer" },
    @{ text = "cannot import module due to version mismatch"; label = "ML:ImportError" }
) | ConvertTo-Json -Depth 5

Invoke-RestMethod -Uri "http://127.0.0.1:8000/train" -Method Post -Body ([System.Text.Encoding]::UTF8.GetBytes($samples)) -ContentType "application/json; charset=utf-8" | Out-Null
Write-Host "Training done." -ForegroundColor Yellow

Write-Host "[3/5] Verifying features endpoint..." -ForegroundColor Cyan
$features = Invoke-RestMethod -Uri "http://127.0.0.1:8000/features"
Write-Host ($features | ConvertTo-Json -Depth 5)

Write-Host "[4/5] Ingesting a log that avoids rule matches to showcase ML label..." -ForegroundColor Cyan
# Avoid words like AssertionError / Connection timed out (rules). Use ML-like phrasing instead.
$ingestBody = @'
{
  "build_id": "build-ml-1",
  "log": "intermittent network reachability problem while contacting upstream service; retry exceeded; handshake stalled",
  "metadata": { "job_name": "demo-ci", "platform": "windows", "language": "python" },
  "commits": []
}
'@
$ingest = Invoke-RestMethod -Uri "http://127.0.0.1:8000/ingest" -Method Post -Body ([System.Text.Encoding]::UTF8.GetBytes($ingestBody)) -ContentType "application/json; charset=utf-8"

Write-Host "ML Ingest result:" -ForegroundColor Yellow
Write-Host ("Label: {0} | Rule conf: {1} | ML conf: {2}" -f $ingest.label, $ingest.confidence_rule, $ingest.confidence_ml)

Write-Host "[5/5] Markdown report preview (first 20 lines)..." -ForegroundColor Cyan
$report = Invoke-RestMethod -Uri "http://127.0.0.1:8000/build/build-ml-1/report.md"
($report -split "`n")[0..19] -join "`n" | Write-Host
