# Default is read-only. -Apply temporarily removes guardSave and its managed
# trigger, then recreates it from the tested local source. Never changes billing.
[CmdletBinding()]
param([switch]$Apply)

$ErrorActionPreference = 'Stop'
$taskRepoRoot = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$taskFirebase = (Get-Command firebase.cmd -ErrorAction Stop).Source
$taskProject = 'tiem-hoa-som-mai'
$taskRegion = 'asia-southeast1'
$taskKnownBadHash = 'd3a67fc853bb798efdbf4930ccd061fd3cc07b43'

function Get-GuardSave {
    $taskRaw = & $taskFirebase functions:list --project $taskProject --json --non-interactive
    if ($LASTEXITCODE -ne 0) { throw 'Cannot verify Firebase function state. No further action taken.' }
    $taskList = ($taskRaw -join "`n") | ConvertFrom-Json
    if ($taskList.status -ne 'success') { throw 'Firebase function listing failed. No further action taken.' }
    return @($taskList.result | Where-Object { $_.id -eq 'guardSave' -and $_.region -eq $taskRegion })
}

Push-Location -LiteralPath $taskRepoRoot
try {
    $taskBefore = @(Get-GuardSave)
    $taskBefore | Select-Object id, project, region, state, hash | Format-List | Out-Host
    if (-not $Apply) {
        Write-Output 'Read-only check complete. No cloud resources or billing settings changed.'
        Write-Output 'When billing works: run this script with -Apply to test, remove the old guardSave, verify removal, deploy the patch, and verify ACTIVE state.'
        return
    }

    # Tests run before the old function is removed, so failures leave it intact.
    & node functions/sync-economy.js
    if ($LASTEXITCODE -ne 0) { throw 'Economy sync failed. Nothing removed.' }
    $taskTestFiles = @(Get-ChildItem -LiteralPath (Join-Path $taskRepoRoot 'functions') -Filter '*.test.js' -File |
        Sort-Object Name | ForEach-Object { $_.FullName })
    if ($taskTestFiles.Count -eq 0) { throw 'No server tests found. Nothing removed.' }
    & node --test @taskTestFiles
    if ($LASTEXITCODE -ne 0) { throw 'Server tests failed. Nothing removed.' }

    if ($taskBefore.Count -gt 0) {
        & $taskFirebase functions:delete guardSave --region $taskRegion --project $taskProject --force --non-interactive
        $taskDeleteExit = $LASTEXITCODE
        # Firebase CLI can report an individual deletion error with exit code 0.
        # Always re-read cloud state; never assume a successful process exit means
        # the bad trigger is contained.
        if (@(Get-GuardSave).Count -ne 0) {
            throw 'Old guardSave still exists (possibly billing HTTP 403). Containment failed; deployment stopped.'
        }
        if ($taskDeleteExit -ne 0) {
            throw 'Deletion returned an error. guardSave is absent; inspect the error before restoring.'
        }
    }

    Write-Output 'Verified guardSave is absent. Deploying only its patched version.'
    & $taskFirebase deploy --only functions:guardSave --project $taskProject --non-interactive
    if ($LASTEXITCODE -ne 0) {
        throw 'Deployment failed. The old function was removed; anti-cheat may remain unavailable until this script succeeds.'
    }
    $taskAfter = @(Get-GuardSave)
    if ($taskAfter.Count -ne 1 -or $taskAfter[0].state -ne 'ACTIVE' -or -not $taskAfter[0].hash) {
        throw 'Cannot verify that the patched function is ACTIVE.'
    }
    # A retry of a FAILED deployment can legitimately use the same patched
    # source hash. Reject the known looping source, not an identical retry.
    if ($taskAfter[0].hash -eq $taskKnownBadHash) {
        throw 'The known looping source is still deployed. Inspect deployment before declaring the fix live.'
    }
    $taskAfter | Select-Object id, project, region, state, hash | Format-List | Out-Host
    Write-Output 'Patched guardSave deployed and verified ACTIVE. Check recent guardsave logs for rollback loops before resuming normal use.'
}
finally {
    Pop-Location
}
