# Chạy JMeter non-GUI (Windows PowerShell / Linux)
# Yêu cầu: đã cài JMeter hoặc dùng Docker image justb4/jmeter

param(
  [string]$HostName = "localhost",
  [string]$Port = "80",
  [int]$Threads = 50
)

$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $PSScriptRoot
$Plan = Join-Path $Root "jmeter\api-load.jmx"
$OutDir = Join-Path $Root "jmeter\report"
$Jtl = Join-Path $Root "jmeter\results.jtl"

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
if (Test-Path $Jtl) { Remove-Item $Jtl -Force }
if (Test-Path $OutDir) { Remove-Item "$OutDir\*" -Recurse -Force -ErrorAction SilentlyContinue }

Write-Host "Running JMeter against http://${HostName}:${Port} ..."

docker run --rm --network host `
  -v "${Root}/jmeter:/tests" `
  justb4/jmeter:5.5 `
  -n -t /tests/api-load.jmx `
  -l /tests/results.jtl `
  -e -o /tests/report `
  -JHOST=$HostName `
  -JPORT=$Port

Write-Host "Report: $OutDir\index.html"
