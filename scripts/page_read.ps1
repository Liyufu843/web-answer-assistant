param(
    [string]$Browser = 'auto',
    [switch]$Reset,
    [int]$MaxChars = 4000
)

$ErrorActionPreference = 'Stop'
$StateDir = Join-Path $env:LOCALAPPDATA 'WebAnswerAssistant'
New-Item -ItemType Directory -Path $StateDir -Force | Out-Null
. (Join-Path $PSScriptRoot '_common.ps1')

$cand = Select-BrowserWindow -Browser $Browser -StateDir $StateDir
if (-not $cand) { Write-Output 'NO_BROWSER_WINDOW'; exit 2 }

$text = Get-DocumentText $cand.Element
if (-not $text -or $text.Length -lt 10) { Write-Output ('NO_DOCUMENT_TEXT title=' + $cand.Title); exit 3 }

$snapPath = Join-Path $StateDir 'snapshot.txt'
$old = ''
if ((Test-Path $snapPath) -and (-not $Reset)) { $old = [System.IO.File]::ReadAllText($snapPath, [System.Text.Encoding]::UTF8) }

$newText = ''
if (-not $old) {
    $newText = $text
} else {
    $oldSet = New-Object 'System.Collections.Generic.HashSet[string]'
    foreach ($l in ($old -split "`r?`n")) { [void]$oldSet.Add($l.Trim()) }
    $add = New-Object System.Collections.Generic.List[string]
    foreach ($l in ($text -split "`r?`n")) {
        $t = $l.Trim()
        if ($t.Length -eq 0) { continue }
        if ($t -match '^\d{1,2}:\d{2}(:\d{2})?$') { continue }
        if ($oldSet.Contains($t)) { continue }
        $add.Add($t)
    }
    $newText = ($add -join "`n")
}

[System.IO.File]::WriteAllText($snapPath, $text, (New-Object System.Text.UTF8Encoding($false)))
[System.IO.File]::WriteAllText((Join-Path $StateDir 'last_browser.txt'), "$($cand.Pid)", (New-Object System.Text.UTF8Encoding($false)))

if (-not $newText.Trim()) {
    Write-Output ("NO_CHANGE title=[" + $cand.Title + "] page_chars=" + $text.Length)
    exit 0
}

$latest = Join-Path $StateDir 'latest.txt'
[System.IO.File]::WriteAllText($latest, $newText, (New-Object System.Text.UTF8Encoding($false)))

$out = $newText
if ($out.Length -gt $MaxChars) { $out = $out.Substring(0, $MaxChars) + "`n...[TRUNCATED; full text in latest.txt]" }
Write-Output ("READ ok | title=[" + $cand.Title + "] | page_chars=" + $text.Length + " | new_chars=" + $newText.Length)
Write-Output ("LATEST=" + $latest)
Write-Output "----- NEW -----"
Write-Output $out
