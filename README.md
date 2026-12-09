<!-- Версия файла: 26.50.6 от 09.12.2026 -->
<!-- Название файла: README.md -->

# OpenCode Server — 1CLink

Постоянные экземпляры OpenCode для сетевого доступа: консоли на сервере 1С и Confaster.
Каждый экземпляр имеет свою базу сессий и свой конфиг, поэтому чаты не пересекаются.
Подписка OpenCode Go общая, учётные данные импортируются в каждый экземпляр.

## Состав

| Путь | Назначение |
|---|---|
| `Users/` | папки экземпляров: `Ganov`, `1cUser`, `Confaster` |
| `Users/<профиль>/start.ps1` | запуск экземпляра (пароль читается из `password.txt`) |
| `Users/Confaster/AGENTS.md` | инструкции для агента Confaster |
| `Handlers/VerControl/opencode-control.ps1` | утилита контроля: status/start/stop/restart/install/migrate |
| `Handlers/Restart/` | ocrst, установщики задач |
| `Handlers/Update/` | `ocupd` — конвейер обновления (`ocupd.cmd` → `updater.ps1`) |
| `Handlers/Guard/` | привратник `OCGuard`, правила `OCServerRules.md`, `RulesCopier` |
| `Handlers/Models/` | `set-models.ps1` |
| `Handlers/Models/GigaChat/` | прокси GigaChat: gpt2giga (4190) + резервный Node-прокси |
| `Logs/` | логи ocrst, ocupd, привратника |
| `Client/opencode-console.ps1` | консольный клиент для Server 2012 R2 |
| `.gitignore` | исключения: секреты, база сессий, логи, тестовые файлы |

## Экземпляры

| Экземпляр | Порт (внутренний) | Публичный порт | База и конфиг |
|---|---|---|---|
| GUI OpenCode | служба | — | по умолчанию, каталог пользователя |
| `Ganov` | 5097 | 4097 | `C:\AI_Work\1CLink\Users\Ganov` |
| `1cUser` | 5098 | 4098 | `C:\AI_Work\1CLink\Users\1cUser` |
| `Confaster` | 5099 | 4099 | `C:\AI_Work\1CLink\Users\Confaster` |

Экземпляры слушают только `127.0.0.1`; снаружи доступны публичные порты привратника
`OCGuard` (4097/4098), шим Confaster (4099), который проверяет запросы и проксирует их на 5097/5098/5099.

Логин у всех — `opencode`, пароли разные (файлы `password.txt` в папках экземпляров).

Доступ только из локальной сети `192.168.1.0/24`. Туннельные адреса и `127.0.0.1`
для внешних клиентов не используются.

## Запуск

Автозапуск: задачи `OpenCodeServer4097` (Ganov) и `OpenCodeServer4098` (1cUser), запуск от SYSTEM при старте машины.

Ручной запуск:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\AI_Work\1CLink\Users\Ganov\start.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File C:\AI_Work\1CLink\Users\1cUser\start.ps1
```

Проверка:

```powershell
curl.exe -s -u "opencode:<пароль>" "http://192.168.1.69:4097/api/info"
curl.exe -s -u "opencode:<пароль>" "http://192.168.1.69:4098/api/info"
```

Пароли: `C:\AI_Work\1CLink\Users\<профиль>\password.txt`, в репозиторий не попадают.

## Утилита контроля

```powershell
powershell -File C:\AI_Work\1CLink\Handlers\VerControl\opencode-control.ps1 -Action status
powershell -File C:\AI_Work\1CLink\Handlers\VerControl\opencode-control.ps1 -Action restart -Profile Ganov
```

Действия: `status`, `start`, `stop`, `restart`, `install` (создать задачи), `migrate`.
Для `start/stop/restart/install/migrate` нужны права администратора.

## ocrst

`C:\AI_Work\1CLink\Handlers\Restart\ocrst.cmd` (папка добавлена в PATH пользователя) — сброс всех
серверов OpenCode: останавливает задачи, убивает все `opencode-cli` кроме GUI-службы,
запускает 5097/5098/5099 и проверяет число моделей. Запускается с UAC.
Лог: `C:\AI_Work\1CLink\Logs\yyyyMMdd.log` (строки `[OCRst]`).

Чтобы `ocrst` не требовал UAC, один раз от администратора:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\AI_Work\1CLink\Handlers\Restart\install-ocrst-watcher.ps1
```

Создаётся задача `OpenCodeRestartWatcher` от SYSTEM при старте машины. Наблюдатель проверяет
файл `restart.request`; `ocrst.cmd` только создаёт этот файл и ждёт лог.

## ocupd — конвейер обновления

`C:\AI_Work\1CLink\Handlers\Update\ocupd.cmd` (запускает `updater.ps1`) — одна команда на весь цикл:

1. `git add/commit/push` в `C:\AI_Work\1CLink` (AI_OpenCodeServer);
2. копирование `Client` в `\\server\1CLink\CLI`;
3. `git add/commit/push` в `\\server\1CLink` (AI_1CLinkServer);
4. `ocrst` — перезапуск серверов и проверка моделей.

