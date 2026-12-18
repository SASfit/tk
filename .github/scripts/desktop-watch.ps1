# Keeps the desktop of the Windows runner clear while the Tk tests run:
# every second it minimizes console and terminal windows and closes the
# System Properties dialog (Hide-Window in desktop-common.ps1), which the
# runner image opens at any time during the job ('wsl.exe --update' in
# Windows Terminal); see clear-desktop.ps1, which starts this script in
# the background. It ends after -Minutes (default 60) or with the job.
#
# Usage: desktop-watch.ps1 -LogFile <file> [-Minutes <n>]

param([Parameter(Mandatory = $true)][string]$LogFile, [int]$Minutes = 60)

. "$PSScriptRoot\desktop-common.ps1"

function Log([string]$text) {
    Add-Content -Path $LogFile -Value ("{0:HH:mm:ss} {1}" -f (Get-Date), $text)
}

Log "watching for $Minutes minutes"
$end = (Get-Date).AddMinutes($Minutes)
while ((Get-Date) -lt $end) {
    try {
        foreach ($line in (Hide-Windows '')) { Log $line }
    } catch {
        Log "error: $_"
    }
    Start-Sleep -Seconds 1
}
Log "done"
