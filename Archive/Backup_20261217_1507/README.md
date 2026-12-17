Проект 1CLink версия 26.50.16

# Проект 1CLink

## 1. Описание проекта

Рабочая папка `C:\AIWork\1CLink` — серверная часть проекта 1CLink (репозиторий `AI_OpenCodeServer`): постоянные экземпляры OpenCode для сетевого доступа из контура 1С, привратник с правилами серверного режима, шим для Confaster, прокси GigaChat, консольный клиент для Server 2012 R2 и конвейер обновления.

Каждый экземпляр имеет свою базу сессий и свой конфиг, поэтому чаты не пересекаются. Подписка OpenCode Go общая, учётные данные импортируются в каждый экземпляр.

## 2. Стек проекта

| Слой | Состав |
|---|---|
| ОС | Windows (машина `ganovnote`), задачи планировщика от SYSTEM; клиенты — Windows Server 2012 R2 в RDP-сессиях |
| Языки | PowerShell 5.1, JavaScript/Node.js (OpenCode CLI, резервный прокси GigaChat), Python (gpt2giga), CMD |
| Интерфейс | веб-панель OpenCode, консольный клиент PowerShell (HTTP API, без ConPTY) |
| Хранение | SQLite `opencode.db` в папках профилей, JSON/JSONC (конфиги, провайдеры, `Shim.json`), дневные логи |
| Обновление | git + `ocupd`/`ocrst`, задачи `OpenCodeServer 4097`, `OpenCodeServer 4098`, `OpenCodeRestartWatcher`, `OCGuard`, `ConfasterShim` |
| Внешние | OpenCode Go, GigaChat API (gpt2giga на 4190), сеть `192.168.1.0/24` |

## 3. Карта развития проекта

**Сделано:**

- экземпляры `Ganov` (5097), `1cUser` (5098), `Confaster` (5099) с автозапуском от SYSTEM;
- привратник OCGUARD на 4097/4098 с правилами `OCServerRules.md` и копированием правил `RulesCopier`;
- шим Confaster на 4099 (OpenAI-совместимый вход, изоляция сессий по токену);
- консольный клиент с профилями, DPAPI-хранением кода, ярлыками и уведомлениями;
- `ocrst` без UAC через наблюдатель `restart.request`, `ocupd` — конвейер обновления;
- GigaChat провайдером `gigachat` (gpt2giga на 4190) и резервный Node-прокси, по 5 моделей в профилях;
- общий дневной лог по стандарту logging-standard: `ГГГГММДД.log`, UTF-8 с BOM, 30 дней.

**В работе:**

- автоматический запуск экземпляров при перезагрузке машины `ganovnote`;
- подробная инструкция по разворачиванию сервиса;
- морда LMon: состояние сервиса, модели, клиенты, перезапуск сервера и привратника.

**План:**

- правила `Rules.md` по каждой базе 1С с копированием из общей папки;
- перенос сервисов в папку проекта `AIStorage\Projects\1CLink\Files` с конвейером копирования;
- управление разрешёнными моделями из интерфейса с применением к профилям пользователей.

## 4. Основные модули проекта

| Модуль | Ответственность |
|---|---|
| `Users\Ganov`, `Users\1cUser`, `Users\Confaster` | процесс экземпляра: старт, база сессий, конфиг, модели, пароль |
| `Handlers\Guard` | привратник OCGUARD: правила серверного режима, проксирование публичных портов на внутренние |
| `Handlers\Shim` | шим Confaster: `/v1/chat/completions` → сессия OpenCode, ответ в формате OpenAI |
| `Handlers\Models` | `set-models.ps1` (список моделей профилей), GigaChat-прокси и надзор |
| `Handlers\VerControl` | версия серверной части, `opencode-control.ps1` (status/start/stop/restart/install/migrate) |
| `Handlers\Restart` | `ocrst`: запрос перезапуска, наблюдатель, действия из морды LMon |
| `Handlers\Update` | `ocupd`: git-пуш, копирование `Client` на сервер 1С, перезапуск |
| `Client` | консольный клиент, ярлыки, уведомления, показ кода, руководство пользователя |
| `Logs` | общий дневной лог служебных утилит |

## 5. Состав папок и файлов проекта

