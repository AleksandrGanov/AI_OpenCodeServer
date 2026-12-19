# Версия файла: 26.50.11 от 07.12.2026
# Название файла: show-code.ps1
# Подсветка кода в ответах консоли: C#, Python, JavaScript, 1С, HTML, XML.

# Write-Colored: выводит фрагмент текста заданным цветом.
function Write-Colored {
    param([string]$Text, [ConsoleColor]$Color = [ConsoleColor]::Gray)
    if (-not $Text) { return }
    $old = [Console]::ForegroundColor
    try { [Console]::ForegroundColor = $Color; [Console]::Write($Text) }
    finally { [Console]::ForegroundColor = $old }
}

# Ключевые слова языков для подсветки.
if (-not $script:CodeBackColor) { $script:CodeBackColor = [ConsoleColor]::Black }
$script:CodeKeywords = @{
    'c#' = 'abstract as base bool break byte case catch char checked class const continue decimal default delegate do double else enum event explicit extern false finally fixed float for foreach goto if implicit in int interface internal is lock long namespace new null object operator out override params private protected public readonly ref return sbyte sealed short sizeof stackalloc static string struct switch this throw true try typeof uint ulong unchecked unsafe ushort using virtual void volatile while var async await record'
    'py' = 'and as assert async await break class continue def del elif else except False finally for from global if import in is lambda None nonlocal not or pass raise return True try while with yield self print'
    'js' = 'break case catch class const continue debugger default delete do else export extends finally for function if import in instanceof let new null return super switch this throw true try typeof undefined var void while with yield async await false'
    '1c' = 'Если Тогда Иначе КонецЕсли Для Каждого Из По Цикл Пока КонецЦикла Процедура КонецПроцедуры Функция КонецФункции Возврат Перем Новый И Или Не Истина Ложь Попытка Исключение КонецПопытки Прервать Продолжить Выполнить'
}

# Resolve-CodeLang: приводит название языка из ``` к внутреннему коду.
function Resolve-CodeLang {
    param([string]$Lang)
    switch -Regex ($Lang.Trim().ToLower()) {
        '^(c#|cs|csharp)$' { return 'c#' }
        '^(py|python)$' { return 'py' }
        '^(js|javascript|node)$' { return 'js' }
        '^(1c|1с|bsl)$' { return '1c' }
        '^(html|htm)$' { return 'html' }
        '^xml$' { return 'xml' }
        default { return 'text' }
    }
}

# Get-CodePattern: возвращает регулярное выражение токенов для языка.
function Get-CodePattern {
    param([string]$Lang)
    $kw = (($script:CodeKeywords[$Lang] -split ' ') -join '|')
    $str = '(?<str>"(?:\\.|[^"\\])*"|\x27(?:\\.|[^\x27\\])*\x27)'
    switch ($Lang) {
        'c#' { return '(?<comment>//.*$)|' + $str + '|(?<num>\b\d+(?:\.\d+)?\b)|(?<kw>(?i:\b(?:' + $kw + ')\b))' }
        'py' { return '(?<comment>#.*$)|' + $str + '|(?<num>\b\d+(?:\.\d+)?\b)|(?<kw>(?i:\b(?:' + $kw + ')\b))' }
        'js' { return '(?<comment>//.*$)|' + $str + '|(?<num>\b\d+(?:\.\d+)?\b)|(?<kw>(?i:\b(?:' + $kw + ')\b))' }
        '1c' { return '(?<comment>//.*$)|(?<str>"[^"]*")|(?<num>\b\d+(?:\.\d+)?\b)|(?<kw>(?i:\b(?:' + $kw + ')\b))' }
        'html' { return '(?<comment><!--.*?-->)|(?<str>"[^"]*"|\x27[^\x27]*\x27)|(?<tag></?[A-Za-z0-9:_-]+)|(?<attr>\b[A-Za-z0-9:_-]+(?=\s*=))' }
        'xml' { return '(?<comment><!--.*?-->)|(?<str>"[^"]*"|\x27[^\x27]*\x27)|(?<tag></?[A-Za-z0-9:_-]+)|(?<attr>\b[A-Za-z0-9:_-]+(?=\s*=))' }
        default { return $null }
    }
}

