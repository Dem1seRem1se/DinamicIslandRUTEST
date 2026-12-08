[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9._-]{0,39}$')]
    [string]$Label,

    [string]$RecipientsFile = "beta/keys/recipients.txt"
)

$ErrorActionPreference = "Stop"

$ageKeygen = Get-Command "age-keygen" -ErrorAction SilentlyContinue
if (-not $ageKeygen) {
    throw "age-keygen was not found. Install age and try again."
}

$repoRoot = (Get-Location).Path
if (-not (Test-Path (Join-Path $repoRoot ".git"))) {
    throw "Run this script from the root of a Git clone."
}

$recipientsPath = Join-Path $repoRoot $RecipientsFile
$recipientsDirectory = Split-Path -Parent $recipientsPath
if (-not (Test-Path $recipientsDirectory)) {
    New-Item -ItemType Directory -Path $recipientsDirectory -Force | Out-Null
}

$documents = [Environment]::GetFolderPath("MyDocuments")
$privateDirectory = Join-Path $documents "DynamicIslandRU-BetaKeys"
if (-not (Test-Path $privateDirectory)) {
    New-Item -ItemType Directory -Path $privateDirectory -Force | Out-Null
}

# Restrict the key directory to the current Windows user before creating any identity.
$currentSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User
$directoryAcl = New-Object System.Security.AccessControl.DirectorySecurity
$directoryAcl.SetAccessRuleProtection($true, $false)
$directoryRule = New-Object System.Security.AccessControl.FileSystemAccessRule(
    $currentSid,
    [System.Security.AccessControl.FileSystemRights]::FullControl,
    [System.Security.AccessControl.InheritanceFlags]::ContainerInherit -bor [System.Security.AccessControl.InheritanceFlags]::ObjectInherit,
    [System.Security.AccessControl.PropagationFlags]::None,
    [System.Security.AccessControl.AccessControlType]::Allow
)
$directoryAcl.AddAccessRule($directoryRule)
Set-Acl -LiteralPath $privateDirectory -AclObject $directoryAcl

$safeLabel = $Label.ToLowerInvariant()
$identityPath = Join-Path $privateDirectory "$safeLabel.agekey"
if (Test-Path $identityPath) {
    throw "Identity file already exists: $identityPath. Choose another Label; existing keys are never overwritten."
}

& $ageKeygen.Source -o $identityPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $identityPath)) {
    throw "Failed to create age identity."
}

$recipientOutput = & $ageKeygen.Source -y $identityPath
if ($LASTEXITCODE -ne 0) {
    Remove-Item -LiteralPath $identityPath -Force -ErrorAction SilentlyContinue
    throw "Failed to derive the public age recipient from the identity."
}
$recipient = ($recipientOutput | Select-Object -First 1).Trim()
if ($recipient -notmatch '^age1[0-9a-z]+$') {
    Remove-Item -LiteralPath $identityPath -Force -ErrorAction SilentlyContinue
    throw "age-keygen returned an invalid public recipient."
}

if (-not (Test-Path $recipientsPath)) {
    Set-Content -LiteralPath $recipientsPath -Encoding utf8 -Value @(
        "# Active public age recipients for Beta packages."
        "# Only public age1... lines are allowed. Never add private AGE-SECRET-KEY values."
        ""
    )
}
$existingLines = Get-Content -LiteralPath $recipientsPath -ErrorAction Stop
if ($existingLines -contains $recipient) {
    Remove-Item -LiteralPath $identityPath -Force
    throw "This recipient is already registered. The newly created duplicate identity was removed."
}
Add-Content -LiteralPath $recipientsPath -Encoding utf8 -Value $recipient

Write-Host ""
Write-Host "Individual Beta identity created."
Write-Host "PRIVATE identity (never publish or commit): $identityPath"
Write-Host "Public recipient added to: $RecipientsFile"
Write-Host ""
Write-Host "Back up the private identity in a secure location."
Write-Host "Only beta/keys/recipients.txt may be committed to Git."
