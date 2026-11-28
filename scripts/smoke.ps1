<#
  Smoke test: exit 0 = PASSED, exit 1 = FAILED.
  Usage: powershell -File scripts\smoke.ps1 -Url http://localhost:3101 -Label node20 -Out reports\smoke-node20.txt
#>
param(
    [Parameter(Mandatory = $true)][string]$Url,
    [string]$Label = "default",
    [string]$Out = "smoke_result.txt",
    [int]$Retries = 15,
    [int]$DelaySeconds = 2
)

$checks = @(
    @{ Name = "Home page";     Path = "/";        Marker = '<div id="root">' },
    @{ Name = "SPA deep link"; Path = "/books/1"; Marker = '<div id="root">' }
)

$lines  = @()
$failed = $false

foreach ($c in $checks) {
    $ok = $false
    $detail = ""
    for ($i = 1; $i -le $Retries; $i++) {
        try {
            $r = Invoke-WebRequest -Uri ($Url + $c.Path) -UseBasicParsing -TimeoutSec 5
            if ($r.StatusCode -eq 200 -and $r.Content.Contains($c.Marker)) {
                $ok = $true
                $detail = "HTTP 200 (attempt $i)"
                break
            }
            $detail = "HTTP $($r.StatusCode) but marker not found"
        } catch {
            $detail = $_.Exception.Message
        }
        Start-Sleep -Seconds $DelaySeconds
    }
    if ($ok) { $lines += "PASSED  [$Label] $($c.Name) ($($c.Path)) - $detail" }
    else     { $lines += "FAILED  [$Label] $($c.Name) ($($c.Path)) - $detail"; $failed = $true }
}

$status = if ($failed) { "FAILED" } else { "PASSED" }
$lines += "RESULT  [$Label] $status"

$dir = Split-Path -Parent $Out
if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$lines | Out-File -FilePath $Out -Encoding ascii
$lines | ForEach-Object { Write-Host $_ }

if ($failed) { exit 1 } else { exit 0 }
