param(
    [ValidateSet("all", "stable", "dev")]
    [string]$Version = "all",
    [ValidateSet("all", "5amp", "10amp")]
    [string]$Controller = "all"
)

$ErrorActionPreference = "Stop"
$repoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot "..")).Path
. (Join-Path $PSScriptRoot "status-table.ps1")
if (-not (Get-Command docker.exe -ErrorAction SilentlyContinue)) {
    throw "Docker was not found. Install and start Docker Desktop, then retry."
}

$versions = if ($Version -eq "all") { @("stable", "dev") } else { @($Version) }
$controllers = if ($Controller -eq "all") { @("5amp", "10amp") } else { @($Controller) }
$configs = @(
    foreach ($controllerName in $controllers) {
        foreach ($suffix in @("", ".factory")) {
            $config = "rgbcct-led-controller-$controllerName$suffix.yaml"
            if (-not (Test-Path -LiteralPath (Join-Path $repoRoot $config) -PathType Leaf)) {
                throw "Configuration not found: $config"
            }
            $config
        }
    }
)

$logDirectory = Join-Path $repoRoot ".esphome"
New-Item -ItemType Directory -Path $logDirectory -Force | Out-Null
Get-ChildItem -LiteralPath $logDirectory -File |
    Where-Object { $_.Name -match '^build-beta(?:-|\.).*\.log$' } |
    Remove-Item -Force
$encoding = [System.Text.UTF8Encoding]::new($false)

$buildImage = {
    param($versionName, $repoRoot, $configs)
    $ErrorActionPreference = "Stop"
    $PSNativeCommandUseErrorActionPreference = $false
    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $image = "ghcr.io/esphome/esphome:$versionName"
    foreach ($config in $configs) {
        "##START##$config"
        & docker.exe run --rm --pull missing `
            --volume "${repoRoot}:/config" `
            --volume "rgbcct-esphome-$versionName-data:/data" `
            --volume "rgbcct-esphome-$versionName-cache:/cache" `
            --volume "rgbcct-esphome-$versionName-platformio:/root/.platformio" `
            --env "ESPHOME_DATA_DIR=/data" `
            $image compile "/config/$config" 2>&1 |
            ForEach-Object { "$_" }
        $exitCode = $LASTEXITCODE
        "##RESULT##$config##$exitCode"
    }
}

