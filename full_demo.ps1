param(
    [switch]$WithML
)

# End-to-end demo covering: server startup, health, taxonomy, features,
# rules classification, summarization, attribution, reporting, and optional ML.
# Usage:
#   .\full_demo.ps1              # rules + attribution + reporting
#   .\full_demo.ps1 -WithML      # includes ML training + ML inference

$ErrorActionPreference = "Stop"

function Start-Server {
    param([switch]$EnableML)
    Write-Host "Starting FastAPI server (ML=$EnableML)..." -ForegroundColor Cyan
    $prev = $env:ENABLE_ML
    if ($EnableML) { $env:ENABLE_ML = "1" } else { $env:ENABLE_ML = $null }
    $proc = Start-Process -FilePath ".\venv\Scripts\python.exe" -ArgumentList "-m","uvicorn","main:app","--host","127.0.0.1","--port","8000" -PassThru
    $env:ENABLE_ML = $prev
    return $proc
}

function Stop-Server {
    param($Proc)
    if ($Proc -and -not $Proc.HasExited) {
        Write-Host "Stopping server..." -ForegroundColor Cyan
        $Proc.Kill()
    }
}

function Wait-For-Health {
    param([int]$TimeoutSec = 30)
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        try {
            $h = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health" -TimeoutSec 3
            if ($h.status -eq "ok") { return $true }
        } catch { Start-Sleep -Milliseconds 500 }
    }
    return $false
}

function Demo-Rules-And-Attribution {
    Write-Host "[Rules] Health + Taxonomy + Features" -ForegroundColor Cyan
    $health = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health"
    Write-Host ("Health: {0}" -f ($health | ConvertTo-Json -Depth 5))
    $features = Invoke-RestMethod -Uri "http://127.0.0.1:8000/features"
    Write-Host ("Features: {0}" -f ($features | ConvertTo-Json -Depth 5))
    $taxonomy = Invoke-RestMethod -Uri "http://127.0.0.1:8000/taxonomy"
    Write-Host "Taxonomy preview:" -ForegroundColor Yellow
    ($taxonomy -split "`n" | Select-Object -First 8) -join "`n" | Write-Host

    Write-Host "[Rules] Ingest with commits for attribution" -ForegroundColor Cyan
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
    $ingest = Invoke-RestMethod -Uri "http://127.0.0.1:8000/ingest" -Method Post -Body ([System.Text.Encoding]::UTF8.GetBytes($body)) -ContentType "application/json; charset=utf-8"
    Write-Host ("Label: {0} | Rule conf: {1} | ML conf: {2}" -f $ingest.label, $ingest.confidence_rule, $ingest.confidence_ml) -ForegroundColor Yellow
    if ($ingest.attribution -and $ingest.attribution.Length -gt 0) {
        $top = $ingest.attribution[0]
        Write-Host ("Top Suspect -> SHA: {0} | Author: {1} | Score: {2}" -f $top.sha, $top.author, $top.score) -ForegroundColor Yellow
    }

    Write-Host "[Rules] Build + Report" -ForegroundColor Cyan
    $b = Invoke-RestMethod -Uri "http://127.0.0.1:8000/build/build-123"
    Write-Host ("Stored build keys: {0}" -f (($b | Get-Member -MemberType NoteProperty | Select-Object -ExpandProperty Name) -join ", "))
    $report = Invoke-RestMethod -Uri "http://127.0.0.1:8000/build/build-123/report.md"
    Write-Host "Report preview:" -ForegroundColor Yellow
    ($report -split "`n" | Select-Object -First 18) -join "`n" | Write-Host
}

function Ensure-ML-Deps {
    Write-Host "Checking ML deps (sklearn, numpy)..." -ForegroundColor Cyan
    $ok = $true
    $code = @'
import importlib, sys
for m in ("sklearn", "numpy"):
    try:
        importlib.import_module(m)
    except Exception:
        sys.exit(1)
sys.exit(0)
'@
    & .\venv\Scripts\python.exe -c $code | Out-Null
    if ($LASTEXITCODE -ne 0) { $ok = $false }
    if (-not $ok) {
        Write-Host "Installing ML dependencies (this may take a minute)..." -ForegroundColor Yellow
        .\venv\Scripts\pip.exe install -r requirements-ml.txt | Write-Host
    }
}

function Demo-ML {
    Write-Host "[ML] Training tiny classifier" -ForegroundColor Cyan
    $samples = @(
        @{ text = "flaky network timeout connecting to service"; label = "ML:NetworkTimeout" },
        @{ text = "dependency resolution failed in build step"; label = "ML:DependencyIssue" },
        @{ text = "null pointer dereference occurred at runtime"; label = "ML:RuntimeNullPointer" },
        @{ text = "cannot import module due to version mismatch"; label = "ML:ImportError" }
    ) | ConvertTo-Json -Depth 5

    Invoke-RestMethod -Uri "http://127.0.0.1:8000/train" -Method Post -Body ([System.Text.Encoding]::UTF8.GetBytes($samples)) -ContentType "application/json; charset=utf-8" | Out-Null

    $features = Invoke-RestMethod -Uri "http://127.0.0.1:8000/features"
    Write-Host ("Features: {0}" -f ($features | ConvertTo-Json -Depth 5))

    Write-Host "[ML] Ingest ML-oriented log (avoid rule keywords)" -ForegroundColor Cyan
    $ingestBody = @'
{
  "build_id": "build-ml-1",
  "log": "intermittent network reachability problem while contacting upstream service; retry exceeded; handshake stalled",
  "metadata": { "job_name": "demo-ci", "platform": "windows", "language": "python" },
  "commits": []
}
'@
    $mlIngest = Invoke-RestMethod -Uri "http://127.0.0.1:8000/ingest" -Method Post -Body ([System.Text.Encoding]::UTF8.GetBytes($ingestBody)) -ContentType "application/json; charset=utf-8"
    Write-Host ("ML Label: {0} | Rule conf: {1} | ML conf: {2}" -f $mlIngest.label, $mlIngest.confidence_rule, $mlIngest.confidence_ml) -ForegroundColor Yellow

    $mlReport = Invoke-RestMethod -Uri "http://127.0.0.1:8000/build/build-ml-1/report.md"
    Write-Host "ML report preview:" -ForegroundColor Yellow
    ($mlReport -split "`n" | Select-Object -First 18) -join "`n" | Write-Host
}

# ---- Orchestration ----
# Phase 1: Rules + Attribution
$proc = Start-Server -EnableML:$false
if (-not (Wait-For-Health -TimeoutSec 30)) {
    Stop-Server -Proc $proc
    throw "Server did not become healthy in time."
}
Demo-Rules-And-Attribution
Stop-Server -Proc $proc

# Phase 2: Optional ML
if ($WithML) {
    Ensure-ML-Deps
    $procML = Start-Server -EnableML:$true
    if (-not (Wait-For-Health -TimeoutSec 45)) {
        Stop-Server -Proc $procML
        throw "ML server did not become healthy in time."
    }
    $h = Invoke-RestMethod -Uri "http://127.0.0.1:8000/health"
    if (-not $h.ml_enabled) {
        Stop-Server -Proc $procML
        throw "ML not enabled on server. Ensure ENABLE_ML=1 is inherited."
    }
    Demo-ML
    Stop-Server -Proc $procML
}

Write-Host "Full demo completed successfully." -ForegroundColor Green
