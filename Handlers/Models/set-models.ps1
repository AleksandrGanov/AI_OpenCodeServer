# Версия файла: 26.49.6 от 04.12.2026
# Название файла: set-models.ps1
# Формирует серверный allowlist моделей для экземпляра OpenCode:
# пишет config\opencode.json (полный конфиг провайдера + model + disabled) и перезапускает экземпляр.
param(
    [ValidateSet("Ganov", "1cUser", "Confaster")]
    [string]$Profile = "Ganov",
    [string[]]$Allow = @("opencode-go/deepseek-v4.1-flash", "opencode-go/glm-5.3"),
    [string]$Default = "opencode-go/deepseek-v4.1-flash",
    [switch]$NoRestart
)

$ErrorActionPreference = "Stop"
$root = "C:\AI_Work\1CLink\Users\$Profile"
$port = @{ "Ganov" = 4097; "1cUser" = 4098; "Confaster" = 4099 }[$Profile]
$pwFile = Join-Path $root "password.txt"
if (-not (Test-Path $pwFile)) { throw "Не найден пароль: $pwFile" }
$pw = (Get-Content $pwFile -Raw).Trim()
$b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$pw"))
$headers = @{ Authorization = "Basic $b64" }
$base = "http://192.168.1.69:$port"

if ($Allow -notcontains $Default) { throw "Default ($Default) отсутствует в Allow" }

# Полные данные провайдера: без settings.baseURL переопределение ломает вызовы модели.
$providersData = (Invoke-RestMethod -Uri "$base/api/provider" -Headers $headers -TimeoutSec 60).data
$p = $providersData | Where-Object { $_.id -eq "opencode-go" } | Select-Object -First 1
if (-not $p) { throw "Провайдер opencode-go не найден" }

$r = Invoke-RestMethod -Uri "$base/api/model" -Headers $headers -TimeoutSec 60
$models = @($r.data | Where-Object { $_.providerID -eq "opencode-go" -and $_.type -eq "chat" })
$overrides = @{}
foreach ($m in $models) {
    $key = "opencode-go/$($m.modelID)"
    $overrides[$m.modelID] = @{ disabled = ($Allow -notcontains $key) }
}

$provider = [ordered]@{ models = $overrides }
if ($p.name) { $provider.name = $p.name }
if ($p.package) { $provider.package = $p.package }
if ($p.settings) { $provider.settings = $p.settings }
if ($p.headers) { $provider.headers = $p.headers }

$config = [ordered]@{
    '$schema'           = "https://opencode.ai/config.json"
    enabled_providers   = @("opencode-go")
    model               = $Default
    providers           = [ordered]@{ "opencode-go" = $provider }
}

$configPath = Join-Path $root "config\opencode.json"
New-Item -ItemType Directory -Force -Path (Split-Path $configPath) | Out-Null
$json = $config | ConvertTo-Json -Depth 12
[IO.File]::WriteAllText($configPath, $json, (New-Object Text.UTF8Encoding($false)))
Write-Host "записано: $configPath"
Write-Host ("разрешено: " + ($Allow -join ", "))

if (-not $NoRestart) {
    & "C:\AI_Work\1CLink\Handlers\VerControl\opencode-control.ps1" -Action restart -Profile $Profile
}

# Краткое описание функционала файла:
# Серверное ограничение списка моделей: читает /api/provider и /api/model, пишет
# config\opencode.json с полным конфигом opencode-go, enabled_providers, model по умолчанию
# и disabled=true для всех моделей вне Allow; затем перезапускает экземпляр (кроме -NoRestart).
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — полный конфиг провайдера (settings/baseURL/headers), enabled_providers.
# 26.49.4 (03.12.2026) — запись JSON без BOM; иначе сервер не перечитывает конфиг.
# 26.49.3 (03.12.2026) — по умолчанию DeepSeek V4.1 Flash + GLM-5.3; DeepSeek V4 Pro убран.
# 26.49.5 (04.12.2026) - вызов opencode-control.ps1 из Handlers\VerControl.
# 26.49.6 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
