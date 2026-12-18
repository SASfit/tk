# Clears the desktop of the Windows runner before the Tk tests, and starts
# desktop-watch.ps1, which keeps it clear while the tests run.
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
#
# Other windows of the image, handled here and by desktop-watch.ps1 (see
# Hide-Window in desktop-common.ps1):
#  - console windows of GitHub's hosted-compute-agent and of
#    'wsl.exe --update' (conhost or Windows Terminal; the update starts at
#    some point during the job and waits for a key press at the end): they
#    are minimized, their processes keep running. Where one of them covers
#    the area that raise.test looks at, 'winfo containing' finds no Tk
#    window and 18 raise tests fail (about a third of the release jobs).
#  - the dialog "System Properties" (visual effects,
#    SystemPropertiesPerformance.exe) in the middle of the screen: WM_CLOSE
#    (= Cancel, no setting is changed).
# A minimized window may stay the foreground window; it covers nothing and
# is left alone. At the end the script lists the windows that are visible.
#
# Usage: clear-desktop.ps1 [-WatchLog <file>]
#   -WatchLog  start desktop-watch.ps1 in the background, logging to <file>

param([string]$WatchLog = '')

. "$PSScriptRoot\desktop-common.ps1"

# $true if the window was one to remove (and an action was taken)
function Remove-SetupWindow($w, $where) {
    Write-Host "${where}: '$($w.Title)' class $($w.Class) process $($w.Process) ($($w.Pid))"
    if ([Desk]::IsIconic($w.Handle)) {
        Write-Host "  (minimized)"
        return $false
    }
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
    $action = Hide-Window $w
    if ($action) {
        Write-Host "  -> $action"
        return $true
    }
    return $false
}

function Start-Watch {
    if (-not $WatchLog) { return }
    $log = [System.IO.Path]::GetFullPath($WatchLog)
    Start-Process powershell -WindowStyle Hidden -ArgumentList @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass',
        '-File', "`"$PSScriptRoot\desktop-watch.ps1`"", '-LogFile', "`"$log`"")
    Write-Host "desktop-watch.ps1 started, log: $log"
}

for ($round = 1; $round -le 8; $round++) {
    $acted = Remove-SetupWindow (Get-FrontWindow) 'front'
    if (-not $acted) {
        $acted = Remove-SetupWindow (Get-WindowInfo ([Desk]::GetForegroundWindow())) 'foreground'
    }
    if (-not $acted) {
        Hide-Windows '' | Write-Host
        Start-Sleep -Seconds 1
        $w = Get-FrontWindow
        if ((-not [Desk]::IsIconic($w.Handle)) -and ($w.Class -in $consoleClasses -or $w.Process -like 'SystemProperties*')) {
            # cannot happen unless a window refuses to be minimized/closed
            Write-Host "ERROR: still in front: '$($w.Title)' class $($w.Class) process $($w.Process)"
            Show-Windows
            exit 1
        }
        Show-Windows
        "desktop clear"
        Start-Watch
        exit 0
    }
    Start-Sleep -Seconds 3
}
"ERROR: a setup, Start, Search, console or System Properties window is still in front or in the foreground"
Show-Windows
exit 1
