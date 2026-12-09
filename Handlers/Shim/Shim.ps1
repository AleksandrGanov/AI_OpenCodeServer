# Версия файла: 26.50.1 от 09.12.2026
# Название файла: Shim.ps1
# OpenAI-совместимый шим для Confaster: /v1/models и /v1/chat/completions.
# Каждый запрос обслуживается отдельной сессией OpenCode Confaster (127.0.0.1:5099).
param(
    [int]$Port = 4099,
    [string]$ListenHost = "+",
    [string]$ConfigPath = "C:\AI_Work\1CLink\Handlers\Shim\Shim.json",
    [string]$LogDir = "C:\AI_Work\1CLink\Logs",
    [string]$PasswordFile = "C:\AI_Work\1CLink\Users\Confaster\password.txt"
)

$ErrorActionPreference = "Continue"
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$logFile = Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")
$script:LogCleaned = $false

# Write-Log: строка в общий дневной лог с меткой [Shim].
function Write-Log {
    param([string]$Text)
    $line = "{0} [Shim] {1}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), $Text
    for ($i = 0; $i -lt 3; $i++) {
        $fs = $null
        try {
            $fs = [IO.File]::Open((Join-Path $LogDir ((Get-Date).ToString("yyyyMMdd") + ".log")), [IO.FileMode]::Append, [IO.FileAccess]::Write, [IO.FileShare]::ReadWrite)
            $sw = New-Object IO.StreamWriter($fs, (New-Object Text.UTF8Encoding($true)))
            $sw.WriteLine($line); $sw.Dispose(); break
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

# Get-Config: читает Shim.json (порт, модель по умолчанию, токены пользователей).
function Get-Config {
    if (-not (Test-Path $ConfigPath)) { return $null }
    try { return (Get-Content $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json) } catch { return $null }
}

# Get-BasicPassword: пароль OpenCode Confaster из файла.
function Get-BasicPassword {
    try { return (Get-Content $PasswordFile -Raw).Trim() } catch { return "" }
}

# Get-Token: Bearer-токен из заголовка Authorization.
function Get-Token {
    param($Request)
    $auth = $Request.Headers["Authorization"]
    if (-not $auth) { return "" }
    if ($auth -match '^Bearer\s+(.+)$') { return $Matches[1].Trim() }
    return ""
}

# Find-User: по токену возвращает запись пользователя {name,model} или $null.
function Find-User {
    param($Config, [string]$Token)
    if (-not $Config -or -not $Token) { return $null }
    foreach ($p in $Config.users.PSObject.Properties) {
        if ($p.Value.token -eq $Token) { return [pscustomobject]@{ name = $p.Name; model = [string]$p.Value.model } }
    }
    return $null
}

# Invoke-Backend: HTTP-запрос к OpenCode Confaster; тело читается как UTF-8.
function Invoke-Backend {
    param([string]$Method, [string]$Path, $Body = $null, [int]$TimeoutSec = 200)
    $conf = Get-Config
    $hostName = if ($conf) { [string]$conf.backend } else { "127.0.0.1" }
    $port = if ($conf) { [int]$conf.backendPort } else { 5099 }
    $uri = "http://${hostName}:$port$Path"
    $req = [System.Net.HttpWebRequest]::Create($uri)
    $req.Method = $Method
    $req.Timeout = $TimeoutSec * 1000
    $req.ReadWriteTimeout = $TimeoutSec * 1000
    $req.Accept = "application/json"
    $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:" + (Get-BasicPassword)))
    $req.Headers.Add("Authorization", "Basic $b64")
    if ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Depth 12 -Compress
        $bytes = [Text.Encoding]::UTF8.GetBytes($json)
        $req.ContentType = "application/json; charset=utf-8"
        $req.ContentLength = $bytes.Length
        $rs = $req.GetRequestStream(); $rs.Write($bytes, 0, $bytes.Length); $rs.Close()
    }
    $resp = $req.GetResponse()
    $sr = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
    $text = $sr.ReadToEnd(); $sr.Close(); $resp.Close()
    if (-not $text) { return $null }
    return ($text | ConvertFrom-Json)
}

# Get-ImageDataUrl: скачивает http-картинку и возвращает data: URL (или исходный data: URL).
function Get-ImageDataUrl {
    param([string]$Url)
    if (-not $Url) { return "" }
    if ($Url -like "data:*") { return $Url }
    try {
        $req = [System.Net.HttpWebRequest]::Create($Url)
        $req.Timeout = 30000
        $resp = $req.GetResponse()
        $ms = New-Object IO.MemoryStream
        $resp.GetResponseStream().CopyTo($ms)
        $ct = $resp.ContentType
        $resp.Close()
        if (-not $ct) { $ct = "image/png" }
        return ("data:" + $ct + ";base64," + [Convert]::ToBase64String($ms.ToArray()))
    } catch { return "" }
}

# Convert-Messages: превращает OpenAI messages в text + files для OpenCode.
function Convert-Messages {
    param($Messages)
    $texts = New-Object System.Collections.ArrayList
    $files = New-Object System.Collections.ArrayList
    foreach ($m in @($Messages)) {
        $role = [string]$m.role
        $label = switch ($role) { "system" { "System" } "assistant" { "Assistant" } default { "User" } }
        $content = $m.content
        if ($content -is [string]) {
            [void]$texts.Add($label + ": " + $content)
            continue
        }
        $plain = @()
        foreach ($part in @($content)) {
            $type = [string]$part.type
            if ($type -eq "text") { $plain += [string]$part.text }
            elseif ($type -eq "image_url") {
                $url = if ($part.image_url) { [string]$part.image_url.url } else { "" }
                $data = Get-ImageDataUrl $url
                if ($data) { [void]$files.Add(@{ uri = $data; name = "image" }) }
            }
            elseif ($type -eq "input_image") {
                $data = Get-ImageDataUrl ([string]$part.image_url)
                if ($data) { [void]$files.Add(@{ uri = $data; name = "image" }) }
            }
        }
        if ($plain.Count -gt 0) { [void]$texts.Add($label + ": " + ($plain -join "`n")) }
    }
    return [pscustomobject]@{ text = ($texts -join "`n`n"); files = @($files) }
}

# Get-Model: выбирает модель OpenCode по имени модели OpenAI-запроса.
function Get-Model {
    param($Config, $User, [string]$Requested)
    $fallback = if ($User -and $User.model) { $User.model } elseif ($Config) { [string]$Config.defaultModel } else { "opencode-go/deepseek-v4.1-flash" }
    if (-not $Requested -or $Requested -eq "1clink") { return $fallback }
    if ($Requested -match 'glm') { return "opencode-go/glm-5.3" }
    if ($Requested -match 'deepseek') { return "opencode-go/deepseek-v4.1-flash" }
    return $fallback
}

# New-ChatSession: создаёт сессию Confaster с указанной моделью.
function New-ChatSession {
    param([string]$Model)
    $provider = "opencode-go"; $id = "deepseek-v4.1-flash"
    if ($Model -match '^([^/]+)/(.+)$') { $provider = $Matches[1]; $id = $Matches[2] }
    $r = Invoke-Backend -Method Post -Path "/api/session" -Body @{ title = "confaster"; model = @{ providerID = $provider; id = $id } }
    return $r.data.id
}

# Wait-Answer: ждёт завершения ответа и возвращает текст ассистента.
function Wait-Answer {
    param([string]$SessionID, [int64]$StartMs = 0)
    $start = $StartMs
    if ($start -le 0) { $start = [int64](([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalMilliseconds) }
    $conf = Get-Config
    $limit = if ($conf) { [int]$conf.timeoutSec } else { 180 }
    if ($limit -le 0) { $limit = 180 }
    $deadline = (Get-Date).AddSeconds($limit)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 500
        try {
            $s = Invoke-Backend -Method Get -Path "/api/session/$SessionID" -TimeoutSec 20
            if ($s.data.time.idle -and [int64]$s.data.time.idle -ge $start) { break }
        } catch { }
    }
    $m = Invoke-Backend -Method Get -Path "/api/session/$SessionID/message?type=assistant&order=desc&limit=1" -TimeoutSec 30
    $out = @()
    foreach ($part in @($m.data[0].content)) { if ($part.type -eq "text" -and $part.text) { $out += [string]$part.text } }
    return ($out -join "`n")
}

# Send-Json: ответ JSON с CORS.
function Send-Json {
    param($Response, [int]$Status, [string]$Json)
    $bytes = [Text.Encoding]::UTF8.GetBytes($Json)
    $Response.StatusCode = $Status
    $Response.ContentType = "application/json; charset=utf-8"
    $Response.Headers.Add("Access-Control-Allow-Origin", "*")
    $Response.Headers.Add("Access-Control-Allow-Headers", "Authorization, Content-Type")
    $Response.Headers.Add("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.Close()
}

# Show-Models: список моделей для /v1/models.
function Show-Models {
    return '{"object":"list","data":[{"id":"1clink","object":"model","created":0,"owned_by":"1clink"},{"id":"glm-5.3","object":"model","created":0,"owned_by":"1clink"}]}'
}

$listener = $null
$hostPart = if ($ListenHost -eq "+") { "+" } else { $ListenHost }
foreach ($prefix in @("http://${hostPart}:$Port/")) {
    try {
        $candidate = New-Object System.Net.HttpListener
        $candidate.Prefixes.Add($prefix)
        $candidate.Start()
        $listener = $candidate
        Write-Log ("старт: $prefix -> 127.0.0.1:5099")
        break
    } catch { Write-Log ("не удалось слушать $prefix : " + $_.Exception.Message) }
}
if (-not $listener) { exit 1 }

while ($listener.IsListening) {
    $ctx = $null
    try { $ctx = $listener.GetContext() } catch { break }
    $req = $ctx.Request
    $resp = $ctx.Response
    try {
        $path = $req.Url.AbsolutePath
        if ($req.HttpMethod -eq "OPTIONS") {
            Send-Json $resp 200 '{"ok":true}'
            continue
        }
        $conf = Get-Config
        $user = Find-User $conf (Get-Token $req)
        if (-not $user) {
            Send-Json $resp 401 '{"error":{"message":"invalid api key","type":"invalid_request_error"}}'
            Write-Log ("401 " + $path)
            continue
        }
        if ($req.HttpMethod -eq "GET" -and $path -eq "/v1/models") {
            Send-Json $resp 200 (Show-Models)
            continue
        }
        if ($req.HttpMethod -eq "POST" -and $path -eq "/v1/chat/completions") {
            $bodyBytes = New-Object IO.MemoryStream
            $req.InputStream.CopyTo($bodyBytes)
            $jsonText = [Text.Encoding]::UTF8.GetString($bodyBytes.ToArray())
            $body = $jsonText | ConvertFrom-Json
            $model = Get-Model $conf $user ([string]$body.model)
            $data = Convert-Messages $body.messages
            $session = New-ChatSession $model
            Write-Log ("запрос: user=" + $user.name + " model=" + $model + " text=" + $data.text.Length + " files=" + $data.files.Count)
            $prompt = @{ text = $data.text }
            if ($data.files.Count -gt 0) { $prompt.files = $data.files }
            $startMs = [int64](([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalMilliseconds)
            $null = Invoke-Backend -Method Post -Path "/api/session/$session/prompt" -Body $prompt
            $answer = Wait-Answer $session $startMs
            try { $null = Invoke-Backend -Method Delete -Path "/api/session/$session" -TimeoutSec 20 } catch { }
            $created = [int64](([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalSeconds)
            $id = "chatcmpl-" + [guid]::NewGuid().ToString("N").Substring(0, 24)
            $result = @{
                id = $id; object = "chat.completion"; created = $created; model = [string]$body.model
                choices = @(@{ index = 0; message = @{ role = "assistant"; content = $answer }; finish_reason = "stop" })
                usage = @{ prompt_tokens = 0; completion_tokens = 0; total_tokens = 0 }
            } | ConvertTo-Json -Depth 8 -Compress
            Send-Json $resp 200 $result
            Write-Log ("ответ: " + $answer.Length + " символов")
            continue
        }
        Send-Json $resp 404 '{"error":{"message":"not found"}}'
    }
    catch {
        Write-Log ("ошибка: " + $_.Exception.Message)
        try { Send-Json $resp 500 (@{ error = @{ message = $_.Exception.Message } } | ConvertTo-Json -Compress) } catch { }
    }
}

# Краткое описание функционала файла:
# OpenAI-совместимый шим для Confaster. Слушает 4099, проверяет Bearer-токен по Shim.json,
# каждый запрос /v1/chat/completions обслуживает отдельной сессией OpenCode Confaster
# (127.0.0.1:5099), поддерживает текст и изображения (image_url → data: URL во files).
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия: /v1/models, /v1/chat/completions, текст и картинки.
# 26.49.2 (04.12.2026) - логи перенесены в C:\AI_Work\1CLink\Logs.
# 26.49.3 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
# 26.49.4 (04.12.2026) - метка лога [Shim].
# 26.49.5 (04.12.2026) - отметка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.6 (04.12.2026) - файл лога: ГГГГММДД.txt.
# 26.49.7 (04.12.2026) - файл лога: ГГГГММДД.log.
