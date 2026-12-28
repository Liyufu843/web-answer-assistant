# Shared helpers for 网页做题助手
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

$src = @"
using System;
using System.Runtime.InteropServices;

public class WebKbd
{
    [StructLayout(LayoutKind.Sequential)]
    struct INPUT { public uint type; public MOUSEKEYBDHARDWARE mkhi; }

    [StructLayout(LayoutKind.Explicit)]
    struct MOUSEKEYBDHARDWARE
    {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
        [FieldOffset(0)] public HARDWAREINPUT hi;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct MOUSEINPUT
    {
        public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct KEYBDINPUT
    {
        public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct HARDWAREINPUT { public uint uMsg; public ushort wParamL; public ushort wParamH; }

    [DllImport("user32.dll", SetLastError=true)]
    static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hWnd);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hWnd);
    [DllImport("user32.dll")] static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] static extern void mouse_event(uint dwFlags, uint dx, uint dy, uint dwData, UIntPtr dwExtraInfo);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();

    const int SW_RESTORE = 9;

    public static void Focus(IntPtr hWnd)
    {
        if (IsIconic(hWnd)) ShowWindow(hWnd, SW_RESTORE);
        keybd_event(0x12, 0, 0, UIntPtr.Zero);
        keybd_event(0x12, 0, 2, UIntPtr.Zero);
        SetForegroundWindow(hWnd);
    }

    public static void ClickAt(int x, int y)
    {
        SetCursorPos(x, y);
        mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
        mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
    }

    public static void Char(char c)
    {
        INPUT[] ins = new INPUT[2];
        ins[0].type = 1;
        ins[0].mkhi.ki.wVk = 0;
        ins[0].mkhi.ki.wScan = (ushort)c;
        ins[0].mkhi.ki.dwFlags = 0x0004;
        ins[0].mkhi.ki.dwExtraInfo = IntPtr.Zero;
        ins[1] = ins[0];
        ins[1].mkhi.ki.dwFlags = 0x0006;
        SendInput(2, ins, Marshal.SizeOf(typeof(INPUT)));
    }

    public static void Vk(byte vk, bool up)
    {
        INPUT[] ins = new INPUT[1];
        ins[0].type = 1;
        ins[0].mkhi.ki.wVk = vk;
        ins[0].mkhi.ki.wScan = 0;
        ins[0].mkhi.ki.dwFlags = up ? 0x0002u : 0u;
        ins[0].mkhi.ki.dwExtraInfo = IntPtr.Zero;
        SendInput(1, ins, Marshal.SizeOf(typeof(INPUT)));
    }

    public static void Enter()
    {
        Vk(0x0D, false);
        Vk(0x0D, true);
    }

    public static void CtrlA()
    {
        Vk(0x11, false);
        Vk(0x41, false);
        Vk(0x41, true);
        Vk(0x11, true);
    }

    public static void Backspace()
    {
        Vk(0x08, false);
        Vk(0x08, true);
    }
}
"@

if (-not ('WebKbd' -as [type])) { Add-Type -TypeDefinition $src }

function Get-BrowserCandidates {
    $root = [System.Windows.Automation.AutomationElement]::RootElement
    $wins = $root.FindAll([System.Windows.Automation.TreeScope]::Children, [System.Windows.Automation.Condition]::TrueCondition)
    $out = New-Object System.Collections.ArrayList
    foreach ($w in $wins) {
        $nm = ''; try { $nm = $w.Current.Name } catch {}
        if (-not $nm) { continue }
        $cls = ''; try { $cls = $w.Current.ClassName } catch {}
        if ($cls -notmatch 'Chrome_WidgetWin') { continue }
        $pn = ''; try { $pn = (Get-Process -Id $w.Current.ProcessId -ErrorAction SilentlyContinue).ProcessName } catch {}
        if ($pn -notmatch '^(msedge|chrome|firefox|brave|360se|360chrome)$') { continue }
        try {
            $all = $w.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
            $hasDoc = $false
            foreach ($e in $all) {
                $ct = ''; try { $ct = $e.Current.ControlType.ProgrammaticName } catch {}
                if ($ct -eq 'ControlType.Document') { $hasDoc = $true; break }
            }
            if ($hasDoc) {
                $h = [IntPtr]$w.Current.NativeWindowHandle
                [void]$out.Add([pscustomobject]@{ Element = $w; Handle = $h; Title = $nm; Pid = $w.Current.ProcessId })
            }
        } catch {}
    }
    return $out
}

function Get-DocumentText {
    param($WinElement)
    $all = $WinElement.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    $best = ''
    foreach ($e in $all) {
        $ct = ''; try { $ct = $e.Current.ControlType.ProgrammaticName } catch { continue }
        if ($ct -ne 'ControlType.Document') { continue }
        try {
            $tp = $e.GetCurrentPattern([System.Windows.Automation.TextPattern]::Pattern)
            $t = $tp.DocumentRange.GetText(-1)
            if ($t.Length -gt $best.Length) { $best = $t }
        } catch {}
    }
    return $best
}

function Select-BrowserWindow {
    param([string]$Browser = 'auto', [string]$StateDir = '')
    $cands = @(Get-BrowserCandidates)
    if ($Browser -ne 'auto') {
        $cands = @($cands | Where-Object { $_.Title -match $Browser })
    }
    if ($cands.Count -eq 0) { return $null }
    if ($cands.Count -eq 1) { return $cands[0] }
    if ($StateDir) {
        $lf = Join-Path $StateDir 'last_browser.txt'
        if (Test-Path $lf) {
            $lid = (Get-Content $lf -Raw).Trim()
            foreach ($c in $cands) { if ("$($c.Pid)" -eq $lid) { return $c } }
        }
    }
    $kw = @('思辩擂台', '辩论主题', 'iTEST', '试题作答', 'AI实践', 'shift+enter')
    foreach ($c in $cands) {
        $t = Get-DocumentText $c.Element
        foreach ($k in $kw) { if ($t -like "*$k*") { return $c } }
    }
    return $cands[0]
}