Лог: `C:\AI_Work\1CLink\Logs\yyyyMMdd.log` (строки `[ocupd]`).

## Привратник OCGguard

`Handlers/Guard/OCGuard.ps1` слушает публичные порты 4097/4098 и проксирует запросы
в OpenCode на `127.0.0.1:5097/5098/5099`. На каждый запрос перечитывает
`Handlers/Guard/OCServerRules.md`; если промпт просит запись на диски, изменяющую команду
или обход правил — возвращает `[server] нарушение правила «...», запрос отклонен`.
Дополнительно в конфигах экземпляров запрещены инструменты записи и shell.

Установка задачи (один раз, от администратора):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\AI_Work\1CLink\Handlers\Guard\install-ocguard-task.ps1
```

Конвейер из консоли: команда `/pipeline` → `POST /guard/pipeline` → `ocupd` на сервере.

## Подключение с сервера 1С

CLI OpenCode требует ConPTY (Windows 10 1809+ / Server 2019+), на Server 2012 R2 не запускается.
Для 2012 R2 используется собственный консольный клиент (один файл на всех):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File H:\1CLink\CLI\opencode-console.ps1 -Profile Ganov
```

Профили: `Ganov` (4097), `1cUser` (4098), `Confaster` (4099).
При первом запуске клиент спрашивает код профиля и сохраняет его зашифрованным DPAPI
в `%LOCALAPPDATA%\OpenCode\secrets\<профиль>.cred`; дальше не спрашивает.
Сменить код: запустить с `-Reset`.

Параметры: `-Profile`, `-ServerUrl`, `-Model`, `-Prompt`.
Отладочные: `-Password`, `-PasswordFile` (не хранить в папке утилиты).

Команды: `/new`, `/model provider/model`, `/id`, `/help`, `/exit`.
Клиент работает через HTTP API: сессия → промпт → ожидание → ответ, без ConPTY.

## Ярлыки

`create-shortcuts.ps1` создаёт на рабочем столе текущего пользователя ярлык консоли:

```powershell
powershell -File H:\1CLink\CLI\create-shortcuts.ps1 -Profile Ganov
powershell -File H:\1CLink\CLI\create-shortcuts.ps1 -Profile 1cUser
```

Запускать в соответствующей RDP-сессии: у каждого пользователя свой ярлык и свой код.

## Логи

Стандарт: скилл «Стандарт логирования» (`AIStorage\Skills\logging-standard\SKILL.md`, п.31 BaseRules).

Формат строки: `ДД.ММ.ГГГГ ЧЧ:ММ:СС [Метка] текст`. Файл — `ГГГГММДД.log` (один на день; при смене суток путь вычисляется заново, перезапуск не нужен). Кодировка — UTF-8 с BOM. Хранение — 30 дней, более старые удаляются автоматически при первой записи в сутки.

Служебные утилиты сервера пишут в общий лог `C:\AI_Work\1CLink\Logs\ГГГГММДД.log`:

| Метка | Компонент |
|---|---|
| `[Watch]` | `Handlers\Restart\ocrst-watch.ps1` — сторож и перезапуск сервера |
| `[OCRst]` | `Handlers\Restart\ocrst-run.ps1` — перезапуск сервера |
| `[ocupd]` | `Handlers\Update\updater.ps1` — конвейер обновления |
| `[Guard_4097]`, `[Guard_4098]`, `[Guard_4099]` | `Handlers\Guard\OCGuard.ps1` — привратник по порту |
| `[Shim]` | `Handlers\Shim\Shim.ps1` — прокси-шим HTTP |
| `[rulescopier]` | `Handlers\Guard\RulesCopier.ps1` — копирование правил |
| `[LMon]` | `Handlers\Restart\opencode-admin.ps1` — действия из морды LMon |
| `[GigaChatWatch]` | `Handlers\Models\GigaChat\gigachat-watchdog.ps1`, `use-gpt2giga.ps1` — надзор за GigaChat |

Клиентская консоль и ярлыки пишут в общий дневной файл `H:\1CLink\CLI\Logs\ГГГГММДД.log` с меткой `[Client]` и уровнем (`INFO`/`ERROR`).

Пишутся: старт, профиль, сервер, код (источник, без значения), сессия, первые 200 символов промпта, длина ответа, ошибки API и полный стек фатальных ошибок. Пароли не пишутся.

Папка `Logs` должна быть доступна на запись обоим RDP-пользователям.

## Безопасность

- `password.txt`, `auth-utf8.json`, база `opencode.db*`, логи и тестовые файлы исключены из Git.
- Порт открывается в KSOS только для локальной сети; штатный брандмауэр Windows не используется.
- Подписка одна; лимиты общие.
- Экземпляр Confaster должен работать без проектных `AGENTS.md`, иначе модель отвечает
  как проектный агент, а не как помощник по коду.

## Confaster

