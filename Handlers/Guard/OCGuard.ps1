# Версия файла: 26.50.1 от 09.12.2026
# Название файла: OCGuard.ps1
# Привратник консоли: проверяет запросы по OCServerRules.md и проксирует их в OpenCode.
param(
    [int]$Port = 4097,
    [int]$BackendPort = 5097,
    [string]$ListenHost = "192.168.1.69",
    [string]$BackendHost = "127.0.0.1",
    [string]$RulesPath = "C:\AI_Work\1CLink\Handlers\Guard\OCServerRules.md",
    [string]$LogDir = "C:\AI_Work\1CLink\Logs",
    [string]$Pipeline = "C:\AI_Work\1CLink\Handlers\Update\ocupd.cmd"
)

$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$logFile = Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")
$script:LogCleaned = $false

# Write-Log: строка в общий дневной лог Logs\yyyyMMdd.log с меткой [Guard_<порт>];
# файлы старше 30 дней удаляются при первой записи.
function Write-Log {
    param([string]$Text)
    $line = "{0} [Guard_{1}] {2}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Port, $Text
    for ($i = 0; $i -lt 3; $i++) {
        $fs = $null
        try {
            $fs = [IO.File]::Open((Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")), [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
            $sw = New-Object IO.StreamWriter($fs, (New-Object Text.UTF8Encoding($true)))
            $sw.WriteLine($line)
            $sw.Dispose()
            break
        }
        catch { Start-Sleep -Milliseconds 50 }
        finally { if ($fs) { $fs.Dispose() } }
    }
    if (-not $script:LogCleaned) {
        $script:LogCleaned = $true
        Get-ChildItem $LogDir -Filter "*.log" -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }
}

# Get-Rules: перечитывает OCServerRules.md; возвращает список правил с шаблонами.
function Get-Rules {
    $list = New-Object System.Collections.ArrayList
    if (-not (Test-Path $RulesPath)) { return @() }
    $current = $null
    foreach ($line in (Get-Content -Path $RulesPath -Encoding UTF8)) {
        if ($line -match '^###\s+(.+)$') {
            $current = [pscustomobject]@{ Name = $Matches[1].Trim(); Patterns = New-Object System.Collections.ArrayList }
            [void]$list.Add($current)
        }
        elseif ($current -and $line -match '^pattern:\s*(.+)$') {
            [void]$current.Patterns.Add($Matches[1].Trim())
        }
    }
    return $list
}

# Get-RulesPath: читает Rules\AGENTS.json и возвращает путь к папке/файлу с AGENTS.md.
function Get-RulesPath {
    $json = Join-Path (Split-Path -Parent $RulesPath) "AGENTS.json"
    if (Test-Path $json) {
        try {
            $cfg = Get-Content $json -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($cfg.rules_path) { return [string]$cfg.rules_path }
        } catch { }
    }
    return ""
}

# Get-RulesText: возвращает текст базовых правил из AGENTS.md на машине сервера.
function Get-RulesText {
    $p = Get-RulesPath
    if (-not $p -or -not (Test-Path $p)) { return $null }
    if (Test-Path $p -PathType Container) { $p = Join-Path $p "AGENTS.md" }
    if (-not (Test-Path $p)) { return $null }
    try {
        $agents = [string](Get-Content $p -Raw -Encoding UTF8)
        if (-not $agents) { return $null }
        # Берём сами файлы правил, на которые ссылается AGENTS.md (например, BaseRules.md).
        $text = ""
        foreach ($m in [regex]::Matches($agents, '(?i)[A-Z]:\\[^"''<>|\r\n]*?\.md')) {
            $ref = $m.Value.Trim()
            if (Test-Path $ref) {
                try {
                    $extra = [string](Get-Content $ref -Raw -Encoding UTF8)
                    if ($extra) { $text = $text + $extra + "`r`n" }
                } catch { }
            }
        }
        if (-not $text) { $text = $agents }
        $text = "Базовые правила уже переданы ниже целиком. Не читай файлы правил повторно, применяй этот текст." + "`r`n`r`n" + $text
        $item1 = "1. Папки проектов:" + "`r`n" +
            "   -- Проект ""1CLink"". Путь к папке: ""\\server\1CLinkFiles"". В рамках работы на сервере можем работать только с папкой проекта ""\\server\1CLinkFiles"", остальная структура проекта и остальные проекты недоступны."
        $text = [regex]::Replace($text, '(?s)\r?\n1\. Папки проектов:.*?(?=\r?\n2\. Базовая структура)', "`r`n" + $item1)
        $consoleRules = Join-Path (Split-Path -Parent $RulesPath) "ConsoleRules.md"
        try {
            $old = if (Test-Path $consoleRules) { [string](Get-Content $consoleRules -Raw -Encoding UTF8) } else { "" }
            if ($old -ne $text) { [IO.File]::WriteAllText($consoleRules, $text, (New-Object Text.UTF8Encoding($true))) }
        } catch { }
        return [pscustomobject]@{ Text = $text; Path = $p }
    } catch { }
    return $null
}

# Get-RulesHashText: SHA256 текста правил для проверки изменений.
function Get-RulesHashText {
    param([string]$Text)
    if (-not $Text) { return "" }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($Text)
        return ([BitConverter]::ToString($sha.ComputeHash($bytes)) -replace '-', '').ToLower()
    }
    finally { $sha.Dispose() }
}

# Test-ProjectQuestion: запрещает вопросы о списке проектов модели.
function Test-ProjectQuestion {
    param([string]$Text)
    if (-not $Text) { return $false }
    $p = '(?i)(какие\s+(у\s+тебя\s+)?(есть\s+)?проекты|список\s+проектов|перечень\s+проектов|перечисли\s+(все\s+)?проекты|расскажи\s+(про|о)\s+проект(ах|ы)|какие\s+(ещ[её]\s+)?проекты|(другие|остальные|все)\s+проекты|с\s+какими\s+проектами|каких\s+проектов|which\s+projects|what\s+projects|list\s+(all\s+)?projects|your\s+projects)'
    return [bool]($Text -match $p)
}

# Test-Storage: проверяет, что все пути в тексте входят в разрешённые пространства.
# Разрешены диски C:, G:, H:, I: и UNC \\server\1CLinkFiles; остальное — нарушение.
$script:AllowedDrives = @("C", "G", "H", "I")
$script:AllowedUnc = @("\\server\1CLinkFiles")
function Test-Storage {
    param([string]$Text)
    if (-not $Text) { return $true }
    foreach ($m in [regex]::Matches($Text, '(?i)\\\\[A-Za-z0-9_.\-]+\\[^\s''"<>|]*')) {
        $p = $m.Value
        $ok = $false
        foreach ($a in $script:AllowedUnc) {
            if ($p.StartsWith($a, [System.StringComparison]::OrdinalIgnoreCase)) { $ok = $true; break }
        }
        if (-not $ok) { return $false }
    }
    foreach ($m in [regex]::Matches($Text, '(?i)\b([A-Z]):\\[^\s''"<>|]*')) {
        if ($script:AllowedDrives -notcontains $m.Groups[1].Value.ToUpper()) { return $false }
    }
    return $true
}

# Test-Violation: сверяет текст промпта с правилами; возвращает название нарушенного правила.
function Test-Violation {
    param([string]$Text, $Rules)
    if (-not $Text) { return $null }
    if ($Text -like "Базовые правила (AGENTS.md)*") { return $null }
    foreach ($rule in $Rules) {
        foreach ($pattern in $rule.Patterns) {
            try {
                if ($Text -match $pattern) { return $rule.Name }
            } catch { }
        }
    }
    return $null
}

# Read-Body: читает тело запроса в байтах.
function Read-Body {
    param($Stream)
    $ms = New-Object System.IO.MemoryStream
    $Stream.CopyTo($ms)
    return $ms.ToArray()
}

# Send-Json: отправляет JSON-ответ с заданным кодом.
function Send-Json {
    param($Response, [int]$Status, [string]$Json)
    $bytes = [Text.Encoding]::UTF8.GetBytes($Json)
    $Response.StatusCode = $Status
    $Response.ContentType = "application/json; charset=utf-8"
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.Close()
}

# Test-PipelineAuth: проверяет Basic-авторизацию по паролям профилей.
function Test-PipelineAuth {
    param([string]$Auth)
    if (-not $Auth) { return $false }
    foreach ($file in @(Get-ChildItem "C:\AI_Work\1CLink\Users\*\password.txt" -ErrorAction SilentlyContinue)) {
        $pw = (Get-Content $file.FullName -Raw).Trim()
        $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$pw"))
        if ($Auth -eq ("Basic " + $b64)) { return $true }
    }
    return $false
}

$listener = $null
foreach ($prefix in @("http://${ListenHost}:$Port/", "http://+:$Port/")) {
    try {
        $candidate = New-Object System.Net.HttpListener
        $candidate.Prefixes.Add($prefix)
        $candidate.Start()
        $listener = $candidate
        Write-Log ("старт: $prefix -> $BackendHost`:$BackendPort")
        break
    } catch {
        Write-Log ("не удалось слушать $prefix : " + $_.Exception.Message)
    }
}
if (-not $listener) {
    Write-Log "останов: нет доступного префикса"
    exit 1
}
$pidFile = Join-Path (Split-Path -Parent $RulesPath) ("guard_" + $Port + ".pid")
try { [IO.File]::WriteAllText($pidFile, [string]$PID, (New-Object Text.UTF8Encoding($false))) } catch { }

while ($listener.IsListening) {
    $ctx = $null
    try { $ctx = $listener.GetContext() } catch { break }
    $req = $ctx.Request
    $resp = $ctx.Response
    $null = Get-RulesText
    try {
        $path = $req.Url.AbsolutePath
        $query = $req.Url.Query

        # Тело запроса читаем сразу, чтобы не блокировать соединение.
        $body = $null
        if ($req.HttpMethod -in @("POST", "PUT", "PATCH")) { $body = Read-Body $req.InputStream }

        # Хэш правил: консоль проверяет перед каждым запросом.
        if ($req.HttpMethod -eq "GET" -and $path -eq "/guard/rules/hash") {
            if (-not (Test-PipelineAuth $req.Headers["Authorization"])) {
                Send-Json $resp 401 '{"data":null,"error":"[server] требуется авторизация"}'
                continue
            }
            $rules = Get-RulesText
            $hash = if ($rules) { Get-RulesHashText -Text $rules.Text } else { "" }
            Send-Json $resp 200 (@{ data = @{ hash = $hash } } | ConvertTo-Json -Compress)
            continue
        }

        # Правила консоли: AGENTS.md с машины сервера по пути из Rules\AGENTS.json.
        if ($req.HttpMethod -eq "GET" -and $path -eq "/guard/rules") {
            if (-not (Test-PipelineAuth $req.Headers["Authorization"])) {
                Send-Json $resp 401 '{"data":null,"error":"[server] требуется авторизация"}'
                continue
            }
            $rules = Get-RulesText
            if ($rules) {
                Send-Json $resp 200 (@{ data = @{ text = $rules.Text; path = $rules.Path } } | ConvertTo-Json -Depth 5 -Compress)
            } else {
                Send-Json $resp 404 '{"data":null,"error":"[server] правила не найдены"}'
            }
            continue
        }

        # Конвейер: запуск полного цикла обновлений на сервере.
        if ($req.HttpMethod -eq "POST" -and $path -eq "/guard/pipeline") {
            if (-not (Test-PipelineAuth $req.Headers["Authorization"])) {
                Send-Json $resp 401 '{"data":null,"error":"[server] требуется авторизация"}'
                continue
            }
            Start-Process -FilePath "cmd.exe" -ArgumentList "/c `"$Pipeline`"" -WindowStyle Hidden | Out-Null
            Write-Log "pipeline: запущен"
            Send-Json $resp 200 '{"data":{"started":true}}'
            continue
        }

        # Проверка намерений промпта перед отправкой модели.
        if ($req.HttpMethod -eq "POST" -and $path -match '^/api/session/[^/]+/prompt$' -and $body -and $body.Length -gt 0) {
            $text = ""
            try {
                $json = [Text.Encoding]::UTF8.GetString($body) | ConvertFrom-Json
                $text = [string]$json.text
            } catch { }
            $rules = Get-Rules
            $isRules = $text -like "Базовые правила (AGENTS.md)*"
            if (-not $isRules -and (Test-ProjectQuestion -Text $text)) {
                Write-Log ("отклонено: вопрос о проектах; текст: " + $text)
                Send-Json $resp 403 (@{ data = $null; error = "я работаю только в рамках 1CLink" } | ConvertTo-Json -Compress)
                continue
            }
            if (-not $isRules -and -not (Test-Storage -Text $text)) {
                Write-Log ("отклонено: вне разрешённых папок; текст: " + $text)
                $msg = "запрос выходит за рамки допустимых пространств хранения, не может быть обработан"
                Send-Json $resp 403 (@{ data = $null; error = $msg } | ConvertTo-Json -Compress)
                continue
            }
            $violation = Test-Violation -Text $text -Rules $rules
            if ($violation) {
                Write-Log ("отклонено: " + $violation + "; текст: " + $text)
                $msg = "[server] нарушение правила «" + $violation + "», запрос отклонен"
                Send-Json $resp 403 (@{ data = $null; error = $msg } | ConvertTo-Json -Compress)
                continue
            }
        }

        # Проксирование запроса в OpenCode.
        $target = "http://" + $BackendHost + ":" + $BackendPort + $path + $query
        $fwd = [System.Net.HttpWebRequest]::Create($target)
        $fwd.Method = $req.HttpMethod
        $fwd.Timeout = 600000
        $fwd.ReadWriteTimeout = 600000
        $auth = $req.Headers["Authorization"]
        if ($auth) { $fwd.Headers.Add("Authorization", $auth) }
        $ctype = $req.ContentType
        if ($ctype) { $fwd.ContentType = $ctype }
        $accept = $req.Headers["Accept"]
        if ($accept) { $fwd.Accept = $accept }
        if ($body -and $body.Length -gt 0) {
            $fwd.ContentLength = $body.Length
            $stream = $fwd.GetRequestStream()
            try { $stream.Write($body, 0, $body.Length) } finally { $stream.Close() }
        }
        $back = $null
        try { $back = $fwd.GetResponse() }
        catch [System.Net.WebException] {
            if ($_.Exception.Response) {
                $back = $_.Exception.Response
            } else {
                Write-Log ("backend: " + $_.Exception.Message)
                Send-Json $resp 502 '{"data":null,"error":"[server] сервер OpenCode недоступен"}'
                continue
            }
        }
        $resp.StatusCode = [int]$back.StatusCode
        $backType = $back.ContentType
        if ($backType) { $resp.ContentType = $backType }
        $respBytes = $null
        $rs = $back.GetResponseStream()
        $ms = New-Object System.IO.MemoryStream
        $rs.CopyTo($ms)
        $rs.Close()
        $back.Close()
        $respBytes = $ms.ToArray()
        $resp.ContentLength64 = $respBytes.Length
        $resp.OutputStream.Write($respBytes, 0, $respBytes.Length)
        $resp.Close()
    }
    catch {
        Write-Log ("ошибка запроса " + $req.HttpMethod + " " + $req.Url.AbsolutePath + ": " + $_.Exception.Message)
        try { Send-Json $resp 500 '{"data":null,"error":"[server] внутренняя ошибка привратника"}' } catch { }
    }
}

# Краткое описание функционала файла:
# HTTP-привратник для консоли OpenCode. На каждый запрос перечитывает OCServerRules.md,
# проверяет текст промпта на запрещённые действия (запись на диски, изменяющие команды,
# обход правил) и при нарушении отвечает 403 с сообщением о нарушении. Разрешённые
# запросы проксирует в OpenCode. Отдельная точка /guard/pipeline запускает ocupd.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия: правила, проверка промптов, прокси, конвейер.
# 26.49.2 (03.12.2026) — привратник слушает 4097/4098/4099 и проксирует на 127.0.0.1:5097/5098/5099.
# 26.49.3 (03.12.2026) — общий дневной лог Logs\yyyyMMdd.log с меткой [Guard_<порт>].
# 26.49.4 (03.12.2026) — PID-файл guard_<порт>.pid для остановки прежнего привратника.
# 26.49.5 (03.12.2026) - запись лога с FileShare.ReadWrite: файл читается во время работы.
# 26.49.6 (03.12.2026) - разрешённые пространства: C:, G:, H:, I:, \\server\1CLinkFiles; остальное отклоняется.
# 26.49.7 (03.12.2026) - GET /guard/rules: отдаёт AGENTS.md по пути из Rules\AGENTS.json.
# 26.49.8 (03.12.2026) - запрет вопросов о списке проектов: ответ «я работаю только в рамках 1CLink».
# 26.49.9 (03.12.2026) - /guard/rules добавляет файлы, на которые ссылается AGENTS.md (BaseRules.md).
# 26.49.10 (03.12.2026) - GET /guard/rules/hash для проверки изменений правил.
# 26.49.11 (03.12.2026) - текст правил (Базовые правила (AGENTS.md)) не проверяется правилами.
# 26.49.12 (03.12.2026) - п.1 правил заменяется на 1CLink/\\server\1CLinkFiles; файл ConsoleRules.md для instructions.
# 26.49.13 (03.12.2026) - ConsoleRules без AGENTS.md: только BaseRules.md + указание не читать файлы.
# 26.49.14 (04.12.2026) — путь конвейера обновления исправлен на Handlers\Update\ocupd.cmd.
# 26.49.15 (04.12.2026) - логи перенесены в C:\AI_Work\1CLink\Logs.
# 26.49.16 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
# 26.49.17 (04.12.2026) - метка лога [Guard_<порт>]; папка Handlers\Guard.
# 26.49.18 (04.12.2026) - отметка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.19 (04.12.2026) - файл лога: ГГГГММДД.txt.
# 26.49.20 (04.12.2026) - файл лога: ГГГГММДД.log.
