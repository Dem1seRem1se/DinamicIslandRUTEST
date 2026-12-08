[CmdletBinding()]
# Private signing material is always created outside the Git working tree.
param(
    [string]$PublicKeyDestination = "beta/keys/publisher.pub"
)

$ErrorActionPreference = "Stop"

$minisign = Get-Command "minisign" -ErrorAction SilentlyContinue
if (-not $minisign) {
    throw "Не найдена команда minisign. Установите minisign и повторите запуск."
}

$repoRoot = (Get-Location).Path
if (-not (Test-Path (Join-Path $repoRoot ".git"))) {
    throw "Запустите скрипт из корня локального клона репозитория."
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
    throw "Файлы ключей издателя уже существуют. Скрипт не перезаписывает существующие ключи."
}

& $minisign.Source -G -s $privatePath -p $publicTempPath -W
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $privatePath) -or -not (Test-Path $publicTempPath)) {
    throw "Не удалось создать пару ключей minisign."
}

$publicDestination = Join-Path $repoRoot $PublicKeyDestination
$publicParent = Split-Path -Parent $publicDestination
if (-not (Test-Path $publicParent)) {
    New-Item -ItemType Directory -Path $publicParent -Force | Out-Null
}
Copy-Item -LiteralPath $publicTempPath -Destination $publicDestination -Force

Write-Host ""
Write-Host "Ключ издателя создан."
Write-Host "ПРИВАТНЫЙ ключ (не коммитить): $privatePath"
Write-Host "Публичный ключ скопирован в репозиторий: $PublicKeyDestination"
Write-Host ""
Write-Host "Добавьте содержимое приватного файла в GitHub Actions Secret с именем BETA_MINISIGN_SECRET_KEY."
Write-Host "Не вставляйте приватный ключ в Issues, Pull Requests, чат, логи или файлы репозитория."
Write-Host "После добавления секрета убедитесь, что приватный файл сохранён в защищённой резервной копии."
