$ErrorActionPreference = "Stop"
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
. (Join-Path $PSScriptRoot "status-table.ps1")
if (-not (Get-Command docker.exe -ErrorAction SilentlyContinue)) {
    throw "Docker was not found. Install and start Docker Desktop, then retry."
}

$logDirectory = Join-Path $repoRoot ".esphome"
New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
$started = Get-Date
$runDate = $started.ToString("yyyy-MM-dd")
$logPath = Join-Path $logDirectory "validate-$runDate.log"
$encoding = [System.Text.UTF8Encoding]::new($false)
[System.IO.File]::WriteAllText($logPath, "", $encoding)
Get-ChildItem -LiteralPath $logDirectory -File |
    Where-Object {
        $_.FullName -ne $logPath -and
        $_.Name -match '^validate(?:-(?:\d{8}-\d{6}-\d{3}|\d{4}-\d{2}-\d{2}))?\.log$'
    } |
    Remove-Item -Force

$columns = @(
    @{ Title = "Step"; Width = 7 }, @{ Title = "Check"; Width = 22 },
    @{ Title = "Group"; Width = 11 }, @{ Title = "Time"; Width = 7 },
    @{ Title = "Warn"; Width = 5 }, @{ Title = "Err"; Width = 4 },
    @{ Title = "Result"; Width = 8 }
)
$job = $null
$check = "Install tools"
$step = "Prep"
$result = "Running"
$exitCode = $null
$warnings = 0
try {
    $job = Start-Job -ArgumentList $repoRoot -ScriptBlock {
        param($repoRoot)
        $ErrorActionPreference = "Stop"
        $PSNativeCommandUseErrorActionPreference = $false
        & docker.exe run --rm --pull missing `
            --volume "${repoRoot}:/config" `
            --volume "rgbcct-esphome-validation-cache:/root/.cache/pip" `
            --workdir /config --entrypoint /bin/bash ghcr.io/esphome/esphome:dev -c `
            'set -e; python -m pip install --disable-pip-version-check --cache-dir /root/.cache/pip -r .devcontainer/requirements-validation.txt; echo "##CHECK##"; yamllint --strict .' 2>&1 |
            ForEach-Object { "$_" }
        "##EXIT##$LASTEXITCODE"
    }

    do {
        foreach ($line in @($job | Receive-Job -ErrorAction Continue 2>&1)) {
            $text = "$line"
            if ($text -eq "##CHECK##") {
                $check = "yamllint --strict"
                $step = "1/1"
            }
            elseif ($text -match '^##EXIT##(-?\d+)$') { $exitCode = [int]$Matches[1] }
            else {
                if ($text -match '\[warning\]|^\s*\d+:\d+\s+warning\s+') { $warnings++ }
                [System.IO.File]::AppendAllText($logPath, "$text`n", $encoding)
            }
        }
        $running = $job.State -in @("NotStarted", "Running") -or $job.HasMoreData
        if (-not $running) {
            $result = if ($job.State -eq "Completed" -and $exitCode -eq 0) { "Pass" } else { "Failed" }
        }
        $color = switch ($result) { "Pass" { "32" } "Failed" { "31" } default { "33" } }
        $errors = if ($result -eq "Failed") { 1 } else { 0 }
        $elapsed = Format-Elapsed ((Get-Date) - $started)
        $rows = [System.Collections.Generic.List[object]]::new()
        $rows.Add(@(
            @{ Text = $step; Color = "1" }, @{ Text = $check; Color = $color },
            @{ Text = $(if ($step -eq "Prep") { "Prepare" } else { "YAML" }) },
            @{ Text = $elapsed }, @{ Text = $warnings; Color = $(if ($warnings) { "33" } else { "90" }) },
            @{ Text = $errors; Color = $(if ($errors) { "31" } else { "90" }) },
            @{ Text = $result; Color = $color }
        ))
        $summary = if (-not $running) {
            $verdict = if ($result -eq "Pass") { Format-StatusText "SUCCESS" "1;32" } else { Format-StatusText "FAILURE" "1;31" }
            "$verdict  $warnings warnings, $errors errors, 1 check in $elapsed"
        }
        Write-StatusTable -Title "Validating ESPHome configurations" -Columns $columns -Rows $rows -Summary $summary -Final (-not $running)
        if ($running) { Start-Sleep -Milliseconds 500 }
    } while ($running)
}
finally {
    if ($job) {
        if ($job.State -in @("NotStarted", "Running")) { Stop-Job $job }
        Remove-Job $job -Force
    }
}
Write-Host "Log saved to $logPath"
if ($result -ne "Pass") {
    Get-Content -LiteralPath $logPath | ForEach-Object { Write-Host $_ }
    throw "YAML validation failed (exit code $exitCode; job state $($job.State))."
}
