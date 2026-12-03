# Версия файла: 26.49.22 от 03.12.2026
# Название файла: console-defaults.ps1
# Единые параметры окна консоли для всех пользователей: шрифт, размеры, цвета,
# QuickEdit (выделение мышью), InsertMode (быстрая вставка), фиксированная позиция.

# Set-ConsoleRegistryPrefs: записывает параметры в HKCU\Console и ключ powershell.exe,
# чтобы новые окна открывались сразу с нужным видом.
function Set-ConsoleRegistryPrefs {
    param(
        [int]$Width = 140,
        [int]$Height = 50,
        [int]$FontHeight = 14,
        [int]$BufferHeight = 5000
    )
    $keys = @(
        "HKCU:\Console",
        "HKCU:\Console\C:_Windows_System32_WindowsPowerShell_v1.0_powershell.exe"
    )
    Get-ChildItem "HKCU:\Console" -ErrorAction SilentlyContinue | Where-Object { $_.PSChildName -match "OpenCode" } | ForEach-Object { $keys += $_.PSPath }
    $dword = @{
        FontFamily       = 54
        FontWeight       = 400
        FontSize         = ($FontHeight -shl 16)
        ScreenBufferSize = (($BufferHeight -shl 16) -bor $Width)
        WindowSize       = (($Height -shl 16) -bor $Width)
        WindowPosition   = ((90 -shl 16) -bor 550)
        QuickEdit        = 1
        InsertMode       = 1
        ScreenColors     = 0x07
        PopupColors      = 0xF5
        CursorSize       = 25
    }
    foreach ($key in $keys) {
        try {
            if (-not (Test-Path $key)) { New-Item -Path $key -Force | Out-Null }
            foreach ($name in $dword.Keys) {
                New-ItemProperty -Path $key -Name $name -Value $dword[$name] -PropertyType DWord -Force | Out-Null
            }
            New-ItemProperty -Path $key -Name "FaceName" -Value "Consolas" -PropertyType String -Force | Out-Null
        } catch { }
    }
}

