# Window functions for clear-desktop.ps1 and desktop-watch.ps1 (dot-sourced).

Add-Type -AssemblyName System.Windows.Forms
if (-not ('Desk' -as [type])) {
Add-Type @"
using System;
using System.Runtime.InteropServices;
using System.Text;
public static class Desk {
    [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X; public int Y; }
    [DllImport("user32.dll")] public static extern IntPtr WindowFromPoint(POINT p);
    [DllImport("user32.dll")] public static extern IntPtr GetAncestor(IntPtr h, uint flags);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc f, IntPtr l);
    // visible, not minimized top-level windows, front to back
    public static System.Collections.Generic.List<IntPtr> ShownWindows() {
        var list = new System.Collections.Generic.List<IntPtr>();
        EnumWindows(delegate(IntPtr h, IntPtr l) {
            if (IsWindowVisible(h) && !IsIconic(h)) list.Add(h);
            return true;
        }, IntPtr.Zero);
        return list;
    }
}
"@
}

$WM_CLOSE = 0x0010
$GA_ROOT = 2
$SW_MINIMIZE = 6
# conhost console windows; Windows Terminal (wsl.exe --update runs in it)
$consoleClasses = @('ConsoleWindowClass', 'CASCADIA_HOSTING_WINDOW_CLASS')
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds

function Get-WindowInfo([IntPtr]$h) {
    $title = New-Object System.Text.StringBuilder 256
    $class = New-Object System.Text.StringBuilder 256
    [void][Desk]::GetWindowText($h, $title, 256)
    [void][Desk]::GetClassName($h, $class, 256)
    $procId = [uint32]0
    [void][Desk]::GetWindowThreadProcessId($h, [ref]$procId)
    $proc = Get-Process -Id $procId -ErrorAction SilentlyContinue
    [pscustomobject]@{ Handle = $h; Title = "$title"; Class = "$class"; Pid = $procId; Process = $proc.ProcessName }
}

function Get-FrontWindow {
    $p = New-Object Desk+POINT
    $p.X = [int]($screen.Width / 2); $p.Y = [int]($screen.Height / 2)
    Get-WindowInfo ([Desk]::GetAncestor([Desk]::WindowFromPoint($p), $GA_ROOT))
}

# Minimizes a console or terminal window, closes the System Properties
# dialog; returns what was done, or $null for any other window.
function Hide-Window($w) {
    if ($w.Class -in $consoleClasses) {
        [void][Desk]::ShowWindow($w.Handle, $SW_MINIMIZE)
        return 'minimize'
    }
    if ($w.Process -like 'SystemProperties*') {
        [void][Desk]::PostMessage($w.Handle, $WM_CLOSE, [IntPtr]::Zero, [IntPtr]::Zero)
        return 'WM_CLOSE'
    }
    return $null
}

# all visible windows that Hide-Window handles, also those not in the
# middle of the screen; writes a line per window with the given prefix
function Hide-Windows([string]$prefix) {
    foreach ($h in [Desk]::ShownWindows()) {
        $w = Get-WindowInfo $h
        $action = Hide-Window $w
        if ($action) {
            Write-Output "$prefix'$($w.Title)' class $($w.Class) process $($w.Process) ($($w.Pid)) -> $action"
        }
    }
}

function Show-Windows {
    Write-Host "visible windows (front to back):"
    foreach ($h in [Desk]::ShownWindows()) {
        $w = Get-WindowInfo $h
        $r = New-Object Desk+RECT
        [void][Desk]::GetWindowRect($h, [ref]$r)
        Write-Host ("  '{0}' class {1} process {2} at {3},{4} {5}x{6}" -f $w.Title, $w.Class, $w.Process,
            $r.Left, $r.Top, ($r.Right - $r.Left), ($r.Bottom - $r.Top))
    }
}
