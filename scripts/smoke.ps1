param(
    [Parameter(Mandatory = $true)][string]$Url,
    [string]$Label = "default",
    [string]$Out = "smoke_result.txt",
    [int]$Retries = 15,
    [int]$DelaySeconds = 2,
    [int]$MaxResponseMs = 2000
)

$Url = $Url.TrimEnd('/')

function Test-Marker([string]$Path, [string]$Marker) {
    $r = Invoke-WebRequest -Uri ($Url + $Path) -UseBasicParsing -TimeoutSec 5
    if ($r.StatusCode -eq 200 -and $r.Content.Contains($Marker)) {
        return @{ Ok = $true; Detail = "HTTP 200, marker found" }
    }
    return @{ Ok = $false; Detail = "HTTP $($r.StatusCode) but marker not found" }
}

function Test-JsBundle {
    $page = Invoke-WebRequest -Uri ($Url + "/") -UseBasicParsing -TimeoutSec 5
    $m = [regex]::Match($page.Content, '<script[^>]+src="(/assets/[^"]+\.js)"')
    if (-not $m.Success) {
        return @{ Ok = $false; Detail = "no /assets/*.js script tag found in home page" }
    }
    $jsPath = $m.Groups[1].Value
    $r = Invoke-WebRequest -Uri ($Url + $jsPath) -UseBasicParsing -TimeoutSec 5
    if ($r.StatusCode -eq 200 -and $r.RawContentLength -gt 0) {
        return @{ Ok = $true; Detail = "$jsPath -> HTTP 200, $($r.RawContentLength) bytes" }
    }
    return @{ Ok = $false; Detail = "$jsPath -> HTTP $($r.StatusCode), $($r.RawContentLength) bytes" }
}

function Test-ResponseTime {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $r  = Invoke-WebRequest -Uri ($Url + "/") -UseBasicParsing -TimeoutSec 5
    $sw.Stop()
    $ms = $sw.ElapsedMilliseconds
    if ($r.StatusCode -eq 200 -and $ms -lt $MaxResponseMs) {
        return @{ Ok = $true; Detail = "$ms ms (limit $MaxResponseMs ms)" }
    }
    return @{ Ok = $false; Detail = "HTTP $($r.StatusCode) in $ms ms (limit $MaxResponseMs ms)" }
}

$checks = @(
        @{ Name = "Home page";     Path = "/";         Test = { Test-Marker "/"        '<div id="nope">' } },
    @{ Name = "SPA deep link"; Path = "/books/1";  Test = { Test-Marker "/books/1" '<div id="root">' } },
    @{ Name = "JS bundle";     Path = "/assets/*"; Test = { Test-JsBundle } },
    @{ Name = "Response time"; Path = "/";         Test = { Test-ResponseTime } }
)

$lines  = @()
$failed = $false

foreach ($c in $checks) {
    $ok = $false
    $detail = ""
    for ($i = 1; $i -le $Retries; $i++) {
        try {
            $res = & $c.Test
            $detail = $res.Detail
            if ($res.Ok) {
                $ok = $true
                $detail = "$detail (attempt $i)"
                break
            }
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