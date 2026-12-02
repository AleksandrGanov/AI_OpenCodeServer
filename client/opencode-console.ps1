# Версия файла: 26.49.10 от 03.12.2026
# Название файла: opencode-console.ps1
# Консольный клиент OpenCode для Windows Server 2012 R2 (без ConPTY).
# Работает через HTTP API сервера OpenCode: сессия -> промпт -> ожидание -> ответ.
# Код профиля хранится зашифрованным DPAPI в %LOCALAPPDATA%\OpenCode\secrets\<профиль>.cred.
param(
    [ValidateSet("Ganov", "1cUser", "Confaster")]
    [string]$Profile = "Ganov",
    [string]$ServerUrl = "",
    [string]$PasswordFile = "",
    [string]$Password = "",
    [string]$Model = "opencode-go/deepseek-v4.1-flash",
    [string]$Session = "",
    [string]$Prompt = "",
    [switch]$Reset
)

$ErrorActionPreference = "Stop"
$profilePorts = @{ "Ganov" = 4097; "1cUser" = 4098; "Confaster" = 4099 }
if (-not $ServerUrl) { $ServerUrl = "http://192.168.1.69:$($profilePorts[$Profile])" }
$credDir = Join-Path $env:LOCALAPPDATA "OpenCode\secrets"
$credFile = Join-Path $credDir "$Profile.cred"
$logDir = "H:\1CLink\CLI\Logs"
if (-not (Test-Path "H:\1CLink\CLI")) { $logDir = Join-Path $PSScriptRoot "Logs" }
$script:LogCleaned = $false
try { chcp 65001 | Out-Null } catch { }
try {
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    [Console]::InputEncoding = [Text.Encoding]::UTF8
    $OutputEncoding = [Text.Encoding]::UTF8
} catch { }

# Write-Log: пишет строку в общий дневной лог H:\1CLink\CLI\Logs\yyyyMMdd_log.txt;
# все пользователи пишут в один файл; файлы старше 30 дней удаляются.
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    try {
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }
        $file = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + "_log.txt")
        $line = "{0} [{1}] [{2}] {3}" -f (Get-Date).ToString("yyyy-MM-dd HH:mm:ss"), $env:USERNAME, $Level, $Message
        for ($i = 0; $i -lt 5; $i++) {
            try { Add-Content -Path $file -Value $line -Encoding UTF8 -ErrorAction Stop; break }
            catch { Start-Sleep -Milliseconds 100 }
        }
        if (-not $script:LogCleaned) {
            $script:LogCleaned = $true
            Get-ChildItem $logDir -Filter "*_log.txt" -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }
    } catch { }
}

trap {
    Write-Log ("FATAL: " + $_.Exception.ToString()) "ERROR"
    Write-Log ("STACK: " + $_.ScriptStackTrace) "ERROR"
    Write-Host ("Ошибка: " + $_.Exception.Message) -ForegroundColor Red
    exit 1
}

Write-Log "старт: профиль=$Profile; сервер=$ServerUrl; модель=$Model; пользователь=$env:USERNAME"

# Get-Password: возвращает код профиля. Приоритет: -Password, -PasswordFile,
# сохранённый DPAPI-файл %LOCALAPPDATA%\OpenCode\secrets\<профиль>.cred, затем запрос и сохранение.
function Get-Password {
    if ($Password) { Write-Log "код: параметр -Password"; return $Password }
    if ($PasswordFile) {
        Write-Log "код: файл $PasswordFile"
        if (-not (Test-Path $PasswordFile)) { throw "Не найден файл пароля: $PasswordFile" }
        return (Get-Content $PasswordFile -Raw).Trim()
    }
    if (-not $Reset -and (Test-Path $credFile)) {
        Write-Log "код: DPAPI $credFile"
        $sec = (Get-Content $credFile -Raw).Trim() | ConvertTo-SecureString
        $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
        try { return [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) }
        finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
    }
    Write-Log "код: запрос у пользователя"
    $sec = Read-Host "Введите код для профиля $Profile" -AsSecureString
    New-Item -ItemType Directory -Force -Path $credDir | Out-Null
    [IO.File]::WriteAllText($credFile, ($sec | ConvertFrom-SecureString), [Text.Encoding]::ASCII)
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringAuto($bstr) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr) }
}

# Get-AuthHeader: собирает Basic-заголовок из фиксированного логина opencode и кода профиля.
function Get-AuthHeader {
    param([string]$Pw)
    $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$Pw"))
    return @{ Authorization = "Basic $b64" }
}