$jobs = @()
$states = @{}
$configTimes = @{}
$details = @{}
$logs = @{}
$currentConfigs = @{}
$configDiagnostics = @{}
$started = Get-Date
$runDate = $started.ToString("yyyy-MM-dd")
try {
    foreach ($versionName in $versions) {
        $states[$versionName] = [ordered]@{}
        $configTimes[$versionName] = @{}
        $details[$versionName] = @{ Version = ""; Warnings = 0; Errors = 0; Phase = "Starting"; CompileCount = 0; Ended = $null }
        foreach ($config in $configs) {
            $states[$versionName][$config] = "Waiting"
            $configDiagnostics["$versionName|$config"] = @{ Warnings = 0; Errors = 0 }
        }
        foreach ($config in $configs) {
            $configLabel = $config -replace '^rgbcct-led-controller-', '' -replace '\.factory\.yaml$', '-factory' -replace '\.yaml$', ''
            $logKey = "$versionName|$config"
            $logs[$logKey] = Join-Path $logDirectory "build-$versionName-$configLabel-$runDate.log"
            [System.IO.File]::WriteAllText($logs[$logKey], "", $encoding)
        }
        $escapedVersion = [regex]::Escape($versionName)
        Get-ChildItem -LiteralPath $logDirectory -File |
            Where-Object {
                $isCurrentLog = $false
                foreach ($logPath in $logs.Values) {
                    if ($_.FullName -eq $logPath) {
                        $isCurrentLog = $true
                        break
                    }
                }
                -not $isCurrentLog -and $_.Name -match "^build-$escapedVersion(?:-|\.)(.*)?\.log$"
            } |
            Remove-Item -Force
        $job = Start-Job -Name $versionName -ScriptBlock $buildImage -ArgumentList $versionName, $repoRoot, $configs
        $jobs += $job
    }

    $columns = @(
        @{ Title = "Image"; Width = 7 }, @{ Title = "ESPHome"; Width = 14 },
        @{ Title = "Config"; Width = 15 }, @{ Title = "Phase"; Width = 22 },
        @{ Title = "Time"; Width = 7 }, @{ Title = "Warn"; Width = 5 },
        @{ Title = "Err"; Width = 4 }, @{ Title = "Result"; Width = 8 }
    )
    do {
        foreach ($job in $jobs) {
            foreach ($line in @($job | Receive-Job -ErrorAction Continue 2>&1)) {
                $text = "$line"
                $plain = $text -replace '\x1B\[[0-9;]*[A-Za-z]', ''
                $config = $currentConfigs[$job.Name]
                if ($text -match '^##START##(.+)$') {
                    $config = $Matches[1]
                    $states[$job.Name][$Matches[1]] = "Running"
                    $configTimes[$job.Name][$Matches[1]] = @{ Started = Get-Date; Ended = $null }
                    $currentConfigs[$job.Name] = $Matches[1]
                    $details[$job.Name].Phase = "Starting"
                    $details[$job.Name].CompileCount = 0
                    $configDiagnostics["$($job.Name)|$($Matches[1])"] = @{ Warnings = 0; Errors = 0 }
                    $text = "Building $($Matches[1]) with ESPHome $($job.Name)"
                }
                elseif ($text -match '^##RESULT##(.+)##(-?\d+)$') {
                    $config = $Matches[1]
                    $states[$job.Name][$Matches[1]] = if ([int]$Matches[2] -eq 0) { "Success" } else { "Failed" }
                    $configTimes[$job.Name][$Matches[1]].Ended = Get-Date
                    $text = "$($Matches[1]): $($states[$job.Name][$Matches[1]]) (exit code $($Matches[2]))"
                    $currentConfigs[$job.Name] = $Matches[1]
                }
                elseif ($plain -match 'INFO ESPHome (\S+)') {
                    $details[$job.Name].Version = $Matches[1]
                }
                elseif ($plain -match 'INFO Reading configuration') { $details[$job.Name].Phase = "Reading config" }
                elseif ($plain -match 'INFO Generating C\+\+') { $details[$job.Name].Phase = "Generating C++" }
                elseif ($plain -match 'INFO (Downloading|Installing|Checking) ') { $details[$job.Name].Phase = "Installing toolchain" }
                elseif ($plain -match '\[(\d+)/(\d+)\] (Building|Linking|Generating)') { $details[$job.Name].Phase = "Building $($Matches[1])/$($Matches[2])" }
                elseif ($plain -match 'INFO Compiling app') { $details[$job.Name].Phase = "Preparing build" }
                elseif ($plain -match 'Processing ') { $details[$job.Name].Phase = "Resolving platform" }
                elseif ($plain -match '(Compiling|Building) \.pioenvs/\S+\.(o|a)\s*$') {
                    $details[$job.Name].CompileCount++
                    $details[$job.Name].Phase = "Compiling $($details[$job.Name].CompileCount) files"
                }
                elseif ($plain -match '(Linking|Building|Creating|Retrieving|Checking) (\.pioenvs|maximum|size|firmware)') { $details[$job.Name].Phase = "Linking" }
                elseif ($plain -match 'INFO Successfully compiled') { $details[$job.Name].Phase = "Compiled" }
                if ($plain -cmatch 'WARNING(?:\s|:)|:\s+warning:') {
                    $details[$job.Name].Warnings++
                    if ($config) {
                        $configDiagnostics["$($job.Name)|$config"].Warnings++
                    }
                }
                elseif ($plain -cmatch 'ERROR(?:\s|:)|:\s+(?:fatal )?error:') {
                    $details[$job.Name].Errors++
                    if ($config) {
                        $configDiagnostics["$($job.Name)|$config"].Errors++
                    }
                }
                if ($config) {
                    [System.IO.File]::AppendAllText($logs["$($job.Name)|$config"], "$text`n", $encoding)
                }
            }
            if ($job.State -notin @("NotStarted", "Running") -and -not $job.HasMoreData -and -not $details[$job.Name].Ended) {
                $details[$job.Name].Ended = Get-Date
            }
        }

        $running = @($jobs | Where-Object { $_.State -in @("NotStarted", "Running") -or $_.HasMoreData }).Count -gt 0
        if ($script:statusInteractive -or -not $running) {
            $rows = [System.Collections.Generic.List[object]]::new()
            foreach ($versionName in $versions) {
                foreach ($config in $configs) {
                    $result = $states[$versionName][$config]
                    $job = $jobs | Where-Object { $_.Name -eq $versionName }
                    if ($job -and $job.State -notin @("NotStarted", "Running") -and -not $job.HasMoreData -and $result -in @("Waiting", "Running")) {
                        $result = "Failed"
                        $states[$versionName][$config] = $result
                    }
                    $detail = $details[$versionName]
                    $color = switch ($result) { "Success" { "32" } "Failed" { "31" } default { "33" } }
                    $phase = switch ($result) {
                        "Running" { $detail.Phase }
                        "Success" { "Finished" }
                        "Failed" { "Stopped" }
                        default { "Waiting" }
                    }
                    $configTime = $configTimes[$versionName][$config]
                    $time = if ($configTime) {
                        Format-Elapsed ($(if ($configTime.Ended) { $configTime.Ended } elseif ($detail.Ended) { $detail.Ended } else { Get-Date }) - $configTime.Started)
                    } else { "-" }
                    $configLabel = $config -replace '^rgbcct-led-controller-', '' -replace '\.factory\.yaml$', '-factory' -replace '\.yaml$', ''
                    $diagnostics = $configDiagnostics["$versionName|$config"]
                    $rows.Add(@(
                        @{ Text = $versionName; Color = "1" }, @{ Text = $(if ($detail.Version) { $detail.Version } else { "..." }) },
                        @{ Text = $configLabel }, @{ Text = $phase; Color = $color }, @{ Text = $time },
                        @{ Text = $diagnostics.Warnings; Color = $(if ($diagnostics.Warnings) { "33" } else { "90" }) },
                        @{ Text = $diagnostics.Errors; Color = $(if ($diagnostics.Errors) { "31" } else { "90" }) },
                        @{ Text = $result; Color = $color }
                    ))
                }
            }
            $summary = if (-not $running) {
                $allResults = @($versions | ForEach-Object { $states[$_].Values })
                $passed = @($allResults | Where-Object { $_ -eq "Success" }).Count
                $failedCount = @($allResults | Where-Object { $_ -eq "Failed" }).Count
                $verdict = if ($failedCount) { Format-StatusText "FAILURE" "1;31" } else { Format-StatusText "SUCCESS" "1;32" }
                "$verdict  $passed passed, $failedCount failed in $(Format-Elapsed ((Get-Date) - $started))."
            }
            Write-StatusTable -Title "Building ESPHome configurations" -Columns $columns -Rows $rows -Summary $summary -Final (-not $running)
        }
        if ($running) { Start-Sleep -Milliseconds 500 }
    } while ($running)

    $failed = @(
        foreach ($versionName in $versions) {
            foreach ($config in $configs) {
                if ($states[$versionName][$config] -ne "Success") { "$versionName / $config" }
            }
        }
    )
    foreach ($versionName in $versions) {
        $detail = $details[$versionName]
        Write-Host ("{0}: ESPHome {1}, {2} warnings, {3} errors" -f $versionName, $detail.Version, $detail.Warnings, $detail.Errors)
        foreach ($config in $configs) {
            $diagnostics = $configDiagnostics["$versionName|$config"]
            $configLabel = $config -replace '^rgbcct-led-controller-', '' -replace '\.factory\.yaml$', '-factory' -replace '\.yaml$', ''
            Write-Host ("  {0}: {1} warnings, {2} errors" -f $configLabel, $diagnostics.Warnings, $diagnostics.Errors)
            Write-Host "  Log saved to $($logs["$versionName|$config"])"
        }
    }
    if ($failed.Count -gt 0) {
        throw "ESPHome builds failed: $($failed -join ', ')."
    }
}
finally {
    $jobs | Where-Object { $_.State -in @("NotStarted", "Running") } | Stop-Job
    $jobs | Remove-Job -Force
}
