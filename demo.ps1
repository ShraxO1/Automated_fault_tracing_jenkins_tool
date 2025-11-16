# Simple demo script for viva
# Prerequisite: uvicorn server already running on http://127.0.0.1:8000
#   .\venv\Scripts\python.exe -m uvicorn main:app --reload

$ErrorActionPreference = "Stop"

Write-Host "[1/4] Checking health endpoint..." -ForegroundColor Cyan
try {
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health"
} catch {
    Write-Host "ERROR: Cannot reach API at http://127.0.0.1:8000" -ForegroundColor Red
    Write-Host "Make sure uvicorn is running in another window." -ForegroundColor Red
    throw
}
Write-Host "Health:" ($health | ConvertTo-Json -Depth 5)

Write-Host "[2/4] Fetching taxonomy..." -ForegroundColor Cyan
$taxonomy = Invoke-RestMethod -Uri "http://127.0.0.1:8000/taxonomy"
Write-Host "Taxonomy (first 10 lines):"
($taxonomy -split "`n")[0..9] -join "`n" | Write-Host

Write-Host "[3/4] Ingesting sample build..." -ForegroundColor Cyan
if (!(Test-Path ".\sample_ingest_results.json") -or ((Get-Item ".\sample_ingest_results.json").Length -eq 0)) {
    $logText = "ValueError: Demo failure`ntraceback line 1`nfile.py:123"
} else {
    $logText = Get-Content ".\sample_ingest_results.json" -Raw
}

$bodyObj = @{
    build_id = "build-123"
    log      = $logText
    metadata = @{ job_name = "demo-ci"; platform = "windows"; language = "python"; build_tool = "uvicorn" }
    commits  = @()
}

# Build a compact, static JSON payload to avoid PS JSON quirks
$body = @'
{
    "build_id": "build-123",
    "log": "AssertionError: expected 1 == 2\ntraceback line 1\nfile.py:123\nrunning test_demo_case",
    "metadata": { "job_name": "demo-ci", "platform": "windows", "language": "python", "build_tool": "uvicorn" },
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
        },
        {
            "sha": "deadbeef",
            "author": "bob",
            "message": "docs: update README",
            "changed_files": ["README.md"],
            "lines_changed": 5,
            "is_dependency_change": false,
            "is_config_change": false,
            "build_index": 2
        }
    ]
}
'@
$bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($body)

try {
    $ingest = Invoke-RestMethod -Uri "http://127.0.0.1:8000/ingest" -Method Post -Body $bodyBytes -ContentType "application/json; charset=utf-8"
    Write-Host "Ingest result (label + confidences):" -ForegroundColor Yellow
    Write-Host ("Label: {0}, Rule conf: {1}, ML conf: {2}" -f $ingest.label, $ingest.confidence_rule, $ingest.confidence_ml)

    # Print top attribution (if available)
    if ($ingest.attribution -and $ingest.attribution.Length -gt 0) {
        $top = $ingest.attribution[0]
        Write-Host "Top suspect commit:" -ForegroundColor Yellow
        Write-Host ("SHA: {0}, Author: {1}, Score: {2}" -f $top.sha, $top.author, $top.score)
    }
} catch {
    $resp = $_.Exception.Response
    if ($resp) {
        try { $status = [int]$resp.StatusCode } catch { $status = "(unknown)" }
        try {
            $reader = New-Object System.IO.StreamReader($resp.GetResponseStream())
            $respBody = $reader.ReadToEnd()
            $reader.Dispose()
        } catch { $respBody = "(no response body)" }
        Write-Host "Ingest request failed." -ForegroundColor Red
        Write-Host ("HTTP Status: {0}" -f $status) -ForegroundColor Red
        Write-Host "Response body:" -ForegroundColor Red
        Write-Host $respBody
    }
    throw
}

Write-Host "[4/4] Fetching markdown report for build-123..." -ForegroundColor Cyan
$report = Invoke-RestMethod -Uri "http://127.0.0.1:8000/build/build-123/report.md"
Write-Host "Report preview (first 20 lines):" -ForegroundColor Yellow
($report -split "`n")[0..19] -join "`n" | Write-Host
