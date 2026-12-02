# Версия файла: 26.49.3 от 03.12.2026
# Название файла: opencode-console.ps1
# Консольный клиент OpenCode для Windows Server 2012 R2 (без ConPTY).
# Работает через HTTP API сервера OpenCode: сессия -> промпт -> ожидание -> ответ.
param(
    [string]$ServerUrl = "http://192.168.1.69:4097",
    [string]$PasswordFile = "C:\OpenCode\user-srv\password.txt",
    [string]$Model = "opencode-go/deepseek-v4.1-flash",
    [string]$Session = "",
    [string]$Prompt = ""
)

$ErrorActionPreference = "Stop"
try { chcp 65001 | Out-Null } catch { }
try {
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    [Console]::InputEncoding = [Text.Encoding]::UTF8
    $OutputEncoding = [Text.Encoding]::UTF8
} catch { }

# Get-AuthHeader: собирает Basic-заголовок из фиксированного логина opencode и пароля из файла.
function Get-AuthHeader {
    param([string]$File)
    if (-not (Test-Path $File)) { throw "Не найден файл пароля: $File" }
    $pw = (Get-Content $File -Raw).Trim()
    $b64 = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("opencode:$pw"))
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
    return Invoke-RestMethod @params
}

# New-Session: создаёт сессию OpenCode с выбранной моделью; возвращает ID.
function New-Session {
    param([string]$Title = "console")
    if ($Model -notmatch '^([^/]+)/(.+)$') { throw "Модель должна быть в формате provider/model: $Model" }
    $providerID = $Matches[1]
    $modelID = $Matches[2]
    $body = @{ title = $Title; model = @{ providerID = $providerID; id = $modelID } }
    $r = Invoke-Api -Method Post -Path "/api/session" -Body $body
    return $r.data.id
}

# Send-Prompt: отправляет текст в сессию, ждёт завершения и возвращает текст ответа ассистента.
function Send-Prompt {
    param([string]$SessionID, [string]$Text)
    $null = Invoke-Api -Method Post -Path "/api/session/$SessionID/prompt" -Body @{ text = $Text }
    $null = Invoke-Api -Method Post -Path "/api/experimental/session/$SessionID/wait"
    $r = Invoke-Api -Method Get -Path "/api/session/$SessionID/message?type=assistant&order=desc&limit=1"
    if (-not $r.data -or $r.data.Count -eq 0) { return "(пустой ответ)" }
    $parts = @()
    foreach ($item in $r.data[0].content) {
        if ($item.type -eq "text" -and $item.text) { $parts += $item.text }
    }
    return ($parts -join "`n")
}

# Show-Help: краткая справка по командам консоли.
function Show-Help {
    Write-Host "Команды: /new — новая сессия; /model provider/model — сменить модель; /id — ID сессии; /help; /exit"
}

$script:Headers = Get-AuthHeader -File $PasswordFile
if (-not $Session) { $Session = New-Session }

if ($Prompt) {
    Write-Output (Send-Prompt -SessionID $Session -Text $Prompt)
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
        Write-Host ("Ошибка: " + $_.Exception.Message) -ForegroundColor Red
    }
}

# Краткое описание функционала файла:
# Консольный клиент OpenCode для Server 2012 R2: Basic-авторизация по паролю из файла,
# создание сессии с моделью, отправка промпта, ожидание ответа и вывод текста ассистента.
# Команды: /new, /model, /id, /help, /exit. Работает без ConPTY, только через HTTP API.
#
# Лог изменений:
# 26.49.3 (03.12.2026) — первая версия: сессии, промпты, команды, UTF-8, режим -Prompt.
