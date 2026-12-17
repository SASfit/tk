# Clears the desktop of the Windows runner before the Tk tests.
#
# The windows-11-arm runner image starts with the Windows setup page
# "Choose privacy settings for your device" (OOBE, title "Microsoft
# account", class Windows.UI.Core.CoreWindow of WWAHost.exe) in front of
# everything, full screen and topmost. Tk tests that look at the screen
# (winfo containing -> WindowFromPoint, raise, focus) then see that window
# instead of their own.
#
# The script looks at the window in the middle of the screen and at the
# foreground window: a setup window gets WM_CLOSE (also explorer's setup
# proxy window), and the Start menu or Search, which open after it is
# closed, are ended (Windows restarts them on demand). Search can hold the
# foreground without being the window in the middle of the screen. It
# repeats until neither is such a window, and fails if that does not
# happen. On a runner without such windows it does nothing.

Add-Type -AssemblyName System.Windows.Forms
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
}
"@

$WM_CLOSE = 0x0010
$GA_ROOT = 2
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

# $true if the window was one to remove (and an action was taken)
function Remove-SetupWindow($w, $where) {
    Write-Host "${where}: '$($w.Title)' class $($w.Class) process $($w.Process) ($($w.Pid))"
    if ($w.Title -eq 'Microsoft account' -or $w.Process -eq 'WWAHost') {
        Write-Host "  -> WM_CLOSE"
        [void][Desk]::PostMessage($w.Handle, $WM_CLOSE, [IntPtr]::Zero, [IntPtr]::Zero)
        $proxy = [Desk]::FindWindow('Shell_OOBEProxy', $null)
        if ($proxy -ne [IntPtr]::Zero) {
            Write-Host "  -> WM_CLOSE to explorer's setup proxy window"
            [void][Desk]::PostMessage($proxy, $WM_CLOSE, [IntPtr]::Zero, [IntPtr]::Zero)
        }
        return $true
    }
    if ($w.Process -in @('StartMenuExperienceHost', 'SearchHost')) {
        Write-Host "  -> ending $($w.Process)"
        Stop-Process -Id $w.Pid -Force -ErrorAction SilentlyContinue
        return $true
    }
    return $false
}

for ($round = 1; $round -le 8; $round++) {
    $acted = Remove-SetupWindow (Get-FrontWindow) 'front'
    if (-not $acted) {
        $acted = Remove-SetupWindow (Get-WindowInfo ([Desk]::GetForegroundWindow())) 'foreground'
    }
    if (-not $acted) {
        "desktop clear"
        exit 0
    }
    Start-Sleep -Seconds 3
}
"ERROR: a setup, Start or Search window is still in front or in the foreground"
exit 1
