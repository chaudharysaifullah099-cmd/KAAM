param(
  [Parameter(Mandatory=$true)][ValidateSet('staging','prod')][string]$Env,
  [Parameter(Mandatory=$true)][string]$Project,
  [Parameter(Mandatory=$true)][string]$Only,
  [switch]$ConfirmDeploy
)

$ErrorActionPreference = 'Stop'

function Fail($msg) { Write-Error $msg; exit 1 }

$Project = $Project.Trim()
$Only = $Only.Trim()
if ([string]::IsNullOrWhiteSpace($Project)) { Fail 'Project is required.' }
if ([string]::IsNullOrWhiteSpace($Only)) { Fail '--only targets are required (e.g. firestore:rules,storage,functions).' }

# Hard guardrails
if ($Env -eq 'staging') {
  if ($Project -eq 'kaam-efa04') { Fail 'BLOCKED: staging deploy cannot target production project kaam-efa04.' }
  if ($Project -match 'REPLACE_WITH') { Fail 'BLOCKED: staging project ID placeholder not replaced.' }
}
if ($Env -eq 'prod') {
  if ($Project -ne 'kaam-efa04') { Fail 'BLOCKED: prod deploy must explicitly target kaam-efa04 only when intentionally approved.' }
  if (-not $ConfirmDeploy) { Fail 'BLOCKED: prod deploy requires -ConfirmDeploy and explicit human approval.' }
}

Write-Host "KAAM Firebase deploy (SAFE WRAPPER)"
Write-Host "  Environment : $Env"
Write-Host "  Project     : $Project"
Write-Host "  Only        : $Only"
Write-Host "  Confirm     : $ConfirmDeploy"
Write-Host ""
Write-Host "No deploy executed by this script unless you pass -ConfirmDeploy for prod or run staging explicitly."
if (-not $ConfirmDeploy -and $Env -eq 'staging') {
  Write-Host "Dry guard passed. Re-run with -ConfirmDeploy to actually execute."
  exit 0
}

# Final explicit command
$cmd = @('firebase','deploy','--project', $Project,'--only', $Only)
Write-Host "Executing: $($cmd -join ' ')"
& firebase deploy --project $Project --only $Only
exit $LASTEXITCODE