```
1CLink
├─ Client
│  ├─ Logs
│  ├─ console-defaults.ps1
│  ├─ create-shortcuts.ps1
│  ├─ notify.ps1
│  ├─ opencode-console.ps1
│  ├─ show-code.ps1
│  └─ UserManual.md
├─ Handlers
│  ├─ Guard
│  ├─ Models
│  │  └─ GigaChat
│  ├─ Restart
│  ├─ Shim
│  ├─ Update
│  ├─ VerControl
│  ├─ opencode.result
│  └─ opencode.watch
├─ Logs
├─ Users
│  ├─ 1cUser
│  ├─ Confaster
│  └─ Ganov
├─ .gitignore
└─ README.md
```

## 6. Функционал проекта

| Папка / файл | Назначение |
|---|---|
| `Client\opencode-console.ps1` | консольный клиент для Server 2012 R2: HTTP API, профили, история, `/menu`, `/paste`, `/pipeline` |
| `Client\console-defaults.ps1` | значения по умолчанию для консоли |
| `Client\create-shortcuts.ps1` | ярлыки консоли на рабочем столе RDP-пользователя |
| `Client\notify.ps1` | уведомление «Ответ готов» в правом нижнем углу и звуковой сигнал |
| `Client\show-code.ps1` | показ блоков кода из ответа |
| `Client\UserManual.md` | руководство пользователя консоли |
| `Client\Logs` | дневные логи консоли `ГГГГММДД.log`, метка `[Client]` |
| `Handlers\Guard\OCGuard.ps1` | привратник: перечитывает `OCServerRules.md` на каждый запрос, отклоняет запросы на запись, изменяющие команды и обход правил |
| `Handlers\Guard\OCGuard-start.cmd` | запуск двух экземпляров привратника (4097 → 5097, 4098 → 5098) |
| `Handlers\Guard\OCServerRules.md` | правила серверного режима (регулярные выражения по разделам) |
| `Handlers\Guard\ConsoleRules.md`, `AGENTS.json` | правила и инструкции для агента |
| `Handlers\Guard\RulesCopier.ps1`, `RulesCopier.vbs` | копирование `BaseRules.md` в правила консоли по задаче `RulesCopier` |
| `Handlers\Guard\install-ocguard-task.ps1`, `install-rulescopier-task.ps1` | установка задач привратника и копировщика правил |
| `Handlers\Shim\Shim.ps1`, `Shim.json` | шим Confaster: слушает 4099, проксирует на 5099, сессии по пользователю и токену |
| `Handlers\Shim\install-shim-task.ps1` | задача `ConfasterShim` от SYSTEM |
| `Handlers\Models\set-models.ps1` | запись списка разрешённых моделей в конфиги профилей |
| `Handlers\Models\GigaChat` | gpt2giga (4190), резервный Node-прокси, `gigachat-watchdog.ps1`, `use-gpt2giga.ps1`, `.env` (секрет) |
| `Handlers\VerControl\AppVersion.txt` | версия серверной части |
| `Handlers\VerControl\opencode-control.ps1` | status/start/stop/restart/install/migrate для экземпляров |
| `Handlers\Restart\ocrst.cmd` | команда перезапуска: создаёт `restart.request`, ждёт лог |
| `Handlers\Restart\ocrst-watch.ps1`, `ocrst-watch.cmd` | наблюдатель: проверка версии, обновление `start.ps1`, перезапуск |
| `Handlers\Restart\ocrst-run.ps1`, `ocrst-run.cmd` | сам перезапуск экземпляров и проверка моделей |
| `Handlers\Restart\opencode-admin.ps1` | start/stop/restart от SYSTEM для морды LMon |
| `Handlers\Restart\install-ocrst-task.ps1`, `install-ocrst-watcher.ps1` | установка задач перезапуска (с UAC / без UAC) |
| `Handlers\Update\ocupd.cmd`, `updater.ps1` | конвейер обновления: git-пуш, копирование `Client` на сервер, перезапуск |
| `Handlers\opencode.watch`, `opencode.result` | обмен командами и результатами с мордой |
| `Logs` | общий дневной лог `ГГГГММДД.log` (метки `[Watch]`, `[OCRst]`, `[ocupd]`, `[Guard_<порт>]`, `[Shim]`, `[rulescopier]`, `[LMon]`, `[GigaChatWatch]`) |
| `Users\<профиль>\start.ps1` | запуск экземпляра, пароль читается из `password.txt` |
| `Users\<профиль>\config\opencode.json` | конфиг экземпляра: провайдеры, модели, запрет инструментов записи и shell |
| `Users\<профиль>\opencode.db*` | база сессий и учётные данные (в git не входят) |
| `Users\<профиль>\password.txt` | код входа экземпляра (секрет) |
| `Users\Confaster\AGENTS.md`, `providers.json` | инструкции агента Confaster и провайдеры |
| `.gitignore` | исключения: секреты, база сессий, логи, тестовые файлы |
| `README.md` | описание серверной части |

