$ErrorActionPreference = "Stop"
if (-not (Get-Command docker.exe -ErrorAction SilentlyContinue)) {
    throw "Docker was not found. Install and start Docker Desktop, then retry."
}

$existing = @(& docker.exe volume ls --quiet)
if ($LASTEXITCODE -ne 0) {
    throw "Could not list Docker volumes (exit code $LASTEXITCODE)."
}
$volumes = @(
    foreach ($versionName in @("stable", "dev")) {
        foreach ($kind in @("data", "cache", "platformio")) {
            $name = "rgbcct-esphome-$versionName-$kind"
            if ($name -in $existing) { $name }
        }
    }
    foreach ($kind in @("data", "cache", "platformio")) {
        $name = "rgbcct-esphome-beta-$kind"
        if ($name -in $existing) { $name }
    }
    if ("rgbcct-esphome-validation-cache" -in $existing) { "rgbcct-esphome-validation-cache" }
)
if ($volumes.Count -eq 0) {
    Write-Host "No controller cache volumes found."
    return
}
Write-Host "Removing controller cache volumes: $($volumes -join ', ')"
& docker.exe volume rm @volumes
if ($LASTEXITCODE -ne 0) {
    throw "Could not remove all controller cache volumes (exit code $LASTEXITCODE). Stop builds and retry."
}
Write-Host "Controller caches cleared. Shared Docker images were not removed."
