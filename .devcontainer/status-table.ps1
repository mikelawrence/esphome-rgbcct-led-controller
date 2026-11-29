$script:statusInteractive = -not [Console]::IsOutputRedirected
$script:statusColor = $script:statusInteractive -and -not $env:NO_COLOR
$script:statusLines = 0
$script:statusFrame = ""
$script:statusEscape = [char]27
$script:statusBox = @{
    H = [string][char]0x2500; V = [string][char]0x2502; Ellipsis = [string][char]0x2026
    TL = [string][char]0x250C; TM = [string][char]0x252C; TR = [string][char]0x2510
    ML = [string][char]0x251C; MM = [string][char]0x253C; MR = [string][char]0x2524
    BL = [string][char]0x2514; BM = [string][char]0x2534; BR = [string][char]0x2518
}

function Format-Elapsed([timespan]$Elapsed) {
    $minutes = [int][math]::Floor($Elapsed.TotalMinutes)
    if ($minutes -gt 0) { "{0}m {1}s" -f $minutes, $Elapsed.Seconds } else { "{0}s" -f $Elapsed.Seconds }
}

function Format-StatusText([string]$Text, [string]$Color) {
    if ($script:statusColor -and $Color) {
        "$($script:statusEscape)[${Color}m$Text$($script:statusEscape)[0m"
    }
    else { $Text }
}

function Write-StatusTable {
    param($Title, $Columns, $Rows, $Summary, [bool]$Final)
    if (-not $script:statusInteractive -and -not $Final) { return }

    $border = {
        param($left, $middle, $right)
        Format-StatusText ($left + (($Columns | ForEach-Object {
            $script:statusBox.H * ($_.Width + 2)
        }) -join $middle) + $right) "90"
    }
    $row = {
        param($cells)
        $divider = Format-StatusText $script:statusBox.V "90"
        $parts = for ($i = 0; $i -lt $Columns.Count; $i++) {
            $width = $Columns[$i].Width
            $text = [string]$cells[$i].Text
            if ($text.Length -gt $width) {
                $text = $text.Substring(0, $width - 1) + $script:statusBox.Ellipsis
            }
            " " + (Format-StatusText $text.PadRight($width) $cells[$i].Color) + " "
        }
        $divider + ($parts -join $divider) + $divider
    }
    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add((Format-StatusText $Title "1;36"))
    $lines.Add((& $border $script:statusBox.TL $script:statusBox.TM $script:statusBox.TR))
    $lines.Add((& $row @($Columns | ForEach-Object { @{ Text = $_.Title; Color = "1;36" } })))
    $lines.Add((& $border $script:statusBox.ML $script:statusBox.MM $script:statusBox.MR))
    foreach ($cells in $Rows) { $lines.Add((& $row $cells)) }
    $lines.Add((& $border $script:statusBox.BL $script:statusBox.BM $script:statusBox.BR))
    if ($Final -and $Summary) { $lines.Add($Summary) }

    $frame = $lines -join "`n"
    if ($frame -eq $script:statusFrame) { return }
    if ($script:statusInteractive) {
        if ($script:statusLines -gt 0) { [Console]::Write("$($script:statusEscape)[$($script:statusLines)A") }
        foreach ($line in $lines) { [Console]::WriteLine("`r$line$($script:statusEscape)[K") }
    }
    else { [Console]::WriteLine($frame) }
    $script:statusLines = $lines.Count
    $script:statusFrame = $frame
}
