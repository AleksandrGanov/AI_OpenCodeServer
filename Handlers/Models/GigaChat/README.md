# GigaChat для OpenCode

Основной прокси — **gpt2giga** (официальный, Python, порт 4190). Резервный — Node-прокси
`gigachat-proxy.js`, включается сторожем автоматически, если gpt2giga не отвечает.

## Состав

| Файл / папка | Назначение |
|---|---|
| `.venv\` | Python-окружение с gpt2giga (не в git) |
| `.env` | настройки gpt2giga и ключ GigaChat (не в git) |
| `.env.example` | шаблон настроек |
| `start-gigachat-proxy.cmd` | запуск gpt2giga |
| `gigachat-watchdog.ps1` | проверка здоровья и переключение на резерв |
| `use-gpt2giga.ps1` | возврат с резерва на gpt2giga |
| `gigachat-proxy.js` | резервный Node-прокси (та же логика OAuth) |
| `start-gigachat-fallback.cmd` | ручной запуск резерва |
| `install-gigachat-proxy-task.ps1` | задачи `GigaChatProxy` и `GigaChatWatchdog` |

## Настройка

1. В GigaChat Studio создай проект и получи **ключ авторизации** (Base64), scope
   `GIGACHAT_API_PERS` (физлицо), `GIGACHAT_API_B2B` или `GIGACHAT_API_CORP`.
2. Заполни в `.env` строку `GIGACHAT_CREDENTIALS=`.
3. Сертификаты Минцифры отдельно ставить не нужно: gpt2giga использует встроенный
   корневой сертификат (`GIGACHAT_USE_BUNDLED_CA=True`).
4. Запусти от администратора:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\AI_Work\1CLink\Handlers\Models\GigaChat\install-gigachat-proxy-task.ps1"
```

5. Проверка:

```powershell
Invoke-WebRequest "http://127.0.0.1:4190/health" -UseBasicParsing
Invoke-RestMethod "http://127.0.0.1:4190/v1/models" -Headers @{ Authorization = "Bearer 1clink-local" }
```

## Резерв

Сторож `GigaChatWatchdog` раз в минуту проверяет `/health`:

- gpt2giga отвечает — ничего не делает;
- не отвечает — перезапускает задачу `GigaChatProxy`;
- после повторной неудачи отключает `GigaChatProxy` и поднимает Node-прокси на 4190.

Вернуться на основной после исправления:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\AI_Work\1CLink\Handlers\Models\GigaChat\use-gpt2giga.ps1"
```

## OpenCode

Конфиги экземпляров уже содержат провайдера `gigachat`:

```jsonc
"provider": {
  "gigachat": {
    "name": "GigaChat",
    "env": ["GIGACHAT_API_KEY"],
    "npm": "@ai-sdk/openai-compatible",
    "options": {
      "baseURL": "http://127.0.0.1:4190/v1",
      "apiKey": "1clink-local"
    },
    "models": {
      "GigaChat-2-Max": {}, "GigaChat-2-Pro": {}, "GigaChat-2-Lite": {}, "GigaChat-3-Ultra": {}
    }
  }
}
```

## Логи

- Основной: `C:\AI_Work\1CLink\Logs\ГГГГММДД.log` (строки gpt2giga в его формате).
- Сторож и резерв: тот же файл, метки `[GigaChatWatch]`, `[GigaChat]`.
