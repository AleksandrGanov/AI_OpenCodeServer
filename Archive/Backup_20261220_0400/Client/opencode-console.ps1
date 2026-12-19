# Версия файла: 26.51.3 от 20.12.2026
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
    [string]$Model = "",
    [string]$Session = "",
    [string]$Prompt = "",
    [switch]$Reset
)

$ErrorActionPreference = "Stop"
$script:AnswerColor = [ConsoleColor]::White
$consoleVersion = "26.51.1"
try { $vh = Get-Content $PSCommandPath -TotalCount 1 -ErrorAction Stop; if ($vh -match '(\d+\.\d+\.\d+)') { $consoleVersion = $Matches[1] } } catch { }
$profilePorts = @{ "Ganov" = 4097; "1cUser" = 4098; "Confaster" = 4099 }
if (-not $ServerUrl) { $ServerUrl = "http://192.168.1.69:$($profilePorts[$Profile])" }
$credDir = Join-Path $env:LOCALAPPDATA "OpenCode\secrets"
$credFile = Join-Path $credDir "$Profile.cred"
$logDir = "H:\1CLink\Logs"
if (-not (Test-Path "H:\1CLink")) { $logDir = Join-Path (Split-Path -Parent $PSScriptRoot) "Logs" }
$script:LogCleaned = $false
try { chcp 65001 | Out-Null } catch { }
try {
    [Console]::OutputEncoding = [Text.Encoding]::UTF8
    [Console]::InputEncoding = [Text.Encoding]::UTF8
    $OutputEncoding = [Text.Encoding]::UTF8
} catch { }

# Write-Log: пишет строку в общий дневной лог H:\1CLink\Logs\ГГГГММДД.log;
# все пользователи пишут в один файл; файлы старше 30 дней удаляются.
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    try {
        if (-not (Test-Path $logDir)) { New-Item -ItemType Directory -Force -Path $logDir | Out-Null }
        $file = Join-Path $logDir ((Get-Date).ToString("yyyyMMdd") + ".log")
        $line = "{0} [{1}] [{2}] {3}" -f (Get-Date).ToString("dd.MM.yyyy HH:mm:ss"), "Client", $Level, $Message
        for ($i = 0; $i -lt 5; $i++) {
            try { Add-Content -Path $file -Value $line -Encoding UTF8 -ErrorAction Stop; break }
            catch { Start-Sleep -Milliseconds 100 }
        }
        if (-not $script:LogCleaned) {
            $script:LogCleaned = $true
            Get-ChildItem $logDir -Filter "*.log" -ErrorAction SilentlyContinue |
                Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }
    } catch { }
}

trap {
    Write-Log ("FATAL: " + $_.Exception.ToString()) "ERROR"
    Write-Log ("STACK: " + $_.ScriptStackTrace) "ERROR"
    Write-Host ("Ошибка: " + $_.Exception.Message) -ForegroundColor Red
    Write-Host "Подробности в H:\1CLink\Logs\ГГГГММДД.log" -ForegroundColor Yellow
    Write-Host "Нажмите Enter для выхода..." -ForegroundColor Yellow
    try { Read-Host | Out-Null } catch { Start-Sleep -Seconds 15 }
    exit 1
}

Write-Log "старт: профиль=$Profile; сервер=$ServerUrl; модель=$Model; пользователь=$env:USERNAME"

# --- Контекст баз 1С (Bases.json) -------------------------------------------
$script:BasesConfigPath = ""
$script:CurrentBasesConfig = $null
$script:SelectedBaseName = ""

function Get-BasesConfigPath {
    $candidates = @()
    if ($env:CLI_BASES_CONFIG) { $candidates += $env:CLI_BASES_CONFIG }
    $candidates += "C:\AIWork\1CLink\Conf\Bases.json"
    $parent = if ($PSScriptRoot) { Split-Path -Parent $PSScriptRoot } else { "C:\AIWork\1CLink" }
    $candidates += (Join-Path $parent "Conf\Bases.json")
    foreach ($c in $candidates) { if ($c -and (Test-Path -LiteralPath $c)) { return $c } }
    return "C:\AIWork\1CLink\Conf\Bases.json"
}

function Load-BasesConfig {
    $script:BasesConfigPath = Get-BasesConfigPath
    if (-not (Test-Path -LiteralPath $script:BasesConfigPath)) { return $null }
    try {
        return ([IO.File]::ReadAllText($script:BasesConfigPath, [Text.Encoding]::UTF8) | ConvertFrom-Json)
    } catch {
        Write-Log ("Bases.json: ошибка чтения: " + $_.Exception.Message) "ERROR"
        return $null
    }
}

function Save-BasesConfig {
    param($Config)
    if (-not $script:BasesConfigPath) { return }
    $tmp = $script:BasesConfigPath + ".tmp"
    try {
        $json = ($Config | ConvertTo-Json -Depth 12) + "`n"
        [IO.File]::WriteAllText($tmp, $json, (New-Object Text.UTF8Encoding($true)))
        try { [IO.File]::Replace($tmp, $script:BasesConfigPath, $null) }
        catch {
            [IO.File]::WriteAllText($script:BasesConfigPath, $json, (New-Object Text.UTF8Encoding($true)))
            Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        }
    } catch {
        Write-Log ("Bases.json: ошибка записи: " + $_.Exception.Message) "WARN"
        try { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue } catch { }
    }
}

function ConvertTo-BaseKey {
    param([string]$Text)
    if (-not $Text) { return "" }
    $map = @{
        'а'='a'; 'б'='b'; 'в'='v'; 'г'='g'; 'д'='d'; 'е'='e'; 'ё'='e'; 'ж'='zh'; 'з'='z';
        'и'='i'; 'й'='i'; 'к'='k'; 'л'='l'; 'м'='m'; 'н'='n'; 'о'='o'; 'п'='p'; 'р'='r';
        'с'='s'; 'т'='t'; 'у'='u'; 'ф'='f'; 'х'='h'; 'ц'='c'; 'ч'='ch'; 'ш'='sh'; 'щ'='sh';
        'ъ'=''; 'ы'='y'; 'ь'=''; 'э'='e'; 'ю'='u'; 'я'='ya'
    }
    $sb = New-Object Text.StringBuilder
    foreach ($ch in $Text.ToLowerInvariant().ToCharArray()) {
        $key = [string]$ch
        if ($map.ContainsKey($key)) { [void]$sb.Append($map[$key]) }
        elseif ($ch -match '[a-z0-9]') { [void]$sb.Append($ch) }
    }
    return $sb.ToString()
}

function Get-CurrentWindowsUserNames {
    $names = @()
    if ($env:USERNAME) { $names += $env:USERNAME }
    try {
        $who = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        if ($who) { $names += $who; $names += (($who -split '\\')[-1]) }
    } catch { }
    return @($names | Where-Object { $_ } | Select-Object -Unique)
}

function Find-ProfileForCurrentUser {
    param($BaseObj)
    $users = @(Get-CurrentWindowsUserNames)
    foreach ($pp in $BaseObj.profiles.PSObject.Properties) {
        $prof = $pp.Value
        foreach ($wu in @($prof.windowsUsers)) {
            if (-not $wu) { continue }
            foreach ($u in $users) {
                if ([string]$wu -ieq [string]$u) { return $pp.Name }
            }
        }
    }
    return ""
}

