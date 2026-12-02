<!-- Версия файла: 26.49.5 от 03.12.2026 -->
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
| `ChControl/opencode-control.ps1` | утилита контроля: status/start/stop/restart/install/migrate |
| `client/opencode-console.ps1` | консольный клиент для Server 2012 R2 |
| `.gitignore` | исключения: секреты, база сессий, логи, тестовые файлы |

## Экземпляры

| Экземпляр | Порт | База и конфиг | Состояние |
|---|---|---|---|
| GUI OpenCode | служба | по умолчанию, каталог пользователя | отдельно, приватно |
| `Ganov` | 4097 | `C:\OpenCode\Users\Ganov` | работает |
| `1cUser` | 4098 | `C:\OpenCode\Users\1cUser` | работает |
| `Confaster` | 4099 | `C:\OpenCode\Users\Confaster` | план (шим) |

Логин у всех — `opencode`, пароли разные (файлы `password.txt` в папках экземпляров).

Доступ только из локальной сети `192.168.1.0/24`. Туннельные адреса и `127.0.0.1`
для внешних клиентов не используются.

## Запуск

Автозапуск: задачи `OpenCodeServer4097` (Ganov) и `OpenCodeServer4098` (1cUser), запуск от SYSTEM при старте машины.

Ручной запуск:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\OpenCode\Users\Ganov\start.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File C:\OpenCode\Users\1cUser\start.ps1
```

Проверка:

```powershell
curl.exe -s -u "opencode:<пароль>" "http://192.168.1.69:4097/api/info"
curl.exe -s -u "opencode:<пароль>" "http://192.168.1.69:4098/api/info"
```

Пароли: `C:\OpenCode\Users\<профиль>\password.txt`, в репозиторий не попадают.

## Утилита контроля

```powershell
powershell -File C:\OpenCode\ChControl\opencode-control.ps1 -Action status
powershell -File C:\OpenCode\ChControl\opencode-control.ps1 -Action restart -Profile Ganov
```

Действия: `status`, `start`, `stop`, `restart`, `install` (создать задачи), `migrate`.
Для `start/stop/restart/install/migrate` нужны права администратора.

## Подключение с сервера 1С

CLI OpenCode требует ConPTY (Windows 10 1809+ / Server 2019+), на Server 2012 R2 не запускается.
Для 2012 R2 используется собственный консольный клиент:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File C:\OpenCode\client\opencode-console.ps1
```

Параметры:

- `-ServerUrl` — по умолчанию `http://192.168.1.69:4097`;
- `-PasswordFile` — по умолчанию `C:\OpenCode\Users\Ganov\password.txt`;
- `-Model` — по умолчанию `opencode-go/deepseek-v4.1-flash`;
- `-Prompt` — разовый запрос без интерактивного режима.

Команды: `/new`, `/model provider/model`, `/id`, `/help`, `/exit`.
Клиент работает через HTTP API: сессия → промпт → ожидание → ответ, без ConPTY.
Для программиста — свой экземпляр на 4098, свой пароль, своя база и конфиг.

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