# Set-ConsoleLayout: применяет параметры к текущему окну (шрифт, буфер, размер, цвета)
# и записывает их в реестр для новых окон. Размер подгоняется под экран.
function Set-ConsoleLayout {
    param([int]$Width = 140, [int]$Height = 50, [int]$FontHeight = 14, [int]$BufferHeight = 5000)

    try {
        [Console]::ForegroundColor = [ConsoleColor]::Gray
        [Console]::BackgroundColor = [ConsoleColor]::Black
    } catch { }

    try {
        Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class OCConsoleFont
{
    [StructLayout(LayoutKind.Sequential)]
    public struct COORD { public short X; public short Y; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct CONSOLE_FONT_INFO_EX
    {
        public uint cbSize;
        public uint nFont;
        public COORD dwFontSize;
        public int FontFamily;
        public int FontWeight;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)]
        public string FaceName;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GetStdHandle(int nStdHandle);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetCurrentConsoleFontEx(IntPtr hConsoleOutput, bool bMaximumWindow, ref CONSOLE_FONT_INFO_EX cfi);

    [StructLayout(LayoutKind.Sequential)]
    public struct SMALL_RECT { public short Left; public short Top; public short Right; public short Bottom; }

    [StructLayout(LayoutKind.Sequential)]
    public struct CONSOLE_SCREEN_BUFFER_INFO_EX
    {
        public uint cbSize;
        public COORD dwSize;
        public COORD dwCursorPosition;
        public ushort wAttributes;
        public SMALL_RECT srWindow;
        public COORD dwMaximumWindowSize;
        public ushort wPopupAttributes;
        public bool bFullscreenSupported;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 16)]
        public uint[] ColorTable;
    }

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetConsoleScreenBufferInfoEx(IntPtr hConsoleOutput, ref CONSOLE_SCREEN_BUFFER_INFO_EX info);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool SetConsoleScreenBufferInfoEx(IntPtr hConsoleOutput, ref CONSOLE_SCREEN_BUFFER_INFO_EX info);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GetConsoleWindow();

    // SetPalette: задаёт RGB для одного из 16 цветов консоли.
    public static bool SetPalette(int index, byte r, byte g, byte b)
    {
        IntPtr h = GetStdHandle(-11);
        if (h == IntPtr.Zero) return false;
        CONSOLE_SCREEN_BUFFER_INFO_EX info = new CONSOLE_SCREEN_BUFFER_INFO_EX();
        info.cbSize = (uint)Marshal.SizeOf(typeof(CONSOLE_SCREEN_BUFFER_INFO_EX));
        if (!GetConsoleScreenBufferInfoEx(h, ref info)) return false;
        info.ColorTable[index] = (uint)(r | (g << 8) | (b << 16));
        return SetConsoleScreenBufferInfoEx(h, ref info);
    }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);

    // Move: переносит окно консоли в заданную позицию (без изменения размера).
    public static bool Move(int x, int y)
    {
        IntPtr h = GetConsoleWindow();
        if (h == IntPtr.Zero) return false;
        return SetWindowPos(h, IntPtr.Zero, x, y, 0, 0, 0x0005);
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool GetClientRect(IntPtr hWnd, out RECT rect);

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool GetWindowRect(IntPtr hWnd, out RECT rect);

    [DllImport("user32.dll")]
    private static extern int GetSystemMetrics(int index);

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern bool GetConsoleScreenBufferInfo(IntPtr hConsoleOutput, out CONSOLE_SCREEN_BUFFER_INFO info);

    [StructLayout(LayoutKind.Sequential)]
    public struct CONSOLE_SCREEN_BUFFER_INFO
    {
        public COORD dwSize;
        public COORD dwCursorPosition;
        public ushort wAttributes;
        public SMALL_RECT srWindow;
        public COORD dwMaximumWindowSize;
    }

    // ResizeTo: задаёт окну точный размер в символах и позицию в пикселях.
    public static bool ResizeTo(short cols, short rows, int x, int y)
    {
        IntPtr h = GetConsoleWindow();
        IntPtr outH = GetStdHandle(-11);
        if (h == IntPtr.Zero || outH == IntPtr.Zero) return false;
        CONSOLE_SCREEN_BUFFER_INFO bi;
        if (!GetConsoleScreenBufferInfo(outH, out bi)) return false;
        int colsNow = bi.srWindow.Right - bi.srWindow.Left + 1;
        int rowsNow = bi.srWindow.Bottom - bi.srWindow.Top + 1;
        if (colsNow <= 0 || rowsNow <= 0) return false;
        RECT cr, wr;
        if (!GetClientRect(h, out cr) || !GetWindowRect(h, out wr)) return false;
        double cellW = (double)(cr.Right - cr.Left) / colsNow;
        double cellH = (double)(cr.Bottom - cr.Top) / rowsNow;
        int clientW = (int)Math.Ceiling(cols * cellW);
        int clientH = (int)Math.Ceiling(rows * cellH);
        int outerW = (wr.Right - wr.Left) + (clientW - (cr.Right - cr.Left));
        int outerH = (wr.Bottom - wr.Top) + (clientH - (cr.Bottom - cr.Top));
        return SetWindowPos(h, IntPtr.Zero, x, y, outerW, outerH, 0x0004);
    }

    public static int GetRows()
    {
        IntPtr outH = GetStdHandle(-11);
        CONSOLE_SCREEN_BUFFER_INFO bi;
        if (!GetConsoleScreenBufferInfo(outH, out bi)) return 0;
        return bi.srWindow.Bottom - bi.srWindow.Top + 1;
    }

    public static int GetColumns()
    {
        IntPtr outH = GetStdHandle(-11);
        CONSOLE_SCREEN_BUFFER_INFO bi;
        if (!GetConsoleScreenBufferInfo(outH, out bi)) return 0;
        return bi.srWindow.Right - bi.srWindow.Left + 1;
    }

    public static bool Set(string face, short width, short height)
    {
        IntPtr h = GetStdHandle(-11);
        if (h == IntPtr.Zero) return false;
        CONSOLE_FONT_INFO_EX fi = new CONSOLE_FONT_INFO_EX();
        fi.cbSize = (uint)Marshal.SizeOf(typeof(CONSOLE_FONT_INFO_EX));
        fi.FaceName = face;
        fi.dwFontSize.X = width;
        fi.dwFontSize.Y = height;
        fi.FontFamily = 54;
        fi.FontWeight = 400;
        return SetCurrentConsoleFontEx(h, false, ref fi);
    }
}
'@ -ErrorAction Stop
        $raw = $host.UI.RawUI
        $raw = $host.UI.RawUI
        $fh = $FontHeight
        while ($fh -ge 8) {
            $ok = [OCConsoleFont]::Set("Consolas", 0, [int16]$fh)
            if (-not $ok) { [void][OCConsoleFont]::Set("Lucida Console", 0, [int16]$fh) }
            Start-Sleep -Milliseconds 150
            try { $raw.BufferSize = New-Object Management.Automation.Host.Size($Width, $BufferHeight) } catch { }
            try { $raw.WindowSize = New-Object Management.Automation.Host.Size($Width, $Height) } catch { }
            Start-Sleep -Milliseconds 150
            $cw = 0; $ch = 0
            try { $cw = [OCConsoleFont]::GetColumns(); $ch = [OCConsoleFont]::GetRows() } catch { }
            if ($cw -eq 0 -or $ch -eq 0) { $cw = $raw.WindowSize.Width; $ch = $raw.WindowSize.Height }
            if ($cw -eq $Width -and $ch -eq $Height) { break }
            $fh--
        }
        try { $raw.WindowTitle = "OpenCode Console" } catch { }
        try { [void][OCConsoleFont]::Move(550, 90) } catch { }
        $actual = $raw.WindowSize
        $max = $raw.MaxPhysicalWindowSize
        $script:MaxColsUsed = [int]$max.Width
        $script:MaxRowsUsed = [int]$max.Height
        $script:FontHeightUsed = $fh
        $script:WindowWidthUsed = [int]$actual.Width
        $script:WindowHeightUsed = [int]$actual.Height
        Set-ConsoleRegistryPrefs -Width $Width -Height $Height -FontHeight $fh -BufferHeight $BufferHeight
        $script:AnswerColor = if ([OCConsoleFont]::SetPalette(6, 226, 239, 216)) { [ConsoleColor]::DarkYellow } else { [ConsoleColor]::White }
        $script:CodeBackColor = if ([OCConsoleFont]::SetPalette(7, 56, 56, 56)) { [ConsoleColor]::Gray } else { [ConsoleColor]::Black }
    } catch { }

    try { Clear-Host } catch { }
}