# Invoke-Api: обёртка над Invoke-RestMethod с заголовком и таймаутом; возвращает объект JSON.
function Invoke-Api {
    param([string]$Method, [string]$Path, $Body = $null)
    $uri = "$ServerUrl$Path"
    $params = @{
        Uri = $uri
        Method = $Method
        Headers = $script:Headers
        TimeoutSec = 600
    }
    if ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Depth 8 -Compress
        $params.ContentType = "application/json; charset=utf-8"
        $params.Body = [Text.Encoding]::UTF8.GetBytes($json)
    }
    try {
        return Invoke-RestMethod @params
    }
    catch {
        Write-Log ("API " + $Method + " " + $Path + ": " + $_.Exception.Message) "ERROR"
        throw
    }
}

# New-Session: создаёт сессию OpenCode с выбранной моделью; возвращает ID.
function New-Session {
    param([string]$Title = "console")
    if ($Model -notmatch '^([^/]+)/(.+)$') { throw "Модель должна быть в формате provider/model: $Model" }
    $providerID = $Matches[1]
    $modelID = $Matches[2]
    $body = @{ title = $Title; model = @{ providerID = $providerID; id = $modelID } }
    $r = Invoke-Api -Method Post -Path "/api/session" -Body $body
    Write-Log ("сессия: " + $r.data.id)
    return $r.data.id
}

# Send-Prompt: отправляет текст в сессию, ждёт завершения и возвращает текст ответа ассистента.
function Send-Prompt {
    param([string]$SessionID, [string]$Text)
    $short = if ($Text.Length -gt 200) { $Text.Substring(0, 200) + "..." } else { $Text }
    Write-Log ("промпт: " + $short)
    $null = Invoke-Api -Method Post -Path "/api/session/$SessionID/prompt" -Body @{ text = $Text }
    $null = Invoke-Api -Method Post -Path "/api/experimental/session/$SessionID/wait"
    $r = Invoke-Api -Method Get -Path "/api/session/$SessionID/message?type=assistant&order=desc&limit=1"
    if (-not $r.data -or $r.data.Count -eq 0) { Write-Log "ответ: пустой"; return "(пустой ответ)" }
    $parts = @()
    foreach ($item in $r.data[0].content) {
        if ($item.type -eq "text" -and $item.text) { $parts += $item.text }
    }
    $answer = ($parts -join "`n")
    Write-Log ("ответ: " + $answer.Length + " симв.")
    return $answer
}

# Show-Help: краткая справка по командам консоли.
function Show-Help {
    Write-Host "Команды: /new — новая сессия; /model provider/model — сменить модель; /id — ID сессии; /help; /exit"
}

$profilePassword = Get-Password
$script:Headers = Get-AuthHeader -Pw $profilePassword
if (-not $Session) { $Session = New-Session }

if ($Prompt) {
    Write-Output (Send-Prompt -SessionID $Session -Text $Prompt)
    Write-Log "выход"
    exit 0
}

Write-Host "OpenCode console"
Write-Host "Сервер: $ServerUrl"
Write-Host "Модель: $Model"
Write-Host "Сессия: $Session"
Show-Help
Write-Host ""

while ($true) {
    Write-Host "> " -NoNewline
    $line = [Console]::ReadLine()
    if ($null -eq $line) { break }
    $line = $line.Trim()
    if ($line.Length -eq 0) { continue }
    if ($line -eq "/exit" -or $line -eq "/quit") { break }
    if ($line -eq "/help") { Show-Help; continue }
    if ($line -eq "/id") { Write-Host $Session; continue }
    if ($line -eq "/new") {
        $Session = New-Session
        Write-Host "Новая сессия: $Session"
        continue
    }
    if ($line -like "/model *") {
        $Model = $line.Substring(7).Trim()
        $Session = New-Session
        Write-Host "Модель: $Model; новая сессия: $Session"
        continue
    }
    try {
        $answer = Send-Prompt -SessionID $Session -Text $line
        Write-Host ""
        Write-Host $answer
        Write-Host ""
    }
    catch {
        Write-Log ("ошибка: " + $_.Exception.ToString()) "ERROR"
        Write-Host ("Ошибка: " + $_.Exception.Message) -ForegroundColor Red
    }
}

Write-Log "выход"

# Краткое описание функционала файла:
# Консольный клиент OpenCode для Server 2012 R2: Basic-авторизация по паролю из файла,
# создание сессии с моделью, отправка промпта, ожидание ответа и вывод текста ассистента.
# Команды: /new, /model, /id, /help, /exit. Работает без ConPTY, только через HTTP API.
#
# Лог изменений:
# 26.49.3 (03.12.2026) — первая версия: сессии, промпты, команды, UTF-8, режим -Prompt.
# 26.49.6 (03.12.2026) — профили Ganov/1cUser/Confaster, DPAPI-хранение кода, -Reset.
# 26.49.9 (03.12.2026) — общий дневной лог Logs\yyyyMMdd_log.txt, хранение 30 дней, trap для фатальных ошибок.
# 26.49.10 (03.12.2026) — запись DPAPI через .NET WriteAllText (на Server 2012 R2 нет Set-Content -NoNewline).
