# Версия файла: 26.49.2 от 03.12.2026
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
    Set-ConsoleRegistryPrefs -Width $Width -Height $Height -FontHeight $FontHeight -BufferHeight $BufferHeight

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

    [DllImport("kernel32.dll", SetLastError = true)]
    private static extern IntPtr GetConsoleWindow();

    [DllImport("user32.dll", SetLastError = true)]
    private static extern bool SetWindowPos(IntPtr hWnd, IntPtr after, int x, int y, int cx, int cy, uint flags);

    // Move: переносит окно консоли в заданную позицию (без изменения размера).
    public static bool Move(int x, int y)
    {
        IntPtr h = GetConsoleWindow();
        if (h == IntPtr.Zero) return false;
        return SetWindowPos(h, IntPtr.Zero, x, y, 0, 0, 0x0005);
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
        $fw = [int16][Math]::Round($FontHeight / 2)
        $ok = [OCConsoleFont]::Set("Consolas", $fw, [int16]$FontHeight)
        if (-not $ok) { [void][OCConsoleFont]::Set("Lucida Console", $fw, [int16]$FontHeight) }
    } catch { }

    try {
        $raw = $host.UI.RawUI
        $max = $raw.MaxPhysicalWindowSize
        $w = [Math]::Max(80, [Math]::Min($Width, [int]$max.Width))
        $h = [Math]::Max(25, [Math]::Min($Height, [int]$max.Height))
        try { $raw.BufferSize = New-Object Management.Automation.Host.Size($w, $BufferHeight) } catch { }
        try { $raw.WindowSize = New-Object Management.Automation.Host.Size($w, $h) } catch { }
        try { $raw.WindowTitle = "OpenCode Console" } catch { }
        try { [void][OCConsoleFont]::Move(550, 90) } catch { }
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
