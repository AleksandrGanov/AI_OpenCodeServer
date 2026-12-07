# Версия файла: 26.50.13 от 07.12.2026
# Название файла: set-models.ps1
# Формирует серверный allowlist моделей для экземпляра OpenCode: пишет
# config\opencode.json (opencode-go + gigachat, disabled по Allow) и перезапускает экземпляр.
param(
    [ValidateSet("Ganov", "1cUser", "Confaster")]
    [string]$Profile = "Ganov",
    [string[]]$Allow = @(
        "opencode-go/deepseek-v4.1-flash",
        "opencode-go/glm-5.3",
        "gigachat/GigaChat-2-Pro",
        "gigachat/GigaChat-3-Ultra"
    ),
    [string]$Default = "opencode-go/deepseek-v4.1-flash",
    [switch]$NoRestart
)

$ErrorActionPreference = "Stop"
$root = "C:\AI_Work\1CLink\Users\$Profile"
$port = @{ "Ganov" = 5097; "1cUser" = 5098; "Confaster" = 5099 }[$Profile]
$pwFile = Join-Path $root "password.txt"
if (-not (Test-Path $pwFile)) { throw "Не найден пароль: $pwFile" }
$pw = (Get-Content $pwFile -Raw).Trim()
$b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$pw"))
$headers = @{ Authorization = "Basic $b64" }
$base = "http://127.0.0.1:$port"
$configPath = Join-Path $root "config\opencode.json"

if ($Allow -notcontains $Default) { throw "Default ($Default) отсутствует в Allow" }

# Текущий конфиг: сохраняем не относящиеся к моделям ключи (instructions, permissions и т.д.).
$existing = $null
if (Test-Path $configPath) { try { $existing = Get-Content $configPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { } }

# Полные данные opencode-go: без settings/baseURL переопределение ломает вызовы.
$providersData = (Invoke-RestMethod -Uri "$base/api/provider" -Headers $headers -TimeoutSec 60).data
$p = $providersData | Where-Object { $_.id -eq "opencode-go" } | Select-Object -First 1
if (-not $p) { throw "Провайдер opencode-go не найден" }

$r = Invoke-RestMethod -Uri "$base/api/model" -Headers $headers -TimeoutSec 60
$models = @($r.data | Where-Object { $_.providerID -eq "opencode-go" -and $_.type -eq "chat" })
# Каталог opencode-go может не показывать выключенные модели — объединяем с известным списком.
$knownGo = @("beam-contributor","deepseek-v4.1-flash","deepseek-v4-pro","gemini-4-argon","glm-5.3","glm-5.3-flash","glm-5.4","hy4-flash","kimi-k3","kimi-k3.1-pro","minimax-m4","qwen3.7-plus","qwen3.8-flash","step-5","subq-savant-1.4-free")
$ids = @($models | ForEach-Object { $_.modelID }) + $knownGo | Sort-Object -Unique
$overrides = [ordered]@{}
foreach ($id in $ids) {
    $key = "opencode-go/$id"
    $overrides[$id] = @{ disabled = ($Allow -notcontains $key) }
}
$providerGo = [ordered]@{ models = $overrides }
if ($p.name) { $providerGo.name = $p.name }
if ($p.package) { $providerGo.package = $p.package }
if ($p.settings) { $providerGo.settings = $p.settings }
if ($p.headers) { $providerGo.headers = $p.headers }

# GigaChat: сохраняем блок из конфига, иначе собираем стандартный.
$gc = if ($existing -and $existing.providers -and $existing.providers.gigachat) { $existing.providers.gigachat } else { $null }
$gcModels = [ordered]@{}
$gcIds = @("GigaChat-2-Max", "GigaChat-2-Pro", "GigaChat-2-Lite", "GigaChat-3-Ultra")
foreach ($id in $gcIds) {
    $gcModels[$id] = @{ type = "chat"; disabled = ($Allow -notcontains "gigachat/$id") }
}
$providerGc = [ordered]@{
    name      = "GigaChat"
    canonical = "deepseek"
    package   = "@opencode/ai/providers/openai-compatible"
    env       = @("GIGACHAT_API_KEY")
    settings  = @{ baseURL = "http://127.0.0.1:4190/v1" }
    models    = $gcModels
}
if ($gc) {
    if ($gc.name) { $providerGc.name = $gc.name }
    if ($gc.canonical) { $providerGc.canonical = $gc.canonical }
    if ($gc.package) { $providerGc.package = $gc.package }
    if ($gc.env) { $providerGc.env = $gc.env }
    if ($gc.settings) { $providerGc.settings = $gc.settings }
    $names = @{}
    if ($gc.models) { foreach ($pp in $gc.models.PSObject.Properties) { $names[$pp.Name] = $pp.Value.name } }
    foreach ($id in $names.Keys) { if (-not $gcModels.Contains($id)) { $gcModels[$id] = @{ type = "chat"; disabled = ($Allow -notcontains "gigachat/$id") } } }
    foreach ($id in $names.Keys) { if ($names[$id]) { $gcModels[$id].name = $names[$id] } }
}

$config = [ordered]@{}
$config['$schema'] = "https://opencode.ai/config.json"
if ($existing) {
    foreach ($pp in $existing.PSObject.Properties) {
        if ($pp.Name -in @('$schema', 'model', 'providers', 'enabled_providers')) { continue }
        $config[$pp.Name] = $pp.Value
    }
}
$config['enabled_providers'] = @("opencode-go", "gigachat")
$config['model'] = $Default
$config['providers'] = [ordered]@{ "opencode-go" = $providerGo; "gigachat" = $providerGc }

New-Item -ItemType Directory -Force -Path (Split-Path $configPath) | Out-Null
$json = $config | ConvertTo-Json -Depth 20
[IO.File]::WriteAllText($configPath, $json, (New-Object Text.UTF8Encoding($false)))
Write-Host "записано: $configPath"
Write-Host ("разрешено: " + ($Allow -join ", "))

if (-not $NoRestart) {
    & "C:\AI_Work\1CLink\Handlers\VerControl\opencode-control.ps1" -Action restart -Profile $Profile
}

# Краткое описание функционала файла:
# Серверное ограничение списка моделей: читает /api/provider и /api/model, пишет
# config\opencode.json с провайдерами opencode-go и gigachat, enabled_providers,
# model по умолчанию и disabled=true для всех моделей вне Allow; сохраняет
# остальные ключи конфига (instructions, permissions); перезапускает экземпляр.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия.
# 26.49.2 (03.12.2026) — полный конфиг провайдера (settings/baseURL/headers), enabled_providers.
# 26.49.4 (03.12.2026) — запись JSON без BOM; иначе сервер не перечитывает конфиг.
# 26.49.3 (03.12.2026) — по умолчанию DeepSeek V4.1 Flash + GLM-5.3; DeepSeek V4 Pro убран.
# 26.49.5 (04.12.2026) — вызов opencode-control.ps1 из Handlers\VerControl.
# 26.49.6 (04.12.2026) — пути обновлены на C:\AI_Work\1CLink.
# 26.50.7 (07.12.2026) — добавлен провайдер gigachat (2-Max/2-Pro/2-Lite/3-Ultra) и сохранение прочих ключей конфига.
# 26.50.8 (07.12.2026) — разрешены только deepseek-v4.1-flash, glm-5.3, GigaChat-2-Pro.
# 26.50.12 (07.12.2026) — добавлена GigaChat-3-Ultra к разрешённым.
# 26.50.13 (07.12.2026) — моделям gigachat явно задан type=chat.
