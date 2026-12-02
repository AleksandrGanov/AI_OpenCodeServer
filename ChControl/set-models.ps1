# Версия файла: 26.49.1 от 03.12.2026
# Название файла: set-models.ps1
# Формирует серверный allowlist моделей для экземпляра OpenCode:
# пишет config\opencode.json (model + providers.models.disabled) и перезапускает экземпляр.
param(
    [ValidateSet("Ganov", "1cUser", "Confaster")]
    [string]$Profile = "Ganov",
    [string[]]$Allow = @("opencode-go/deepseek-v4.1-flash"),
    [string]$Default = "opencode-go/deepseek-v4.1-flash",
    [switch]$NoRestart
)

$ErrorActionPreference = "Stop"
$root = "C:\OpenCode\Users\$Profile"
$port = @{ "Ganov" = 4097; "1cUser" = 4098; "Confaster" = 4099 }[$Profile]
$pwFile = Join-Path $root "password.txt"
if (-not (Test-Path $pwFile)) { throw "Не найден пароль: $pwFile" }
$pw = (Get-Content $pwFile -Raw).Trim()
$b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$pw"))
$headers = @{ Authorization = "Basic $b64" }
$base = "http://192.168.1.69:$port"

if ($Allow -notcontains $Default) { throw "Default ($Default) отсутствует в Allow" }

# Читаем все чат-модели с сервера и строим overrides: всё, чего нет в Allow, disabled.
$r = Invoke-RestMethod -Uri "$base/api/model" -Headers $headers -TimeoutSec 60
$providers = @{}
foreach ($m in $r.data) {
    if ($m.type -ne "chat") { continue }
    $key = "$($m.providerID)/$($m.modelID)"
    if (-not $providers.ContainsKey($m.providerID)) { $providers[$m.providerID] = @{ models = @{} } }
    $providers[$m.providerID].models[$m.modelID] = @{ disabled = ($Allow -notcontains $key) }
}

$config = [ordered]@{
    '$schema'   = "https://opencode.ai/config.json"
    model       = $Default
    providers   = $providers
}
$configPath = Join-Path $root "config\opencode.json"
New-Item -ItemType Directory -Force -Path (Split-Path $configPath) | Out-Null
($config | ConvertTo-Json -Depth 10) | Set-Content -Path $configPath -Encoding UTF8
Write-Host "записано: $configPath"
Write-Host ("разрешено: " + ($Allow -join ", "))

if (-not $NoRestart) {
    & "C:\OpenCode\ChControl\opencode-control.ps1" -Action restart -Profile $Profile
}

# Краткое описание функционала файла:
# Серверное ограничение списка моделей: читает /api/model экземпляра, пишет
# config\opencode.json с model по умолчанию и disabled=true для всех моделей вне Allow,
# затем перезапускает экземпляр (кроме -NoRestart).
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
