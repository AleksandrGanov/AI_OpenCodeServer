# Версия файла: 26.49.2 от 03.12.2026
# Название файла: notify.ps1
# Всплывающее уведомление в правом нижнем углу экрана на заданное число секунд.
param(
    [int]$Seconds = 10,
    [int]$Spent = 0
)

$ErrorActionPreference = "SilentlyContinue"
try { Add-Type -AssemblyName System.Windows.Forms } catch { exit 0 }
try { Add-Type -AssemblyName System.Drawing } catch { exit 0 }

$text = if ($Spent -gt 0) { "Ответ готов за $Spent с" } else { "Ответ готов" }
$form = New-Object NoActivateForm
$form.FormBorderStyle = "None"
$form.StartPosition = "Manual"
$form.TopMost = $true
$form.ShowInTaskbar = $false
$form.BackColor = [System.Drawing.Color]::FromArgb(32, 32, 32)
$form.Width = 380
$form.Height = 100
$area = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
$form.Left = $area.Right - $form.Width - 12
$form.Top = $area.Bottom - $form.Height - 12

# Заголовок уведомления: название системы.
$title = New-Object System.Windows.Forms.Label
$title.Text = "OpenCode"
$title.ForeColor = [System.Drawing.Color]::FromArgb(120, 200, 120)
$title.Font = New-Object System.Drawing.Font("Segoe UI", 9, [System.Drawing.FontStyle]::Bold)
$title.AutoSize = $false
$title.Height = 24
$title.Dock = "Top"
$title.TextAlign = "MiddleCenter"
$form.Controls.Add($title)

# Текст уведомления: результат обработки запроса.
$label = New-Object System.Windows.Forms.Label
$label.Text = $text
$label.ForeColor = [System.Drawing.Color]::White
$label.Font = New-Object System.Drawing.Font("Segoe UI", 11)
$label.AutoSize = $false
$label.Dock = "Fill"
$label.TextAlign = "MiddleCenter"
$form.Controls.Add($label)

# Клик по уведомлению закрывает его досрочно.
$form.Add_Click({ $form.Close() })
$title.Add_Click({ $form.Close() })
$label.Add_Click({ $form.Close() })

# Таймер закрывает уведомление через заданное число секунд.
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = [Math]::Max(1000, ($Seconds * 1000))
$timer.Add_Tick({ $timer.Stop(); $form.Close() })
$timer.Start()

[void]$form.ShowDialog()
$timer.Dispose()
$form.Dispose()

# Краткое описание функционала файла:
# Показывает поверх всех окон небольшое уведомление в правом нижнем углу на N секунд
# (по умолчанию 10), затем закрывает его. Вызывается консолью после получения ответа.
#
# Лог изменений:
# 26.49.1 (03.12.2026) — первая версия: уведомление 10 секунд, закрытие по клику.
# 26.49.2 (03.12.2026) — уведомление не забирает фокус (WS_EX_NOACTIVATE).