# Краткое описание функционала файла:
# Задаёт единый вид консоли OpenCode у всех пользователей: шрифт Consolas 14, окно 140x50,
# буфер 5000, серый текст на чёрном фоне, включённые QuickEdit и InsertMode, фиксированная
# позиция окна 550x90 (автопозиция отключена). Параметры пишутся в HKCU\Console и применяются к
# текущему окну; используются консолью и create-shortcuts.ps1.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия: реестр + текущее окно, цвета, QuickEdit/InsertMode.
# 26.49.2 (03.12.2026) — значения: Consolas 14, окно 140x50, буфер 5000, серый текст, позиция 550x90.
# 26.49.3 (03.12.2026) — цвет ответа модели RGB 255,251,237 через палитру (DarkYellow).
# 26.49.4 (03.12.2026) — резервный цвет ответа: белый, если палитра недоступна.
# 26.49.5 (03.12.2026) — подбор шрифта до точного окна 140x50; реестр пишется после применения.
# 26.49.6 (03.12.2026) — минимальный шрифт подбора — 8.
# 26.49.7 (03.12.2026) — палитра Gray = RGB 56,56,56 для фона блоков кода.
# 26.49.8 (03.12.2026) — цвет ответов RGB 226,239,16.
# 26.49.9 (03.12.2026) — фактические окно и шрифт сохраняются для журнала.
# 26.49.10 (03.12.2026) — шрифт уменьшается до точного окна 140x50 (проверка реальным размером).
# 26.49.11 (03.12.2026) — цвет ответов RGB 226,239,216.
# 26.49.12 (03.12.2026) — параметры пишутся и в ключи ярлыков OpenCode.
# 26.49.13 (03.12.2026) — подбор шрифта по MaxPhysicalWindowSize с паузой; в лог пишется максимум экрана.
# 26.49.14 (03.12.2026) — ширина шрифта выбирается системой (X=0), чтобы Lucida/Consolas меняли размер.
# 26.49.15 (03.12.2026) — окно задаётся в пикселях по размеру шрифта (ResizeTo 140x50 на 550x90).
# 26.49.16 (03.12.2026) — пиксели считаются по текущей сетке символов (клиент/колонки).
# 26.49.17 (03.12.2026) — резервная установка размера окна, если пиксельный вариант не дал 140x50.
# 26.49.18 (03.12.2026) — ResizeTo повторяет подгонку по фактическим колонкам буфера.
# 26.49.19 (03.12.2026) — окно ставится компенсацией фактических строк/колонок до 140x50.
# 26.49.20 (03.12.2026) — простая установка окна 140x50 без компенсации.
# 26.49.21 (03.12.2026) — запрос окна +2 строки/колонки с подгонкой по фактическим.
# 26.49.22 (03.12.2026) — шрифт уменьшается, пока фактические колонки не станут 140.
# 26.49.20 (03.12.2026) — простая установка окна 140x50 без компенсации.
# 26.49.21 (03.12.2026) — запрос окна +2 строки/колонки с подгонкой по фактическим.
# 26.49.22 (03.12.2026) — шрифт уменьшается, пока фактические колонки не станут 140.
