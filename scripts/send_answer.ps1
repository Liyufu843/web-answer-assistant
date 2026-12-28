param(
    [string]$TextFile = '',
    [switch]$Submit,
    [switch]$Clear,
    [string]$Browser = 'auto',
    [int]$DelayMs = 12
)

$ErrorActionPreference = 'Stop'
$StateDir = Join-Path $env:LOCALAPPDATA 'WebAnswerAssistant'
New-Item -ItemType Directory -Path $StateDir -Force | Out-Null
. (Join-Path $PSScriptRoot '_common.ps1')

if (-not $TextFile) { $TextFile = Join-Path $StateDir 'next_answer.txt' }
if (-not (Test-Path $TextFile)) { Write-Output ("NO_TEXT_FILE " + $TextFile); exit 2 }

$text = [System.IO.File]::ReadAllText($TextFile, [System.Text.Encoding]::UTF8)
$text = ($text -replace "`r`n", " " -replace "`r", " " -replace "`n", " ").Trim()
if (-not $text) { Write-Output 'EMPTY_TEXT'; exit 2 }

$cand = Select-BrowserWindow -Browser $Browser -StateDir $StateDir
if (-not $cand) { Write-Output 'NO_BROWSER_WINDOW'; exit 3 }

[WebKbd]::Focus($cand.Handle)
Start-Sleep -Milliseconds 400

$all = $cand.Element.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$edits = @()
foreach ($e in $all) {
    $ct = ''
    try { $ct = $e.Current.ControlType.ProgrammaticName } catch { continue }
    if ($ct -ne 'ControlType.Edit') { continue }
    $nm = ''; $cls = ''
    try { $nm = $e.Current.Name } catch {}
    try { $cls = $e.Current.ClassName } catch {}
    if ($nm -match '地址|搜索' -or $cls -match 'Omnibox') { continue }
    $r = $null
    try { $r = $e.Current.BoundingRectangle } catch {}
    if (-not $r -or $r.Width -lt 30 -or $r.Height -lt 10) { continue }
    $edits += [pscustomobject]@{ Element = $e; Name = $nm; Rect = $r }
}
if ($edits.Count -eq 0) { Write-Output 'NO_INPUT_EDIT'; exit 4 }

$pick = $null
foreach ($e in $edits) { if ($e.Name -match '在此输入你的观点') { $pick = $e; break } }
if (-not $pick) {
    $pick = (@($edits | Sort-Object { -1 * ($_.Rect.Width * $_.Rect.Height) }))[0]
}
Write-Output ("EDIT name=[" + $pick.Name + "] rect=" + [int]$pick.Rect.X + "," + [int]$pick.Rect.Y + "," + [int]$pick.Rect.Width + "," + [int]$pick.Rect.Height)

$beforeVal = ''
try { $vp = $pick.Element.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern); $beforeVal = $vp.Current.Value } catch {}

try { $pick.Element.SetFocus() } catch {}
Start-Sleep -Milliseconds 300
$r = $pick.Rect
[WebKbd]::ClickAt([int]($r.X + $r.Width / 2), [int]($r.Y + [Math]::Min(60, $r.Height / 2)))
Start-Sleep -Milliseconds 300

if ($Clear) { [WebKbd]::CtrlA(); Start-Sleep -Milliseconds 100; [WebKbd]::Backspace(); Start-Sleep -Milliseconds 200 }

foreach ($ch in $text.ToCharArray()) {
    [WebKbd]::Char($ch)
    Start-Sleep -Milliseconds $DelayMs
}

if ($Submit) { Start-Sleep -Milliseconds 400; [WebKbd]::Enter() }
Start-Sleep -Milliseconds 500

$afterVal = ''
try { $vp2 = $pick.Element.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern); $afterVal = $vp2.Current.Value } catch {}

$exact = ($afterVal.Trim() -eq $text)
$sent = $exact -or ($Submit -and $afterVal.Length -eq 0)
Write-Output ("SENT ok=" + $sent + " | chars=" + $text.Length + " | box_before=" + $beforeVal.Length + " | box_after=" + $afterVal.Length + " | exact=" + $exact + " | submit=" + [bool]$Submit)