## 7. Развёртывание проекта

**Git-репозитории:**

| Репозиторий | Рабочая папка |
|---|---|
| `https://github.com/AleksandrGanov/AI_OpenCodeServer.git` | `C:\AIWork\1CLink` |
| `https://github.com/AleksandrGanov/AI_1CLinkServer.git` | `\\server\1CLink` (на сервере `H:\1CLink`) |
| `https://github.com/AleksandrGanov/AI_1CLink.git` | `AIStorage\Projects\1CLink` |

**Экземпляры и порты:**

| Экземпляр | Внутренний порт | Публичный порт | Рабочая папка |
|---|---|---|---|
| GUI OpenCode | служба | — | каталог пользователя |
| `Ganov` | 5097 | 4097 | `C:\AIWork\1CLink\Users\Ganov` |
| `1cUser` | 5098 | 4098 | `C:\AIWork\1CLink\Users\1cUser` |
| `Confaster` | 5099 | 4099 (шим) | `C:\AIWork\1CLink\Users\Confaster` |

Экземпляры слушают только `127.0.0.1`; снаружи доступны публичные порты привратника (4097/4098) и шим Confaster (4099). Логин у всех `opencode`, коды разные (`password.txt` в папках экземпляров).

**Запуск.** Автозапуск — задачи `OpenCodeServer 4097` (Ganov) и `OpenCodeServer 4098` (1cUser) от SYSTEM при старте машины. Вручную:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\AIWork\1CLink\Users\Ganov\start.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File C:\AIWork\1CLink\Users\1cUser\start.ps1
```

**Апдейтер.** `Handlers\Update\ocupd.cmd` → `updater.ps1`: git add/commit/push в `C:\AIWork\1CLink`; копирование `Client` в `\\server\1CLink\CLI`; git add/commit/push в `\\server\1CLink`; `ocrst`. Лог — `C:\AIWork\1CLink\Logs\ГГГГММДД.log`, метка `[ocupd]`.

**Перезапуск.** `ocrst` (`Handlers\Restart\ocrst.cmd`, папка в PATH пользователя): создаёт `restart.request`, задача `OpenCodeRestartWatcher` останавливает задачи, убивает `opencode-cli` кроме GUI-службы, запускает 5097/5098/5099 и проверяет число моделей.

**Клиент на сервере 1С.** Консоль запускается из рабочей копии `H:\1CLink\CLI\opencode-console.ps1 -Profile Ganov` (профили `Ganov` 4097, `1cUser` 4098, `Confaster` 4099), ярлыки — `create-shortcuts.ps1` в RDP-сессии соответствующего пользователя.

## 8. Иная информация по проекту

- `password.txt`, `auth-utf8.json`, `opencode.db*`, логи и тестовые файлы исключены из Git.
- Порт открывается в KSOS только для локальной сети `192.168.1.0/24`; туннельные адреса и `127.0.0.1` для внешних клиентов не используются; штатный брандмауэр Windows не используется.
- В конфигах экземпляров запрещены инструменты записи и shell; привратник отклоняет запросы на запись, изменяющие команды и обход правил сообщением `[server] нарушение правила «...», запрос отклонен`.
- Экземпляр `Confaster` должен работать без проектных `AGENTS.md`, иначе модель отвечает как проектный агент.
- Confaster не умеет протокол сессий OpenCode: подключается через шим на 4099, в поле API key вводится токен шима, а не пароль OpenCode. Confaster у каждого пользователя свой процесс в его RDP-сессии.
- Подписка OpenCode Go одна, лимиты общие.
- CLI OpenCode требует ConPTY (Windows 10 1809+ / Server 2019+), на Server 2012 R2 работает только собственный консольный клиент.
- Папка `Logs` должна быть доступна на запись обоим RDP-пользователям; логи хранятся 30 дней и удаляются автоматически при первой записи в сутки.
