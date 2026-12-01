# Nightly update (Windows): pull the latest code, rebuild the website image on a
# fresh nginx base image, pull the newest cloudflared and restart what changed.
# Safe to run by hand. Schedule it with Task Scheduler (see README, "Automatic nightly updates").
$ErrorActionPreference = 'Stop'
Set-Location -Path $PSScriptRoot

function Write-Log($Message) { Write-Output "[$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')] $Message" }
function Invoke-Checked {
    param([string]$Exe, [string[]]$Arguments)
    & $Exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Exe $($Arguments -join ' ') failed with exit code $LASTEXITCODE" }
}

# Never run two updates at the same time.
$mutex = New-Object System.Threading.Mutex($false, 'Global\gekophetweb-update')
if (-not $mutex.WaitOne(0)) { Write-Log 'Another update is already running, skipping.'; exit 0 }

try {
    Write-Log 'Update started'

    $branch = (git rev-parse --abbrev-ref HEAD).Trim()
    if ($branch -eq 'HEAD') {
        Write-Log 'Checked out at a fixed tag/commit, not pulling code.'
    } else {
        Invoke-Checked git @('fetch', '--quiet', 'origin', $branch)
        if ((git rev-parse HEAD) -ne (git rev-parse "origin/$branch")) {
            Invoke-Checked git @('pull', '--ff-only', '--quiet', 'origin', $branch)
            Write-Log "Code updated to $(git rev-parse --short HEAD)"
        } else {
            Write-Log "Code already up to date ($(git rev-parse --short HEAD))"
        }
    }

    # --pull refreshes the nginx base image so security patches are picked up.
    Invoke-Checked docker @('compose', 'build', '--pull', '--quiet')
    # cloudflared has pull_policy: always, so this also pulls its latest release.
    Invoke-Checked docker @('compose', 'up', '-d', '--remove-orphans')
    Invoke-Checked docker @('image', 'prune', '-f') | Out-Null

    Write-Log 'Update finished'
    docker compose ps
} finally {
    $mutex.ReleaseMutex()
}