function Resolve-MentionedBases {
    param([string]$Text, $Config)
    $found = @()
    if (-not $Text -or -not $Config -or -not $Config.bases) { return $found }
    $normText = ConvertTo-BaseKey $Text
    if (-not $normText) { return $found }
    foreach ($bp in $Config.bases.PSObject.Properties) {
        $base = $bp.Value
        $names = @($bp.Name)
        if ($base.name) { $names += [string]$base.name }
        if ($base.aliases) { $names += @($base.aliases) }
        foreach ($n in $names) {
            $key = ConvertTo-BaseKey $n
            if ($key.Length -ge 3 -and $normText.Contains($key)) { $found += $bp.Name; break }
        }
    }
    return @($found | Select-Object -Unique)
}

function Get-NormalizedPath {
    param([string]$Path)
    if (-not $Path) { return "" }
    return ($Path.Trim() -replace '^\\\\\?\\', '').TrimEnd('\').ToLowerInvariant()
}

function Sync-BaseProfilePath {
    param($ProfileObj, [string]$BaseName, [string]$ProfileName)
    $oldPath = [string]$ProfileObj.path
    $api = ([string]$ProfileObj.api).TrimEnd('/')
    if (-not $api) { return @{ Path = $oldPath; FromApi = $false; ApiState = "API не задан" } }
    try {
        $resp = Invoke-WebRequest -Uri ($api + '/local/info') -UseBasicParsing -TimeoutSec 3
        if ($resp.StatusCode -ne 200) { throw ("HTTP " + $resp.StatusCode) }
        $data = $resp.Content | ConvertFrom-Json
        $apiPath = ""
        foreach ($prop in @('path', 'basePath', 'dataPath', 'infobasePath')) {
            if ($data.PSObject.Properties.Name -contains $prop -and $data.$prop) { $apiPath = [string]$data.$prop; break }
        }
        if (-not $apiPath -and ($data.PSObject.Properties.Name -contains 'Путь')) { $apiPath = [string]$data.Путь }
        if ($apiPath) {
            if ((Get-NormalizedPath $apiPath) -ne (Get-NormalizedPath $oldPath)) {
                Write-Log ("База " + $BaseName + "/" + $ProfileName + ": путь из API отличается (" + $oldPath + " -> " + $apiPath + "), обновляю Bases.json") "WARN"
                $ProfileObj.path = $apiPath
                $ProfileObj | Add-Member -Force -NotePropertyName pathUpdatedUtc -NotePropertyValue ((Get-Date).ToUniversalTime().ToString("yyyy-MM-ddTHH:mm:ssZ"))
                if ($script:CurrentBasesConfig) { Save-BasesConfig -Config $script:CurrentBasesConfig }
                return @{ Path = $apiPath; FromApi = $true; ApiState = "путь проверен API" }
            }
            return @{ Path = [string]$ProfileObj.path; FromApi = $true; ApiState = "путь проверен API" }
        }
        Write-Log ("База " + $BaseName + "/" + $ProfileName + ": /local/info не вернул путь, использую Bases.json") "WARN"
        return @{ Path = $oldPath; FromApi = $false; ApiState = "API не вернул путь" }
    } catch {
        Write-Log ("База " + $BaseName + "/" + $ProfileName + ": /local/info недоступен (" + $_.Exception.Message + "), использую путь из Bases.json") "WARN"
        return @{ Path = $oldPath; FromApi = $false; ApiState = "API недоступен" }
    }
}

function Initialize-BaseSelection {
    $cfg = Load-BasesConfig
    if (-not $cfg -or -not $cfg.bases) { return }
    $script:CurrentBasesConfig = $cfg
    $names = @($cfg.bases.PSObject.Properties | ForEach-Object { $_.Name })
    if ($names.Count -gt 0 -and (-not $script:SelectedBaseName -or ($names -notcontains $script:SelectedBaseName))) {
        $script:SelectedBaseName = $names[0]
    }
}

function Get-CurrentBaseProfileName {
    $cfg = $script:CurrentBasesConfig
    if (-not $cfg -or -not $script:SelectedBaseName) { return "" }
    $base = $cfg.bases.$($script:SelectedBaseName)
    if (-not $base) { return "" }
    return (Find-ProfileForCurrentUser -BaseObj $base)
}

function Get-BaseStatusLine {
    $prof = Get-CurrentBaseProfileName
    if ($script:SelectedBaseName) {
        if ($prof) { return ("База 1С: " + $script:SelectedBaseName + " (профиль " + $prof + ", пользователь " + $env:USERNAME + ")") }
        return ("База 1С: " + $script:SelectedBaseName + " (профиль для пользователя " + $env:USERNAME + " не найден)")
    }
    return "База 1С: не выбрана"
}

function Get-BaseContextBlock {
    param([string]$Text)
    $cfg = Load-BasesConfig
    if (-not $cfg -or -not $cfg.bases) {
        return ("[Контекст баз 1С: консоль не нашла Bases.json; пользователь Windows: " + $env:USERNAME + ". На стороне OpenCode прочитай C:\AIWork\1CLink\Conf\Bases.json, определи профиль по windowsUsers и базу по упоминанию и действуй по скиллу 1cbase-context.]")
    }
    $script:CurrentBasesConfig = $cfg
    $names = @($cfg.bases.PSObject.Properties | ForEach-Object { $_.Name })
    if ($names.Count -eq 0) { return "" }
    $mentioned = @(Resolve-MentionedBases -Text $Text -Config $cfg)
    if ($mentioned.Count -gt 0) { $chosen = $mentioned }
    elseif ($script:SelectedBaseName -and ($names -contains $script:SelectedBaseName)) { $chosen = @($script:SelectedBaseName) }
    else { $chosen = @($names[0]) }
    $lines = @()
    $lines += ("[Контекст баз 1С определён консолью. Пользователь Windows: " + $env:USERNAME + ". Путь и API уже подставлены консолью; не спрашивай их у пользователя, используй этот блок и скилл 1cbase-context.]")
    foreach ($bn in $chosen) {
        $base = $cfg.bases.$bn
        if (-not $base) { continue }
        $profName = Find-ProfileForCurrentUser -BaseObj $base
        if (-not $profName) {
            $lines += ("- База " + $bn + ": профиль для пользователя " + $env:USERNAME + " не найден в Bases.json")
            continue
        }
        $prof = $base.profiles.$profName
        $sync = Sync-BaseProfilePath -ProfileObj $prof -BaseName $bn -ProfileName $profName
        $entry = [ordered]@{
            base = $bn; profile = $profName; api = [string]$prof.api; path = $sync.Path;
            pathFromApi = $sync.FromApi; apiState = $sync.ApiState; windowsUser = $env:USERNAME
        }
        $lines += ("- " + ($entry | ConvertTo-Json -Compress -Depth 4))
    }
    return ($lines -join "`n")
}

function Show-BaseSelection {
    $cfg = Load-BasesConfig
    if (-not $cfg -or -not $cfg.bases) { Write-Host "Bases.json не найден или пуст" -ForegroundColor Yellow; return }
    $script:CurrentBasesConfig = $cfg
    $names = @($cfg.bases.PSObject.Properties | ForEach-Object { $_.Name })
    $script:BaseSelectionNames = $names
    Write-Host "Доступные dev-базы 1С:" -ForegroundColor Cyan
    for ($i = 0; $i -lt $names.Count; $i++) {
        $bn = $names[$i]
        $prof = Find-ProfileForCurrentUser -BaseObj $cfg.bases.$bn
        $mark = if ($bn -eq $script:SelectedBaseName) { "*" } else { " " }
        $pinfo = if ($prof) { "профиль " + $prof } else { "профиль для пользователя " + $env:USERNAME + " не найден" }
        Write-Host (" {0} {1}. {2} ({3})" -f $mark, ($i + 1), $bn, $pinfo) -ForegroundColor Gray
    }
    $sel = Read-Host "Выбери номер базы"
    if ($sel -match '^\d+$') {
        $idx = [int]$sel - 1
        if ($idx -ge 0 -and $idx -lt $names.Count) {
            $script:SelectedBaseName = $names[$idx]
            Write-Host ("Выбрана база: " + $script:SelectedBaseName) -ForegroundColor Green
            Write-Log ("Выбрана база: " + $script:SelectedBaseName) "INFO"
        }
    }
}

# Ensure-CliPath: добавляет папку CLI в PATH пользователя (реестр) и в PATH текущего
# процесса, чтобы команда ocrst работала без ".\" сразу после выхода из консоли и в
# следующих запусках. Повторно папка не добавляется.
function Ensure-CliPath {
    $dir = if ($PSScriptRoot) { $PSScriptRoot } else { "H:\1CLink\CLI" }
    if (-not (Test-Path $dir)) { return }
    $dir = (Resolve-Path $dir).Path.TrimEnd('\')
    $same = { param($p) $p.TrimEnd('\') -ieq $dir }
    $inProcess = @($env:Path -split ';' | Where-Object { $_ -and (& $same $_) }).Count -gt 0
    if (-not $inProcess) { $env:Path = ($env:Path.TrimEnd(';') + ';' + $dir) }
    try {
        $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        $parts = @($userPath -split ';' | Where-Object { $_ })
        $present = @($parts | Where-Object { & $same $_ }).Count -gt 0
        if (-not $present) {
            [Environment]::SetEnvironmentVariable('Path', ((@($parts) + $dir) -join ';'), 'User')
            Write-Log ("PATH: добавлена папка " + $dir)
        }
    }
    catch { Write-Log ("PATH: ошибка записи " + $_.Exception.Message) "ERROR" }
}
Ensure-CliPath

# Install-CloseCountdown: перехватывает закрытие окна крестиком и показывает
# обратный отсчёт «закрываюсь N с...», чтобы было видно, что консоль завершается.
# Реализовано в C#, потому что обработчик вызывается в отдельном потоке без runspace.
$script:CloseCountdownSource = @'
using System;
using System.Runtime.InteropServices;
using System.Threading;

public static class OCCloseCountdown
{
    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleCtrlHandler(HandlerRoutine HandlerRoutine, bool Add);

    private delegate bool HandlerRoutine(uint CtrlType);
    private static HandlerRoutine _handler;
    private static int _seconds = 3;

    public static bool Install(int seconds)
    {
        _seconds = seconds;
        _handler = new HandlerRoutine(OnCtrl);
        return SetConsoleCtrlHandler(_handler, true);
    }

    private static bool OnCtrl(uint ctrlType)
    {
        if (ctrlType == 2)
        {
            for (int i = _seconds; i >= 1; i--)
            {
                try
                {
                    Console.ForegroundColor = ConsoleColor.Yellow;
                    Console.Write("\r  закрываюсь " + i + " с... ");
                    Console.ResetColor();
                }
                catch { }
                Thread.Sleep(1000);
            }
            try { Console.WriteLine(); } catch { }
        }
        return false;
    }
}
'@

# Install-CloseCountdown: регистрирует обработчик закрытия окна.
function Install-CloseCountdown {
    param([int]$Seconds = 3)
    try {
        if (-not ("OCCloseCountdown" -as [type])) {
            Add-Type -TypeDefinition $script:CloseCountdownSource -Language CSharp -ErrorAction Stop
        }
        [void][OCCloseCountdown]::Install($Seconds)
        Write-Log "перехват закрытия окна: отсчёт $Seconds с"
    }
    catch { Write-Log ("перехват закрытия окна: " + $_.Exception.Message) "ERROR" }
}
if (-not $Prompt) { Install-CloseCountdown -Seconds 3 }

# Единые параметры окна: шрифт, размеры, цвета, QuickEdit/InsertMode, позиция.
# CliConf.json: размеры окна конкретного пользователя рядом с консолью.
$script:CliConfDir = if ($PSScriptRoot) { $PSScriptRoot } else { "H:\1CLink\CLI" }
$script:CliConfPath = Join-Path $script:CliConfDir "CliConf.json"

# Get-CliSize: возвращает сохранённые размеры пользователя или $null.
function Get-CliSize {
    param([string]$Name)
    if (-not (Test-Path $script:CliConfPath)) { return $null }
    try {
        $j = Get-Content $script:CliConfPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $e = $j.users.$Name
        if ($e) { return $e }
    } catch { }
    return $null
}

# Save-CliSize: сохраняет текущие размеры окна пользователя в CliConf.json.
function Save-CliSize {
    try {
        $obj = $null
        if (Test-Path $script:CliConfPath) { $obj = Get-Content $script:CliConfPath -Raw -Encoding UTF8 | ConvertFrom-Json }
        if (-not $obj) { $obj = [pscustomobject]@{} }
        if (-not $obj.users) { $obj | Add-Member -Force -NotePropertyName users -NotePropertyValue ([pscustomobject]@{}) }
        $ws = $host.UI.RawUI.WindowSize
        $bs = $host.UI.RawUI.BufferSize
        $val = [pscustomobject]@{ width = [Math]::Max(140, [int]$ws.Width); height = [Math]::Max(50, [int]$ws.Height); bufferHeight = [int]$bs.Height; fontHeight = [int]$script:FontHeightUsed }
        $obj.users | Add-Member -Force -NotePropertyName $env:USERNAME -NotePropertyValue $val
        [IO.File]::WriteAllText($script:CliConfPath, ($obj | ConvertTo-Json -Depth 6), (New-Object Text.UTF8Encoding($false)))
    } catch { }
}
$defaultsDir = if ($PSScriptRoot) { $PSScriptRoot } else { "H:\1CLink\CLI" }
$defaultsScript = Join-Path $defaultsDir "console-defaults.ps1"
if (Test-Path $defaultsScript) {
    . $defaultsScript
    $showCodeScript = Join-Path $defaultsDir "show-code.ps1"
    if (Test-Path $showCodeScript) { . $showCodeScript }
    if (-not $Prompt) {
        $sz = Get-CliSize $env:USERNAME
        if ($sz -and [int]$sz.width -ge 140 -and [int]$sz.height -ge 50) { Set-ConsoleLayout -Width ([int]$sz.width) -Height ([int]$sz.height) -FontHeight ([int]$sz.fontHeight) -BufferHeight ([int]$sz.bufferHeight) }
        else { Set-ConsoleLayout -Width 140 -Height 50 -FontHeight 14 }
        $fact = 0
        try { $fact = [OCConsoleFont]::GetColumns() } catch { }
        Write-Log ("окно: " + $script:WindowWidthUsed + "x" + $script:WindowHeightUsed + ", шрифт " + $script:FontHeightUsed + ", фактически колонок " + $fact + ", экран до " + $script:MaxColsUsed + "x" + $script:MaxRowsUsed)
    }
}
else {
    Write-Log "console-defaults.ps1 не найден" "ERROR"
}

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

# Invoke-Api: HTTP-запрос к серверу через HttpWebRequest; тело ответа всегда
# декодируется как UTF-8. Invoke-RestMethod в PowerShell 5.1 ломает кириллицу,
# если сервер отдаёт application/json без charset. Возвращает объект JSON.
function Invoke-Api {
    param([string]$Method, [string]$Path, $Body = $null, [int]$TimeoutSec = 300)
    $uri = "$ServerUrl$Path"
    $req = [System.Net.HttpWebRequest]::Create($uri)
    $req.Method = $Method
    $req.Timeout = $TimeoutSec * 1000
    $req.ReadWriteTimeout = $TimeoutSec * 1000
    $req.Accept = "application/json"
    $req.Headers.Add("Authorization", $script:Headers.Authorization)
    if ($null -ne $Body) {
        $json = $Body | ConvertTo-Json -Depth 8 -Compress
        $bytes = [Text.Encoding]::UTF8.GetBytes($json)
        $req.ContentType = "application/json; charset=utf-8"
        $req.ContentLength = $bytes.Length
        $rs = $req.GetRequestStream()
        try { $rs.Write($bytes, 0, $bytes.Length) } finally { $rs.Close() }
    }
    $resp = $null
    try {
        $resp = $req.GetResponse()
    }
    catch [System.Net.WebException] {
        $msg = $_.Exception.Message
        $detail = ""
        try {
            if ($_.Exception.Response) {
                $er = New-Object IO.StreamReader($_.Exception.Response.GetResponseStream(), [Text.Encoding]::UTF8)
                $detail = $er.ReadToEnd(); $er.Close()
            }
        } catch { }
        try {
            if ($detail) {
                $j = $detail | ConvertFrom-Json
                if ($j.error) { $msg = [string]$j.error } else { $msg = $msg + " " + $detail }
            }
        } catch { if ($detail) { $msg = $msg + " " + $detail } }
        Write-Log ("API " + $Method + " " + $Path + ": " + $msg) "ERROR"
        throw (New-Object System.Exception($msg))
    }
    $text = ""
    try {
        $sr = New-Object IO.StreamReader($resp.GetResponseStream(), [Text.Encoding]::UTF8)
        $text = $sr.ReadToEnd()
        $sr.Close()
    }
    finally { if ($resp) { $resp.Close() } }
    if (-not $text) { return $null }
    return ($text | ConvertFrom-Json)
}

# New-Session: создаёт сессию OpenCode с выбранной моделью; возвращает ID.
function New-Session {
    param([string]$Title = "console")
    $body = @{ title = $Title }
    if ($Model) {
        if ($Model -notmatch '^([^/]+)/(.+)$') { throw "Модель должна быть в формате provider/model: $Model" }
        $providerID = $Matches[1]
        $modelID = $Matches[2]
        $body.model = @{ providerID = $providerID; id = $modelID }
    }
    $r = Invoke-Api -Method Post -Path "/api/session" -Body $body
    Write-Log ("сессия: " + $r.data.id)
    return $r.data.id
}

# Get-Models: возвращает включённые чат-модели сервера (с учётом серверного allowlist).
function Get-Models {
    $r = Invoke-Api -Method Get -Path "/api/model"
    return @($r.data | Where-Object { $_.type -eq "chat" -and $_.enabled -ne $false })
}

# Show-Models: печатает нумерованный список доступных моделей; с -Return возвращает массив.
function Show-Models {
    param([switch]$Return)
    $models = @(Get-Models)
    if ($models.Count -eq 0) { Write-Host "Моделей нет"; if ($Return) { return @() }; return }
    for ($i = 0; $i -lt $models.Count; $i++) {
        $m = $models[$i]
        Write-Host ("  {0}. {1}/{2}  {3}" -f ($i + 1), $m.providerID, $m.modelID, $m.name)
    }
    if ($Return) { return $models }
}

# Select-Model: показывает модели, читает номер и возвращает provider/model или $null.
function Select-Model {
    $models = @(Show-Models -Return)
    if ($models.Count -eq 0) { return $null }
    $sel = Read-Host "Выберите номер модели"
    $n = 0
    if ([int]::TryParse($sel, [ref]$n) -and $n -ge 1 -and $n -le $models.Count) {
        $m = $models[$n - 1]
        return ("{0}/{1}" -f $m.providerID, $m.modelID)
    }
    Write-Host "Неверный номер" -ForegroundColor Yellow
    return $null
}

# Get-DefaultModel: возвращает модель по умолчанию с сервера в формате provider/model.
function Get-DefaultModel {
    try {
        $r = Invoke-Api -Method Get -Path "/api/model/default"
        if ($r.data) { return ("{0}/{1}" -f $r.data.providerID, $r.data.modelID) }
    } catch { }
    return ""
}

# Show-Notification: показывает уведомление «Ответ готов» на 10 секунд через notify.ps1
# (отдельный процесс, консоль не блокируется). Если notify.ps1 нет — стандартный
# balloon в трее. Дополнительно короткий звуковой сигнал.
$script:TrayIcon = $null
function Show-Notification {
    param([int]$Seconds = 10, [int]$Spent = 0)
    $shown = $false
    try {
        $dir = if ($PSScriptRoot) { $PSScriptRoot } else { "H:\1CLink\CLI" }
        $notify = Join-Path $dir "notify.ps1"
        if (Test-Path $notify) {
            $argLine = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$notify`" -Seconds $Seconds -Spent $Spent"
            Start-Process -FilePath "powershell.exe" -ArgumentList $argLine -WindowStyle Hidden | Out-Null
            $shown = $true
        }
    } catch { }
    if (-not $shown) {
        try {
            if (-not $script:TrayIcon) {
                Add-Type -AssemblyName System.Windows.Forms
                Add-Type -AssemblyName System.Drawing
                $script:TrayIcon = New-Object System.Windows.Forms.NotifyIcon
                $script:TrayIcon.Icon = [System.Drawing.SystemIcons]::Information
                $script:TrayIcon.Text = "OpenCode Console"
                $script:TrayIcon.Visible = $true
            }
            $msg = if ($Spent -gt 0) { "Ответ готов за $Spent с" } else { "Ответ готов" }
            $script:TrayIcon.BalloonTipTitle = "OpenCode"
            $script:TrayIcon.BalloonTipText = $msg
            $script:TrayIcon.ShowBalloonTip(10000)
        } catch { }
    }
    try { [Console]::Beep(800, 150) } catch { }
}

# Get-TextHash: SHA256 текста правил для сравнения с сервером.
function Get-TextHash {
    param([string]$Text)
    if (-not $Text) { return "" }
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        return ([BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($Text))) -replace '-', '').ToLower()
    }
    finally { $sha.Dispose() }
}
# Send-Rules: получает правила и их хэш. Без -Force только запоминает хэш (правила уже
# переданы сервером в контекст сессии). С -Force отправляет правила в текущую сессию.
function Send-Rules {
    param([string]$SessionID, [string]$Caption = "загрузка правил", [switch]$Force)
    $rules = $null
    try {
        $r = Invoke-Api -Method Get -Path "/guard/rules"
        if ($r.data -and $r.data.text) {
            $rules = [pscustomobject]@{ Text = [string]$r.data.text; Path = [string]$r.data.path }
        }
    }
    catch {
        Write-Log ("правила: ошибка получения: " + $_.Exception.Message) "ERROR"
        return $false
    }
    if (-not $rules) {
        Write-Log "правила: сервер не вернул текст" "ERROR"
        return $false
    }
    $script:rulesHash = Get-TextHash -Text $rules.Text
    if (-not $Force) { return $true }
    $prefix = "Базовые правила (AGENTS.md). Обновлённая версия. Обязательны к применению.`nНиже текст:`n`n"
    $start = [int64](([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalMilliseconds)
    try {
        $null = Invoke-Api -Method Post -Path "/api/session/$SessionID/prompt" -Body @{ text = ($prefix + $rules.Text) }
    }
    catch {
        Write-Log ("правила: ошибка отправки: " + $_.Exception.Message) "ERROR"
        Write-Host ("Не удалось передать правила: " + $_.Exception.Message) -ForegroundColor Yellow
        return $false
    }
    $deadline = (Get-Date).AddSeconds(120)
    $tick = 0
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 1000
        $tick++
        $oldColor = [Console]::ForegroundColor
        try { [Console]::ForegroundColor = [ConsoleColor]::DarkGray; [Console]::Write(("`r  {0} {1} с... " -f $Caption, $tick)) }
        finally { [Console]::ForegroundColor = $oldColor }
        try {
            $s = Invoke-Api -Method Get -Path "/api/session/$SessionID"
            if ($s.data.time.idle -and [int64]$s.data.time.idle -ge $start) { break }
        }
        catch { }
    }
    [Console]::Write(("`r" + (" " * 32) + "`r"))
    Write-Log ("правила: отправлены, " + $rules.Text.Length + " символов")
    return $true
}
# Send-Prompt: отправляет текст в сессию, ждёт завершения и возвращает текст ответа ассистента.
# Get-AnswerTimeout: таймаут ожидания ответа; можно задать в CliConf.json (AnswerTimeoutSec), по умолчанию 600 с.
function Get-AnswerTimeout {
    $t = 600
    try {
        if (Test-Path $script:CliConfPath) {
            $c = Get-Content $script:CliConfPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($c.AnswerTimeoutSec) { $t = [int]$c.AnswerTimeoutSec }
        }
    } catch { }
    if ($t -lt 60) { $t = 60 }
    return $t
}

# Test-ServerAlive: быстрый GET /api/info; false — сервер не отвечает.
function Test-ServerAlive {
    try { $null = Invoke-Api -Method Get -Path "/api/info" -TimeoutSec 3; return $true } catch { return $false }
}

# Get-AnswerProgress: длина текста ответа ассистента, созданного после StartMs (0 — ответа ещё нет).
function Get-AnswerProgress {
    param([string]$SessionID, [int64]$StartMs)
    try {
        $r = Invoke-Api -Method Get -Path "/api/session/$SessionID/message?type=assistant&order=desc&limit=1" -TimeoutSec 5
        if (-not $r.data -or $r.data.Count -eq 0) { return 0 }
        $msg = $r.data[0]
        if ($msg.time -and $msg.time.created -and [int64]$msg.time.created -ge $StartMs) {
            $len = 0
            foreach ($it in @($msg.content)) { if ($it.type -eq "text" -and $it.text) { $len += $it.text.Length } }
            return $len
        }
    } catch { }
    return 0
}
function Send-Prompt {
    param([string]$SessionID, [string]$Text)
    Write-Log ("ВВОД: " + $Text)
    $start = [int64](([DateTime]::UtcNow - [DateTime]'1970-01-01').TotalMilliseconds)
    $startTime = Get-Date
    $tick = 0
    $timeout = Get-AnswerTimeout
    $lastLen = 0
    $healthFails = 0
    $baseContext = Get-BaseContextBlock -Text $Text
    $fullText = if ($baseContext) { $baseContext + "`n`n" + $Text } else { $Text }
    try {
        $null = Invoke-Api -Method Post -Path "/api/session/$SessionID/prompt" -Body @{ text = $fullText }
        $deadline = (Get-Date).AddSeconds($timeout)
        while ((Get-Date) -lt $deadline) {
            Start-Sleep -Milliseconds 1000
            $tick++
            if (-not (Test-ServerAlive)) { $healthFails++ } else { $healthFails = 0 }
            $len = Get-AnswerProgress -SessionID $SessionID -StartMs $start
            if ($len -gt 0) { $lastLen = $len }
            if (-not $Prompt) {
                $status = "  Думаю {0} с..." -f $tick
                if ($lastLen -gt 0) { $status = "  Думаю {0} с... (текст ответа: {1} симв.)" -f $tick, $lastLen }
                if ($healthFails -ge 3) { $status = "  Сервер не отвечает {0} с..." -f $tick }
                $oldColor = [Console]::ForegroundColor
                try { [Console]::ForegroundColor = [ConsoleColor]::DarkGray; [Console]::Write("`r" + $status + "   ") }
                finally { [Console]::ForegroundColor = $oldColor }
            }
            if ($healthFails -ge 3) { throw ("сервер не отвечает (нет ответа /api/info " + $tick + " с)") }
            try {
                $s = Invoke-Api -Method Get -Path "/api/session/$SessionID" -TimeoutSec 5
                if ($s.data.time.idle -and [int64]$s.data.time.idle -ge $start) { break }
            }
            catch { }
        }
        if ((Get-Date) -ge $deadline) {
            try { $null = Invoke-Api -Method Post -Path "/api/session/$SessionID/interrupt" -TimeoutSec 15 } catch { }
            if ($lastLen -eq 0) { throw ("модель не ответила за " + $timeout + " с, запрос прерван") }
            Write-Log "ответ получен после таймаута, вывожу"
        }
    }
    catch {
        try { $null = Invoke-Api -Method Post -Path "/api/session/$SessionID/interrupt" -TimeoutSec 30 } catch { }
        Write-Log ("ошибка запроса: " + $_.Exception.Message) "ERROR"
        throw
    }
    finally {
        if ($tick -gt 0 -and -not $Prompt) { [Console]::Write(("`r" + (" " * 70) + "`r")) }
    }
    $r = Invoke-Api -Method Get -Path "/api/session/$SessionID/message?type=assistant&order=desc&limit=1" -TimeoutSec 15
    if (-not $r.data -or $r.data.Count -eq 0) { Write-Log "ответ: пустой"; return "(нет ответа)" }
    $msg = $r.data[0]
    if (-not $msg.time -or -not $msg.time.created -or [int64]$msg.time.created -lt $start) {
        Write-Log "ответ: сообщение не от этого запроса"
        return "(нет ответа)"
    }
    $parts = @()
    foreach ($item in $msg.content) {
        if ($item.type -eq "text" -and $item.text) { $parts += $item.text }
    }
    $answer = ($parts -join "`n")
    $script:LastAnswerSeconds = [int]((Get-Date) - $startTime).TotalSeconds
    Write-Log ("ОТВЕТ: " + $answer)
    if (-not $Prompt) {
        $sec = [int]((Get-Date) - $startTime).TotalSeconds
        Show-Notification -Seconds 10 -Spent $sec
    }
    return $answer
}
# Get-ServerVersion: версия сервера OpenCode из /api/info.
function Get-ServerVersion {
    try { $r = Invoke-Api -Method Get -Path "/api/info"; return $r.version } catch { return "?" }
}

# Show-Banner: логотип, версия консоли и сервера, профиль и модель.
function Show-Banner {
    param([string]$ServerVersion)
    Write-Host ""
    Write-Host "  ___  ____  _____ _   _  ____ ___  ____  _____" -ForegroundColor Cyan
    Write-Host " / _ \|  _ \| ____| \ | |/ ___/ _ \|  _ \| ____|" -ForegroundColor Cyan
    Write-Host "| | | | |_) |  _| |  \| | |  | | | | | | |  _|" -ForegroundColor Cyan
    Write-Host "| |_| |  __/| |___| |\  | |__| |_| | |_| | |___" -ForegroundColor Cyan
    Write-Host " \___/|_|   |_____|_| \_|\____\___/|____/|_____|" -ForegroundColor Cyan
    Write-Host ""
    Write-Host ("  OpenCode Console v{0}  |  Server {1}" -f $consoleVersion, $ServerVersion) -ForegroundColor White
    Write-Host ("  Модель: {0}" -f $displayModel) -ForegroundColor DarkGray
    Write-Host ""
}

# Get-ClipboardText: текст из буфера обмена; Get-Clipboard в PS 5+, иначе Windows.Forms.
function Get-ClipboardText {
    try {
        if (Get-Command Get-Clipboard -ErrorAction SilentlyContinue) { return (Get-Clipboard -Raw) }
    } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        return [Windows.Forms.Clipboard]::GetText()
    } catch { return "" }
}

# Set-ClipboardText: копирует текст в буфер обмена; true при успехе.
function Set-ClipboardText {
    param([string]$Text)
    try {
        if (Get-Command Set-Clipboard -ErrorAction SilentlyContinue) { Set-Clipboard -Value $Text; return $true }
    } catch { }
    try {
        Add-Type -AssemblyName System.Windows.Forms
        [Windows.Forms.Clipboard]::SetText($Text)
        return $true
    } catch { return $false }
}

# Единый нумерованный список команд для старта, /help и /menu.
$script:menuItems = @(
    @{ N = 1; Cmd = "/help";     Text = "/help       справка" },
    @{ N = 2; Cmd = "/models";   Text = "/models     список моделей" },
    @{ N = 3; Cmd = "/getmodel"; Text = "/getmodel   выбрать модель по номеру" },
    @{ N = 4; Cmd = "/exm";      Text = "/exm        выход из меню" },
    @{ N = 5; Cmd = "/clear";    Text = "/clear      очистить экран" },
    @{ N = 6; Cmd = "/pipeline"; Text = "/pipeline   запустить конвейер обновлений" },
    @{ N = 7; Cmd = "/new";      Text = "/new        новая сессия" },
    @{ N = 8; Cmd = "/exit";     Text = "/exit       выход" },
    @{ N = 9; Cmd = "/base";     Text = "/base       выбор базы 1С" }
)
$script:menuMode = $false

# Get-MenuCommand: по номеру пункта возвращает команду или пустую строку.
function Get-MenuCommand {
    param([string]$Number)
    $item = $script:menuItems | Where-Object { $_.N.ToString() -eq $Number } | Select-Object -First 1
    if ($item) { return $item.Cmd }
    return ""
}

# Show-Help: справка с нумерованным списком команд.
function Show-Help {
    Write-Host 'Панель OpenCode. Ввод — после приглашения ">"; ответ — в этом же окне ниже.' -ForegroundColor DarkGray
    Write-Host "↑/↓ - история команд." -ForegroundColor DarkGray
    Write-Host "Ctrl+Enter - новая строка, Enter - отправка сообщения." -ForegroundColor DarkGray
    foreach ($item in $script:menuItems) {
        Write-Host ("  {0,2}. {1}" -f $item.N, $item.Text) -ForegroundColor DarkGray
    }
}

# История команд и построчный ввод с ↑/↓ (без PSReadLine).
$script:rulesHash = ""
$script:cmdHistory = New-Object System.Collections.ArrayList

# Redraw-Input: перерисовывает текущую строку ввода без переноса и без съезда вниз.
function Redraw-Input {
    param([string]$Prompt, [string]$Line)
    $w = [Math]::Max(20, [int][Console]::BufferWidth - 1)
    $text = $Prompt + $Line
    if ($text.Length -gt $w) { $text = $text.Substring($text.Length - $w) }
    $pad = $w - $text.Length
    [Console]::Write("`r" + $text + (" " * $pad) + "`r" + $text)
}
# Clear-InputArea: стирает область многострочного ввода от строки Top до текущей
# и возвращает курсор в начало ввода.
function Clear-InputArea {
    param([int]$Top, [int]$Left)
    try {
        $w = [Math]::Max(20, [int][Console]::BufferWidth - 1)
        $curRow = [Console]::CursorTop
        for ($r = $Top; $r -le $curRow; $r++) {
            if ($r -lt 0) { continue }
            [Console]::SetCursorPosition(0, $r)
            [Console]::Write((" " * $w))
        }
        [Console]::SetCursorPosition($Left, $Top)
    } catch { }
}

# Read-LineWithHistory: ввод с историей ↑/↓; Enter — отправка, Ctrl+Enter (Shift+Enter) —
# новая строка, текст отправляется одним сообщением с сохранением переносов.
function Read-LineWithHistory {
    param([string]$Prompt = "> ")
    try { [Console]::ForegroundColor = [ConsoleColor]::White } catch { }
    $lines = New-Object System.Collections.ArrayList
    [void]$lines.Add("")
    $cont = "  "
    $histIndex = $script:cmdHistory.Count
    $draft = ""
    [Console]::Write($Prompt)
    $startTop = [Console]::CursorTop
    $startLeft = [Console]::CursorLeft
    while ($true) {
        $key = [Console]::ReadKey($true)
        if ($key.Key -eq [ConsoleKey]::Enter) {
            $newLine = ([int]($key.Modifiers -band [ConsoleModifiers]::Control) -ne 0) -or ([int]($key.Modifiers -band [ConsoleModifiers]::Shift) -ne 0)
            if ($newLine) {
                [Console]::WriteLine()
                [Console]::Write($cont)
                [void]$lines.Add("")
                continue
            }
            [Console]::WriteLine()
            $text = ($lines -join "`n")
            if ($text.Trim().Length -gt 0 -and $lines.Count -eq 1) {
                $last = if ($script:cmdHistory.Count -gt 0) { $script:cmdHistory[$script:cmdHistory.Count - 1] } else { "" }
                if ($text -ne $last) { [void]$script:cmdHistory.Add($text) }
            }
            return $text
        }
        elseif ($key.Key -eq [ConsoleKey]::Backspace) {
            $cur = [string]$lines[$lines.Count - 1]
            if ($cur.Length -gt 0) {
                $lines[$lines.Count - 1] = $cur.Substring(0, $cur.Length - 1)
                [Console]::Write("`b `b")
            }
        }
        elseif ($key.Key -eq [ConsoleKey]::UpArrow) {
            if ($lines.Count -eq 1 -and $histIndex -gt 0) {
                if ($histIndex -eq $script:cmdHistory.Count) { $draft = [string]$lines[0] }
                $histIndex--
                $lines[0] = $script:cmdHistory[$histIndex]
                Redraw-Input -Prompt $Prompt -Line ([string]$lines[0])
            }
        }
        elseif ($key.Key -eq [ConsoleKey]::DownArrow) {
            if ($lines.Count -eq 1 -and $histIndex -lt $script:cmdHistory.Count) {
                $histIndex++
                if ($histIndex -eq $script:cmdHistory.Count) { $lines[0] = $draft }
                else { $lines[0] = $script:cmdHistory[$histIndex] }
                Redraw-Input -Prompt $Prompt -Line ([string]$lines[0])
            }
        }
        elseif ($key.Key -eq [ConsoleKey]::Escape) {
            Clear-InputArea -Top $startTop -Left $startLeft
            $lines.Clear()
            [void]$lines.Add("")
            [Console]::Write($Prompt)
        }
        elseif ($key.KeyChar -ne [char]0) {
            $lines[$lines.Count - 1] = [string]$lines[$lines.Count - 1] + $key.KeyChar
            [Console]::Write($key.KeyChar)
        }
    }
}

# Show-Menu: печатает нумерованное меню и возвращает выбранную команду.
function Show-Menu {
    Show-Help
    $sel = Read-Host "Выберите номер"
    return (Get-MenuCommand $sel)
}

Initialize-BaseSelection
$profilePassword = Get-Password
$script:Headers = Get-AuthHeader -Pw $profilePassword
$serverDefault = Get-DefaultModel
$fallbackModel = "opencode-go/deepseek-v4.1-flash"
if (-not $serverDefault -and -not $Model) { $Model = $fallbackModel }
$displayModel = if ($Model) { $Model } elseif ($serverDefault) { $serverDefault } else { $fallbackModel }
if (-not $Prompt) {
    $serverVersion = Get-ServerVersion
    Show-Banner -ServerVersion $serverVersion
    Write-Host (Get-BaseStatusLine) -ForegroundColor Gray
    Write-Log ("баннер: консоль=$consoleVersion; сервер=$serverVersion; " + (Get-BaseStatusLine))
    Write-Host "Подключение к серверу..." -ForegroundColor Gray
}
if (-not $Session) { $Session = New-Session }

if ($Prompt) {
    Write-Output (Send-Prompt -SessionID $Session -Text $Prompt)
    Write-Log "выход"
    exit 0
}

$rulesOk = Send-Rules -SessionID $Session
Write-Host "Сессия: $Session" -ForegroundColor Gray
if ($rulesOk) { Write-Host "Правила: из конфигурации сервера" -ForegroundColor Gray }
Show-Help
Write-Host '/menu чтобы войти в режим "меню"' -ForegroundColor Cyan
$lastAnswer = ""

$script:exitRequested = $false
try {
while ($true) {

    try {
        $rh = Invoke-Api -Method Get -Path "/guard/rules/hash" -TimeoutSec 10
        $serverHash = [string]$rh.data.hash
        if ($serverHash -and $script:rulesHash -and $serverHash -ne $script:rulesHash) {
            $null = Send-Rules -SessionID $Session -Caption "Обновление правил" -Force
        }
    } catch { }
    Save-CliSize
    $line = Read-LineWithHistory -Prompt "> "
    if ($null -eq $line) { break }
    if ($line -match "`n") { $line = $line.TrimEnd() } else { $line = $line.Trim() }
    if ($line.Length -eq 0) { continue }
    Write-Log ("ВВОД: " + ($line -replace "`r?`n", " / "))
    if ($script:menuMode -and $line -match '^\d+$') {
        $mapped = Get-MenuCommand $line
        if (-not $mapped) { Write-Host "Нет такого пункта" -ForegroundColor Yellow; continue }
        $line = $mapped
    }
    if ($line -eq "clear" -or $line -eq "cls") { Clear-Host; continue }
    if ($line -eq "/clear") { Clear-Host; continue }



    if ($line -eq "/menu") {
        $script:menuMode = $true
        Write-Host "режим меню" -ForegroundColor DarkRed
        Show-Help
        continue
    }
    if ($line -eq "/base" -or $line -eq "/bases") { Show-BaseSelection; continue }
    if ($line -like "/base *") {
        $arg = $line.Substring(6).Trim()
        $cfg = Load-BasesConfig
        if ($cfg -and $cfg.bases) {
            $foundName = ""
            foreach ($bp in $cfg.bases.PSObject.Properties) {
                $names = @($bp.Name)
                if ($bp.Value.name) { $names += [string]$bp.Value.name }
                if ($bp.Value.aliases) { $names += @($bp.Value.aliases) }
                foreach ($n in $names) {
                    if ((ConvertTo-BaseKey $n) -eq (ConvertTo-BaseKey $arg)) { $foundName = $bp.Name; break }
                }
                if ($foundName) { break }
            }
            if ($foundName) {
                $script:SelectedBaseName = $foundName
                Write-Host ("Выбрана база: " + $foundName) -ForegroundColor Green
                Write-Log ("Выбрана база: " + $foundName) "INFO"
            } else { Write-Host "База не найдена в Bases.json" -ForegroundColor Yellow }
        }
        continue
    }
    if ($line -eq "/exm") {
        if ($script:menuMode) { $script:menuMode = $false; Write-Host "выход из меню" -ForegroundColor DarkGray }
        else { Write-Host "меню не активно" -ForegroundColor Yellow }
        continue
    }

    if ($line -eq "/exit" -or $line -eq "/quit") { $script:exitRequested = $true; break }
    if ($line -eq "/help") { Show-Help; continue }
    if ($line -eq "/models" -or $line -eq "/model") { Show-Models; continue }
    if ($line -eq "/getmodel") {
        $sel = Select-Model
        if ($sel) {
            $Model = $sel
            $Session = New-Session
            Write-Host "Модель: $Model; новая сессия: $Session"
            $null = Send-Rules -SessionID $Session
        }
        continue
    }
    if ($line -eq "/id") { Write-Host $Session; continue }
    if ($line -eq "/paste") {
        $clip = (Get-ClipboardText)
        if (-not $clip) { Write-Host "Буфер обмена пуст"; continue }
        Write-Host ("Вставлено символов: " + $clip.Length)
        $line = $clip
    }
    if ($line -eq "/copy") {
        if (-not $lastAnswer) { Write-Host "Нет ответа для копирования"; continue }
        if (Set-ClipboardText -Text $lastAnswer) { Write-Host "Последний ответ скопирован" }
        else { Write-Host "Не удалось скопировать в буфер обмена" -ForegroundColor Yellow }
        continue
    }
    if ($line -eq "/interrupt" -or $line -eq "/stop") {
        try {
            $null = Invoke-Api -Method Post -Path "/api/session/$Session/interrupt" -TimeoutSec 30
            Write-Host "Текущая сессия прервана"
        } catch {
            Write-Host ("Не удалось прервать: " + $_.Exception.Message) -ForegroundColor Yellow
        }
        continue
    }
    if ($line -eq "/new") {
        $Session = New-Session
        Write-Host "Новая сессия: $Session"
        $null = Send-Rules -SessionID $Session
        continue
    }
    if ($line -eq "ocrst" -or $line -eq "/reconnect") {
        $Session = New-Session
        Write-Host "Сессия переподключена: $Session"
        $null = Send-Rules -SessionID $Session
        continue
    }
    if ($line -like "/model *") {
        $Model = $line.Substring(7).Trim()
        $Session = New-Session
        Write-Host "Модель: $Model; новая сессия: $Session"
        $null = Send-Rules -SessionID $Session
        continue
    }
    if ($line -eq "/pipeline") {
        try {
            $null = Invoke-Api -Method Post -Path "/guard/pipeline" -Body @{} -TimeoutSec 30
            Write-Host "Конвейер запущен: сервер обновляет файлы и перезапускает сервисы" -ForegroundColor Green
        } catch {
            Write-Host ("Ошибка: " + $_.Exception.Message) -ForegroundColor Red
        }
        continue
    }

    $answer = $null
    try {
        $answer = Send-Prompt -SessionID $Session -Text $line
    }
    catch {
        Write-Log ("ошибка: " + $_.Exception.ToString()) "ERROR"
        if ($_.Exception.Message -eq "я работаю только в рамках 1CLink") {
            Write-Host "я работаю только в рамках 1CLink" -ForegroundColor Yellow
        }
        elseif ($_.Exception.Message -like "*сервер не отвечает*") {
            Write-Host "Сервер OpenCode не отвечает. Проверь службу; после восстановления — /reconnect." -ForegroundColor Red
        }
        elseif ($_.Exception.Message -like "*не ответила за*") {
            Write-Host ("Модель не ответила: " + $_.Exception.Message) -ForegroundColor Yellow
            Write-Host "Запрос прерван, повтор не выполнялся. Можно отправить снова." -ForegroundColor DarkGray
        }
        else {
            Write-Host ("Ошибка: " + $_.Exception.Message) -ForegroundColor Red
            Write-Host "Можно продолжить или ввести /interrupt." -ForegroundColor DarkGray
        }
    }
    if ($answer) {
        $lastAnswer = $answer
        Write-Host ""
        if (Get-Command Show-Answer -ErrorAction SilentlyContinue) { Show-Answer -Text $answer -Base $script:AnswerColor }
        else { Write-Host $answer -ForegroundColor $script:AnswerColor }
        Write-Host ("время ответа {0} сек" -f $script:LastAnswerSeconds) -ForegroundColor DarkGray
        Write-Host ""
    }
}
}
finally {
    try { $null = Invoke-Api -Method Post -Path "/api/session/$Session/interrupt" -TimeoutSec 3 } catch { }
    Save-CliSize
    if ($script:TrayIcon) { try { $script:TrayIcon.Visible = $false; $script:TrayIcon.Dispose() } catch { } }
    Write-Log "выход"
}
if ($script:exitRequested) { Stop-Process -Id $PID -Force }

# Краткое описание функционала файла:
# Консольный клиент OpenCode для Server 2012 R2: Basic-авторизация по паролю из файла,
# создание сессии с моделью, отправка промпта, ожидание ответа и вывод текста ассистента.
# Команды: /new, /model, /id, /help, /exit. Работает без ConPTY, только через HTTP API.
#
# Лог изменений:
# 26.49.3 (03.12.2026) — первая версия: сессии, промпты, команды, UTF-8, режим -Prompt.
# 26.49.6 (03.12.2026) — профили Ganov/1cUser/Confaster, DPAPI-хранение кода, -Reset.
# 26.49.9 (03.12.2026) — общий дневной лог Logs\yyyyMMdd.log, хранение 30 дней, trap для фатальных ошибок.
# 26.49.10 (03.12.2026) — запись DPAPI через .NET WriteAllText (на Server 2012 R2 нет Set-Content -NoNewline).
# 26.49.11 (03.12.2026) — баннер с логотипом, версией консоли и сервера, профилем и моделью.
# 26.49.12 (03.12.2026) — справка по панели, /paste и /copy для буфера обмена, пауза при фатальной ошибке.
# 26.49.13 (03.12.2026) — баннер до создания сессии, таймаут ожидания 300 с, /interrupt, авто-прерывание при выходе.
# 26.49.14 (03.12.2026) — в лог пишутся полный ввод и полный ответ (текст, таблицы).
# 26.49.15 (03.12.2026) — баннер: убрана строка профиля/адреса, модель без пометки «(сервер)».
# 26.49.16 (03.12.2026) — ввод через Read-Host: Console.ReadLine возвращал null в RDP-сессии и консоль закрывалась.
# 26.49.17 (03.12.2026) — /getmodel и /menu с выбором по номеру, история команд ↑/↓.
# 26.49.18 (03.12.2026) — /models больше не выводит сырые объекты (Show-Models -Return).
# 26.49.19 (03.12.2026) — interrupt при выходе с таймаутом 3 с, окно закрывается быстрее.
# 26.49.20 (03.12.2026) — единый нумерованный список команд на старте, /help и /menu; ввод номера.
# 26.49.21 (03.12.2026) — резервная модель DeepSeek V4.1 Flash, если сервер не вернул default.
# 26.49.22 (03.12.2026) — исправлены кавычки в строке справки (ошибка пути H:\...).
# 26.49.23 (03.12.2026) — ожидание ответа опросом сессии (180 с), clear/cls и /clear.
# 26.49.24 (03.12.2026) — при старте папка CLI добавляется в PATH пользователя и процесса.
# 26.49.25 (03.12.2026) — счётчик «думаю N с» и всплывающая подсказка в трее о готовом ответе.
# 26.49.26 (03.12.2026) — ответ читается как UTF-8 (без кракозябр); уведомление 10 с через notify.ps1.
# 26.49.27 (03.12.2026) — при старте в сессию загружается BaseRules.md с учётом п.27; команда /rules.
# 26.49.28 (03.12.2026) — при закрытии окна крестиком показывается отсчёт «закрываюсь 3 с».
# 26.49.29 (03.12.2026) — единые размер окна 120x36 и шрифт Consolas 18 у всех пользователей.
# 26.49.30 (03.12.2026) — команда /pipeline; показ текста отказа привратника; порты 4097-4099 (за привратником).
# 26.49.31 (03.12.2026) — единые параметры консоли вынесены в console-defaults.ps1 (цвета, QuickEdit, InsertMode, позиция).
# 26.49.32 (03.12.2026) — параметры: Consolas 14, окно 140x50, буфер 5000, серый текст, позиция 550x90.
# 26.49.33 (03.12.2026) — автоприменение правил по маркеру Rules\rules.reload.
# 26.49.34 (03.12.2026) — правила с сервера (AGENTS.md); ocrst/переподключение сессии; /clear — очистка; история без съезда.
# 26.49.35 (03.12.2026) — перед каждым запросом проверка хэша правил; при изменении «Обновление правил».
# 26.49.36 (03.12.2026) — правила приходят из конфигурации сервера (instructions); отправка правил из консоли убрана.
# 26.49.37 (03.12.2026) — номера пунктов работают только после /menu; иначе число уходит модели.
# 26.49.38 (03.12.2026) — режим меню: /menu вход, «режим меню» тёмно-красным, /exm выход; подсказка входа.
# 26.49.39 (03.12.2026) — перед каждым ответом сверка хэша правил; перечитывание только при изменении.
# 26.49.40 (03.12.2026) — /clear добавлен в список; подсказки под списком убраны.
# 26.49.41 (03.12.2026) — из списка убраны /id, /paste, /copy.
# 26.49.42 (03.12.2026) — /exit внизу списка и закрывает окно, как крестик.
# 26.49.43 (03.12.2026) — список меню: 8 пунктов в заданном порядке.
# 26.49.44 (03.12.2026) — ответ модели выводится светло-жёлтым.
# 26.49.45 (03.12.2026) — цвет ответа модели RGB 255,251,237 (палитра).
# 26.49.46 (03.12.2026) — под ответом серым выводится время ответа.
# 26.49.47 (03.12.2026) — подсветка кода C#, Python, JS, 1С, HTML, XML в ответах.
# 26.49.48 (03.12.2026) — при таймауте ответа автоматический повтор запроса один раз.
# 26.49.49 (03.12.2026) — в лог пишутся фактические окно и шрифт.
# 26.49.50 (03.12.2026) — ввод пользователя белым.
# 26.49.51 (03.12.2026) — цвета стартовых строк и справки.
# 26.49.52 (03.12.2026) — в лог добавлен максимум экрана.
# 26.49.53 (03.12.2026) — в лог добавлены фактические колонки буфера.
# 26.49.54 (03.12.2026) — CliConf.json: размеры окна сохраняются по пользователю.
# 26.49.55 (03.12.2026) — размеры меньше 140x50 не принимаются и не сохраняются.
# 26.49.56 (03.12.2026) — номера меню обрабатываются до всех команд: 5 (/clear) больше не уходит модели.
# 26.49.57 (04.12.2026) - многострочный ввод: Ctrl+Enter/Shift+Enter добавляет строку, Enter отправляет; Esc очищает ввод.
# 26.49.58 (04.12.2026) - отметка времени в логе: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
# 26.49.59 (04.12.2026) - лог консоли: ГГГГММДД.log.
# 26.50.9 (07.12.2026) — статус ожидания (сервер/текст ответа), таймаут 600 с, без слепого повтора.
# 26.50.10 (07.12.2026) — опрос сервера и текста ответа реже (1 раз в 3–5 с).
# 26.50.13 (07.12.2026) — версия в баннере берётся из заголовка файла.
# 26.51.1 (20.12.2026) - логи перенесены в единую папку H:\1CLink\Logs (logging-standard п.31.1).
# 26.51.2 (20.12.2026) - Меню /base и чтение Bases.json: консоль сама определяет упомянутую базу, Windows-профиль, API и путь, сверяет путь через /local/info, обновляет Bases.json и передаёт контекст базы модели (скилл 1cbase-context).
# 26.51.3 (20.12.2026) - Bases.json читается только на стороне OpenCode-сервера (C:\AIWork\1CLink\Conf\Bases.json); при отсутствии файла консоль передаёт модели имя Windows-пользователя и ссылку на локальный Bases.json.