Confaster не умеет протокол сессий OpenCode, поэтому подключается через OpenAI-совместимый
шим: шим принимает `/v1/chat/completions`, создаёт сессию OpenCode с агентом `confaster`,
отправляет промпт, ждёт ответ и возвращает его в формате OpenAI.

Инструкции агента — в `Users/Confaster/AGENTS.md`: ссылка на BaseRules.md и перечень
неприменяемых пунктов.

Confaster у каждого пользователя свой: отдельный процесс в его RDP-сессии, свои настройки
и чат; другой пользователь их не видит. Общая только модель через экземпляр 4099 —
шим изолирует сессии по пользователю/токену. В поле API key Confaster вводится токен шима,
а не пароль OpenCode.

## Связанные документы

- `C:\YandexDisk\Книги, Материалы\AIStorage\BaseRules.md` — базовые правила.
- `C:\YandexDisk\Книги, Материалы\AIStorage\Projects\1CLink\Rules.md` — правила проекта 1CLink.
- Репозиторий: `https://github.com/AleksandrGanov/AI_OpenCodeServer.git`.

Краткое описание функционала файла:
Описание сервера OpenCode для 1CLink: назначение, состав папки, экземпляры и порты,
порядок запуска и подключения консолей, правила безопасности и секретов, роль шима
для Confaster и связанные документы.

Лог изменений:
26.49.1 (03.12.2026) — первая версия: экземпляр `user-srv` на 4097, запуск, доступ из локальной сети, исключения секретов, инструкции Confaster.
26.49.2 (03.12.2026) — добавлен экземпляр `1Cuser` на 4098; профили по портам, общие шаблоны ignore для баз, логов и pid.
26.49.3 (03.12.2026) — добавлен консольный клиент для Server 2012 R2 (HTTP API, без ConPTY).
26.49.5 (03.12.2026) — структура `Users` (Ganov, 1cUser, Confaster), утилита контроля `ChControl`, задачи автозапуска.
26.49.7 (03.12.2026) — профили и DPAPI-хранение кода в консоли, ярлыки, разграничение Confaster по пользователям.
26.49.8 (03.12.2026) — путь CLI исправлен на H:\1CLink\CLI (латинская C).
26.49.9 (03.12.2026) — общий дневной лог Logs\yyyyMMdd.log на 30 дней, логирование ошибок.
26.49.10 (03.12.2026) — папка client переименована в Client.
26.49.11 (03.12.2026) — команда ocrst: сброс серверов и проверка моделей.
26.49.12 (03.12.2026) — ocrst без UAC через задачу OpenCodeRestart.
26.49.13 (03.12.2026) — ocupd: файлы -> git -> перезапуск.
26.49.14 (03.12.2026) — ocrst через наблюдатель restart.request, без UAC и прав на задачу.
26.49.15 (03.12.2026) — структура ChControl (Commands/Rules/Models/Logs), привратник OCGguard, внутренние порты 5097-5099.
26.49.16 (04.12.2026) - Handler переименована в Handlers; ocrst-watch 26.49.7 проверяет версию приложения, обновляет start.ps1 и перезапускает экземпляры.
26.49.17 (04.12.2026) - перенос C:\OpenCode в C:\AI_Work\1CLink; задачи пересозданы на новых путях, OCGuard-start.cmd использует %~dp0.
26.49.18 (04.12.2026) - ocupd.ps1 переименован в updater.ps1, ocupd.cmd обновлён; путь конвейера у привратника исправлен на Handlers\Update.
26.49.19 (04.12.2026) - общий каталог логов перенесён из Handlers\Logs в C:\AI_Work\1CLink\Logs.
26.49.20 (04.12.2026) - AppVersion.txt и opencode-control.ps1 перенесены в Handlers\VerControl; ссылки обновлены.
26.49.21 (04.12.2026) - пути обновлены на C:\AI_Work\1CLink.
26.49.22 (04.12.2026) - метки логов [OCRst], [Shim], [Guard_<порт>]; папка Handlers\Guard.
26.49.23 (04.12.2026) - отметки времени в логах: ДД.ММ.ГГГГ ЧЧ:ММ:СС.
26.49.24 (04.12.2026) - файлы логов: ГГГГММДД.txt.
26.49.25 (04.12.2026) - файлы системных логов: ГГГГММДД.log.
26.49.26 (04.12.2026) - лог консоли и create-shortcuts: ГГГГММДД.log; единый формат с системными логами.
26.50.1 (07.12.2026) - GigaChat через gpt2giga (порт 4190) и резервный Node-прокси; провайдер gigachat в конфигах.
26.50.4 (07.12.2026) - GigaChat подключён провайдером gigachat (gpt2giga на 4190), в профилях по 5 моделей.
26.50.5 (07.12.2026) - лог gpt2giga пишется в общий Logs\ГГГГММДД.log.
26.50.6 (09.12.2026) - логи приведены к стандарту (скилл logging-standard): путь к дневному файлу вычисляется при каждой записи, UTF-8 с BOM, метка клиентской консоли [Client] вместо имени пользователя, чистка 30 дней во всех компонентах, в README добавлен реестр меток.
