#Requires -Version 5.1
<#
.SYNOPSIS
    This repo's run menu: 1) Redeploy  2) Run Debug  3) Run Release  (the MindAttic standard, MAT-T279).

.DESCRIPTION
    Copied from MindAttic.Agency\shared\templates\run.ps1 (Write-RunPs1 in deploy-lib.ps1). run.bat beside it
    (Write-RunBat) opens the same menu on a double-click. Everything else lives in deploy-lib.ps1's Invoke-AppRun:
      1) Redeploy     build Release and deploy it flat to <Release folder>\<repo> (what /release does)
      2) Run Debug    opens the project in the Unity Editor; Debug is never deployed
      3) Run Release  the deployed copy, started the way a double-click would start it
    Picks combine: 13 is Deploy & Run (redeploy, then run the installed Release copy).

    Finding deploy-lib.ps1, first match wins:
      1. $env:MINDATTIC_DEPLOY_LIB, the full path of a deploy-lib.ps1 (a dev copy, or a workspace elsewhere)
      2. walking up from this folder, at each ancestor <dir>:
           <dir>\MindAttic.Agency\shared\deploy-lib.ps1           (the canonical copy, current with main)
           <dir>\mindattic-agent-standard\shared\deploy-lib.ps1   (the workspace-root mirror; lags until
                                                                    sync-workspace-copy.ps1 runs)
      3. the same two under D:\Projects\MindAttic (repos in another workspace root, e.g. D:\Projects\GunGreenEyes)

    The repo's own differences go in the override block below (or in .agent\run.json; this block's keys win).

.EXAMPLE
    .\run.ps1                    the menu
    .\run.ps1 -Redeploy -RunDebug --level 3     (a pass-through spelled like a common parameter, e.g. --verbose,
                                                 is taken by PowerShell itself; put it in DebugArgs instead)
    .\run.ps1 -RunRelease                       Run: the installed copy, no build
    .\run.ps1 -RunTour                          Tour: the installed copy playing itself, looping, for filming
    .\run.ps1 -Redeploy -RunRelease             Deploy & Run
    .\run.ps1 -Redeploy -DryRun  print what would be built and launched, do nothing
    .\run.ps1 -Headless                         the installed Release copy with no window (scripted testing)
    .\run.ps1 -Redeploy -Headless               redeploy first, then the same

.PARAMETER Headless
    Run <Release folder>\Unity.Eve\Unity.Eve.exe with no window through ..\Unity.Shared\tools\Start-Headless.ps1
    (--headless -batchmode -nographics), wait for its MINDATTIC_HEADLESS_READY log line and exit with that script's code
    (U.EVE-T49). With -Redeploy it deploys first. Extra arguments pass through to the player.
#>
param(
    [switch]$Redeploy,
    [switch]$RunDebug,
    [switch]$RunRelease,
    [switch]$RunTour,
    [switch]$DryRun,
    [switch]$Headless,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$AppArgs = @()
)
$ErrorActionPreference = 'Stop'

# The override block: every key is optional; delete what you don't need. See deploy-lib.ps1's header for each key.
$Override = @{
    # Exe         = 'MyApp.exe'                 # exe name in both deploy folders, when it can't be detected
    # DebugExe    = 'MyApp.Dev.exe'             # per-config exe name, over Exe
    # ReleaseExe  = 'MyApp.exe'
    # DebugArgs   = @('--dev')                  # always passed to Run Debug, before the pass-through arguments
    # ReleaseArgs = @()                         # keep empty for a true standalone run
    # PreBuild    = { param($Config, $Out) }    # or a cmd.exe line with {config} and {out}
    # The Desktop shortcut opens run.bat's menu, with the Release exe's icon.
    PostBuild   = {
        param($Config, $Out)
        if ($Config -ne 'Release') { return }
        $link = (New-Object -ComObject WScript.Shell).CreateShortcut((Join-Path ([Environment]::GetFolderPath('Desktop')) 'Unity.Eve.lnk'))
        $link.TargetPath       = Join-Path $PSScriptRoot 'run.bat'
        $link.WorkingDirectory = $PSScriptRoot
        $link.IconLocation     = "$(Join-Path $Out 'Unity.Eve.exe'),0"
        $link.Description      = 'Unity.Eve: 1 Redeploy, 2 Run Debug, 3 Run Release'
        $link.Save()
    }
    Tour        = @('--tour')
    # Configs     = @('Debug', 'Release')       # which configs Redeploy builds
    # Plan        = @{ Kind = 'dotnet'; Projects = @("$PSScriptRoot\src\MyApp\MyApp.csproj") }
}

function Find-DeployLib {
    if ($env:MINDATTIC_DEPLOY_LIB -and (Test-Path -LiteralPath $env:MINDATTIC_DEPLOY_LIB)) { return $env:MINDATTIC_DEPLOY_LIB }
    $roots = @()
    $d = $PSScriptRoot
    while ($d) { $roots += $d; $d = Split-Path -Parent $d }
    $roots += 'D:\Projects\MindAttic'
    foreach ($r in $roots) {
        foreach ($rel in 'MindAttic.Agency\shared\deploy-lib.ps1', 'mindattic-agent-standard\shared\deploy-lib.ps1') {
            $p = Join-Path $r $rel
            if (Test-Path -LiteralPath $p) { return $p }
        }
    }
    throw 'deploy-lib.ps1 not found: clone MindAttic.Agency beside this repo, or set MINDATTIC_DEPLOY_LIB to its path.'
}

. (Find-DeployLib)

if ($Headless) {
    if ($Redeploy) { Invoke-AppRun -Repo $PSScriptRoot -Redeploy -DryRun:$DryRun -Override $Override }
    $release = Get-DeployTarget -RepoName 'Unity.Eve'
    $exe = Join-Path $release 'Unity.Eve.exe'
    if ($DryRun) { Write-Host "  would run headless: `"$exe`" $($AppArgs -join ' ')" -ForegroundColor Yellow; return }
    if (-not (Test-Path -LiteralPath $exe)) { throw "No Release build of Unity.Eve in $release; run .\run.ps1 -Redeploy -Headless." }
    $headlessArgs = @{ Exe = $exe; Wait = $true }
    if ($AppArgs.Count) { $headlessArgs.GameArgs = $AppArgs }
    & (Join-Path $PSScriptRoot '..\Unity.Shared\tools\Start-Headless.ps1') @headlessArgs
    exit $LASTEXITCODE
}

Invoke-AppRun -Repo $PSScriptRoot -Redeploy:$Redeploy -RunDebug:$RunDebug -RunRelease:$RunRelease -RunTour:$RunTour -DryRun:$DryRun `
    -AppArgs $AppArgs -Override $Override