# Show-CodeLine: выводит строку кода с подсветкой токенов.
function Show-CodeLine {
    param([string]$Line, [string]$Lang, [ConsoleColor]$Base = [ConsoleColor]::Gray, [int]$Width = 0)
    $oldBg = [Console]::BackgroundColor
    try { [Console]::BackgroundColor = $script:CodeBackColor } catch { }
    $pattern = Get-CodePattern $Lang
    if (-not $pattern) { Write-Colored $Line $Base; [Console]::WriteLine(); try { [Console]::BackgroundColor = $oldBg } catch { }; return }
    $colors = @{ comment = 'DarkGreen'; str = 'Yellow'; num = 'Magenta'; kw = 'Cyan'; tag = 'Cyan'; attr = 'Gray' }
    $pos = 0
    foreach ($m in [regex]::Matches($Line, $pattern)) {
        if ($m.Index -gt $pos) { Write-Colored $Line.Substring($pos, $m.Index - $pos) $Base }
        $kind = 'kw'
        foreach ($g in @('comment', 'str', 'num', 'kw', 'tag', 'attr')) {
            if ($m.Groups[$g].Success) { $kind = $g; break }
        }
        Write-Colored $m.Value $colors[$kind]
        $pos = $m.Index + $m.Length
    }
    if ($pos -lt $Line.Length) { Write-Colored $Line.Substring($pos) $Base }
    if ($Width -gt $Line.Length) { Write-Colored (" " * ($Width - $Line.Length)) $Base }
    [Console]::WriteLine()
    try { [Console]::BackgroundColor = $oldBg } catch { }
}

# Write-WrappedLine: печатает строку с переносом по целым словам (не разрывает слова).
function Write-WrappedLine {
    param([string]$Line, [ConsoleColor]$Color = [ConsoleColor]::Gray)
    $w = [Math]::Max(20, [int][Console]::BufferWidth - 1)
    if ($Line.Length -le $w) { Write-Colored $Line $Color; [Console]::WriteLine(); return }
    $rest = $Line
    while ($rest.Length -gt $w) {
        $cut = $rest.LastIndexOf(' ', $w)
        if ($cut -le 0) { $cut = $w }
        $part = $rest.Substring(0, $cut).TrimEnd()
        Write-Colored $part $Color
        [Console]::WriteLine()
        $rest = $rest.Substring($cut).TrimStart()
        if (-not $rest) { return }
    }
    if ($rest) { Write-Colored $rest $Color; [Console]::WriteLine() }
}
# Show-Answer: печатает ответ модели, подсвечивая блоки кода в ```.
function Show-Answer {
    param([string]$Text, [ConsoleColor]$Base = [ConsoleColor]::Gray)
    if (-not $Text) { return }
    $lines = $Text -split "`r?`n"
    $inCode = $false
    $lang = 'text'
    $code = New-Object System.Collections.ArrayList
    foreach ($ln in $lines) {
        if (-not $inCode -and $ln -match '^\s*```\s*([A-Za-z#+0-9Сс._-]*)') {
            $inCode = $true
            $lang = Resolve-CodeLang $Matches[1]
            $code = New-Object System.Collections.ArrayList
            continue
        }
        if ($inCode -and $ln -match '^\s*```\s*$') {
            $width = 0
            foreach ($cl in $code) { if ($cl.Length -gt $width) { $width = $cl.Length } }
            foreach ($cl in $code) { Show-CodeLine -Line $cl -Lang $lang -Base $Base -Width $width }
            $inCode = $false
            continue
        }
        if ($inCode) { [void]$code.Add(($ln -replace "`t", "    ")) }
        else { Write-WrappedLine -Line $ln -Color $Base }
    }
    if ($inCode -and $code.Count -gt 0) {
        $width = 0
        foreach ($cl in $code) { if ($cl.Length -gt $width) { $width = $cl.Length } }
        foreach ($cl in $code) { Show-CodeLine -Line $cl -Lang $lang -Base $Base -Width $width }
    }
}

# Краткое описание функционала файла:
# Подсвечивает блоки кода в ответах консоли для C#, Python, JavaScript, 1С, HTML, XML:
# ключевые слова, строки, числа, комментарии, теги и атрибуты. Текст вне блоков
# выводится базовым цветом ответа.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия: подсветка шести языков.
# 26.49.2 (03.12.2026) — фон блоков кода светлее (палитра Gray), восстанавливается после строки.
# 26.49.3 (03.12.2026) — блок кода заливается прямоугольником по самой широкой строке.
# 26.49.4 (03.12.2026) — код выводится серым, цвет ответа 226,239,16 только для текста.
# 26.49.5 (03.12.2026) — возвращён цвет ответа для кода; цвет ответов 226,239,216.
# 26.50.11 (07.12.2026) — перенос строк ответа по целым словам.
