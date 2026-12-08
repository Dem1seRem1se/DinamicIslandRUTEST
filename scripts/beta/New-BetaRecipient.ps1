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
    throw "Не найдена команда age-keygen. Установите age и повторите запуск."
}

$repoRoot = (Get-Location).Path
if (-not (Test-Path (Join-Path $repoRoot ".git"))) {
    throw "Запустите скрипт из корня локального клона репозитория."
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
    throw "Файл ключа уже существует: $identityPath. Выберите другой Label; существующий ключ не будет перезаписан."
}

& $ageKeygen.Source -o $identityPath
if ($LASTEXITCODE -ne 0 -or -not (Test-Path $identityPath)) {
    throw "Не удалось создать age identity."
}

$recipientOutput = & $ageKeygen.Source -y $identityPath
if ($LASTEXITCODE -ne 0) {
    Remove-Item -LiteralPath $identityPath -Force -ErrorAction SilentlyContinue
    throw "Не удалось получить публичный recipient из identity."
}
$recipient = ($recipientOutput | Select-Object -First 1).Trim()
if ($recipient -notmatch '^age1[0-9a-z]+$') {
    Remove-Item -LiteralPath $identityPath -Force -ErrorAction SilentlyContinue
    throw "age-keygen вернул значение, не похожее на публичный age recipient."
}

if (-not (Test-Path $recipientsPath)) {
    Set-Content -LiteralPath $recipientsPath -Encoding utf8 -Value @(
        "# Активные публичные age recipients для Beta-пакетов."
        "# Здесь разрешены только публичные строки age1...; приватные AGE-SECRET-KEY никогда не добавлять."
        ""
    )
}
$existingLines = Get-Content -LiteralPath $recipientsPath -ErrorAction Stop
if ($existingLines -contains $recipient) {
    Remove-Item -LiteralPath $identityPath -Force
    throw "Этот recipient уже присутствует в реестре. Новый приватный файл удалён, чтобы не создавать неоднозначную запись."
}
Add-Content -LiteralPath $recipientsPath -Encoding utf8 -Value $recipient

Write-Host ""
Write-Host "Создан индивидуальный Beta-ключ."
Write-Host "Приватный identity (НЕ публиковать и НЕ отправлять в Git): $identityPath"
Write-Host "Публичный recipient добавлен в: $RecipientsFile"
Write-Host ""
Write-Host "Сделайте резервную копию приватного identity в защищённом месте."
Write-Host "В Git разрешено отправлять только beta/keys/recipients.txt."
