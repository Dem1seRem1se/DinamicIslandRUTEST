[CmdletBinding()]
param(
    [string]$PublicKeyDestination = "beta/keys/publisher.pub"
)

$ErrorActionPreference = "Stop"

$minisign = Get-Command "minisign" -ErrorAction SilentlyContinue
if (-not $minisign) {
    throw "minisign was not found. Install minisign and try again."
}

$repoRoot = (Get-Location).Path
if (-not (Test-Path (Join-Path $repoRoot ".git"))) {
    throw "Run this script from the root of a Git clone."
}

$documents = [Environment]::GetFolderPath("MyDocuments")
$privateDirectory = Join-Path $documents "DynamicIslandRU-BetaPublisher"
if (-not (Test-Path $privateDirectory)) {
    New-Item -ItemType Directory -Path $privateDirectory -Force | Out-Null
}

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

$privatePath = Join-Path $privateDirectory "publisher.minisign.key"
$publicTempPath = Join-Path $privateDirectory "publisher.minisign.pub"
if ((Test-Path $privatePath) -or (Test-Path $publicTempPath)) {
    throw "Publisher key files already exist. This script never overwrites existing keys."
}

& $minisign.Source -G -s $privatePath -p $publicTempPath -W
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $privatePath) -or -not (Test-Path $publicTempPath)) {
    throw "Failed to generate the minisign key pair."
}

$publicDestination = Join-Path $repoRoot $PublicKeyDestination
$publicParent = Split-Path -Parent $publicDestination
if (-not (Test-Path $publicParent)) {
    New-Item -ItemType Directory -Path $publicParent -Force | Out-Null
}
Copy-Item -LiteralPath $publicTempPath -Destination $publicDestination -Force

Write-Host ""
Write-Host "Publisher key pair created."
Write-Host "PRIVATE key (do not commit): $privatePath"
Write-Host "Public key copied to repository: $PublicKeyDestination"
Write-Host ""
Write-Host "Add the contents of the private key file to GitHub Actions Secret BETA_MINISIGN_SECRET_KEY."
Write-Host "Never paste the private key into Issues, Pull Requests, chat, logs, or repository files."
Write-Host "Keep a secure backup of the private key file."
