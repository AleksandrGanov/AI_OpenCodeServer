// Версия файла: 26.50.3 от 07.12.2026
// Название файла: gigachat-proxy.js
// Локальный OpenAI-совместимый прокси к GigaChat API: сам получает и обновляет
// OAuth-токен (30 минут), принимает запросы OpenCode на 127.0.0.1 и пересылает их
// в https://api.giga.chat/v1. Без внешних зависимостей, только Node.js.

const http = require('http');
const https = require('https');
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const configPath = path.join(__dirname, 'gigachat-proxy.jsonc');

// loadConfig: читает JSONC (с // и /* */ комментариями) и возвращает объект настроек.
function loadConfig(file) {
    let text = fs.readFileSync(file, 'utf8');
    if (text.charCodeAt(0) === 0xFEFF) { text = text.substring(1); }
    let out = '';
    let inString = false;
    let escaped = false;
    let inLine = false;
    let inBlock = false;
    for (let i = 0; i < text.length; i++) {
        const c = text[i];
        const n = text[i + 1];
        if (inLine) { if (c === '\n') { inLine = false; out += c; } continue; }
        if (inBlock) { if (c === '*' && n === '/') { inBlock = false; i++; } continue; }
        if (inString) {
            out += c;
            if (escaped) { escaped = false; }
            else if (c === '\\') { escaped = true; }
            else if (c === '"') { inString = false; }
            continue;
        }
        if (c === '"') { inString = true; out += c; continue; }
        if (c === '/' && n === '/') { inLine = true; i++; continue; }
        if (c === '/' && n === '*') { inBlock = true; i++; continue; }
        out += c;
    }
    return JSON.parse(out);
}

const config = loadConfig(configPath);
const envCfg = loadEnv(path.join(__dirname, '.env'));
if (!config.authorizationKey && !config.clientId && envCfg.GIGACHAT_CREDENTIALS) { config.authorizationKey = envCfg.GIGACHAT_CREDENTIALS; }
if (envCfg.GIGACHAT_SCOPE) { config.scope = envCfg.GIGACHAT_SCOPE; }
if (envCfg.GIGACHAT_BASE_URL) { config.baseUrl = envCfg.GIGACHAT_BASE_URL; }
const logDir = config.logDir || 'C:\\AI_Work\\1CLink\\Logs';
try { fs.mkdirSync(logDir, { recursive: true }); } catch (e) { }

// pad: добавляет ведущий ноль.
function pad(n) { return (n < 10 ? '0' : '') + n; }

// logLine: пишет строку в общий дневной лог с меткой [GigaChat] (правило 31).
function logLine(message) {
    const now = new Date();
    const line = pad(now.getDate()) + '.' + pad(now.getMonth() + 1) + '.' + now.getFullYear() + ' ' +
        pad(now.getHours()) + ':' + pad(now.getMinutes()) + ':' + pad(now.getSeconds()) + ' [GigaChat] ' + message;
    try {
        const file = path.join(logDir, now.getFullYear() + pad(now.getMonth() + 1) + pad(now.getDate()) + '.log');
        fs.appendFileSync(file, line + '\r\n', 'utf8');
    } catch (e) { }
}

// loadEnv: читает .env (KEY=VALUE) — резерв берёт те же ключи GigaChat, что и gpt2giga.
function loadEnv(file) {
    const map = {};
    try {
        for (const line of fs.readFileSync(file, 'utf8').split(/\r?\n/)) {
            const s = line.trim();
            if (!s || s.startsWith('#')) { continue; }
            const i = s.indexOf('=');
            if (i < 0) { continue; }
            let v = s.substring(i + 1).trim();
            if ((v.startsWith('"') && v.endsWith('"')) || (v.startsWith("'") && v.endsWith("'"))) { v = v.substring(1, v.length - 1); }
            map[s.substring(0, i).trim()] = v;
        }
    } catch (e) { }
    return map;
}
// getAuthorizationKey: ключ Basic из конфига (готовый или собранный из clientId/secret).
function getAuthorizationKey() {
    if (config.authorizationKey && config.authorizationKey.length > 0) { return config.authorizationKey; }
    if (config.clientId && config.clientSecret) {
        return Buffer.from(config.clientId + ':' + config.clientSecret).toString('base64');
    }
    return '';
}

let tokenValue = '';
let tokenExpires = 0;
let tokenPending = null;

// getToken: возвращает действующий access_token, при необходимости обновляет его.
async function getToken(force) {
    if (!force && tokenValue && Date.now() < tokenExpires - 60000) { return tokenValue; }
    if (tokenPending) { return tokenPending; }
    tokenPending = new Promise((resolve, reject) => {
        const key = getAuthorizationKey();
        if (!key) { reject(new Error('не задан authorizationKey или clientId/clientSecret')); return; }
        const url = new URL(config.oauthUrl || 'https://ngw.devices.sberbank.ru:9443/api/v2/oauth');
        const body = 'scope=' + encodeURIComponent(config.scope || 'GIGACHAT_API_PERS');
        const req = https.request({
            hostname: url.hostname,
            port: url.port || 443,
            path: url.pathname + url.search,
            method: 'POST',
            rejectUnauthorized: config.insecureTLS ? false : true,
            headers: {
                'Authorization': 'Basic ' + key,
                'RqUID': crypto.randomUUID(),
                'Content-Type': 'application/x-www-form-urlencoded',
                'Accept': 'application/json',
                'Content-Length': Buffer.byteLength(body)
            }
        }, (res) => {
            let data = '';
            res.setEncoding('utf8');
            res.on('data', (chunk) => { data += chunk; });
            res.on('end', () => {
                try {
                    const parsed = JSON.parse(data);
                    if (!parsed.access_token) { reject(new Error('OAuth: ' + data)); return; }
                    tokenValue = parsed.access_token;
                    tokenExpires = parsed.expires_at ? parsed.expires_at * 1000 : Date.now() + 29 * 60000;
                    logLine('токен получен');
                    resolve(tokenValue);
                } catch (e) { reject(new Error('OAuth: ' + e.message + ' ' + data)); }
            });
        });
        req.on('error', (e) => reject(e));
        req.setTimeout(30000, () => { req.destroy(new Error('OAuth timeout')); });
        req.write(body);
        req.end();
    });
    try { return await tokenPending; } finally { tokenPending = null; }
}

// sendJson: ответ в формате JSON.
function sendJson(res, status, obj) {
    const body = JSON.stringify(obj);
    res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Content-Length': Buffer.byteLength(body) });
    res.end(body);
}

// proxyRequest: пересылает запрос в GigaChat; при 401 один раз обновляет токен и повторяет.
function proxyRequest(req, res, body, allowRetry) {
    getToken(false).then((token) => {
        const base = new URL(config.baseUrl || 'https://api.giga.chat/v1');
        const subPath = req.url.replace(/^\/v1/, '');
        const options = {
            hostname: base.hostname,
            port: base.port || 443,
            path: base.pathname.replace(/\/$/, '') + subPath,
            method: req.method,
            rejectUnauthorized: config.insecureTLS ? false : true,
            headers: {
                'Authorization': 'Bearer ' + token,
                'Content-Type': req.headers['content-type'] || 'application/json',
                'Accept': req.headers['accept'] || 'application/json'
            }
        };
        if (body && body.length > 0) { options.headers['Content-Length'] = body.length; }
        const upstream = https.request(options, (up) => {
            if (up.statusCode === 401 && allowRetry) {
                up.resume();
                logLine('401 от GigaChat, обновляю токен');
                getToken(true).then(() => proxyRequest(req, res, body, false)).catch((e) => sendJson(res, 502, { error: { message: e.message } }));
                return;
            }
            const headers = {};
            ['content-type', 'cache-control', 'x-request-id'].forEach((h) => {
                if (up.headers[h]) { headers[h] = up.headers[h]; }
            });
            res.writeHead(up.statusCode, headers);
            up.pipe(res);
        });
        upstream.on('error', (e) => {
            logLine('ошибка запроса: ' + e.message);
            if (!res.headersSent) { sendJson(res, 502, { error: { message: 'GigaChat: ' + e.message } }); } else { res.end(); }
        });
        upstream.setTimeout(config.timeoutMs || 300000, () => { upstream.destroy(new Error('timeout')); });
        if (body && body.length > 0) { upstream.write(body); }
        upstream.end();
    }).catch((e) => {
        logLine('ошибка токена: ' + e.message);
        if (!res.headersSent) { sendJson(res, 502, { error: { message: e.message } }); }
    });
}

// authorized: проверка локального токена (если задан в конфиге).
function authorized(req) {
    if (!config.localToken) { return true; }
    const auth = req.headers['authorization'] || '';
    return auth === 'Bearer ' + config.localToken;
}

const server = http.createServer((req, res) => {
    if (req.url === '/health') {
        sendJson(res, 200, { ok: true, fallback: true, token: !!tokenValue });
        return;
    }
    if (!authorized(req)) { sendJson(res, 401, { error: { message: 'unauthorized' } }); return; }
    if (req.method === 'GET' && req.url.replace(/\?.*$/, '') === '/v1/models') {
        const models = (config.models || []).map((id) => ({ id: id, object: 'model', owned_by: 'gigachat' }));
        sendJson(res, 200, { object: 'list', data: models });
        return;
    }
    if (!req.url.startsWith('/v1/')) { sendJson(res, 404, { error: { message: 'not found' } }); return; }
    const chunks = [];
    let size = 0;
    req.on('data', (chunk) => {
        size += chunk.length;
        if (size > 60 * 1024 * 1024) { req.destroy(); return; }
        chunks.push(chunk);
    });
    req.on('end', () => {
        const body = Buffer.concat(chunks);
        logLine('запрос: ' + req.method + ' ' + req.url + ' (' + body.length + ' байт)');
        proxyRequest(req, res, body, true);
    });
    req.on('error', () => { try { res.destroy(); } catch (e) { } });
});

server.listen(config.port || 4190, config.host || '127.0.0.1', () => {
    logLine('прокси запущен: http://' + (config.host || '127.0.0.1') + ':' + (config.port || 4190) + ' -> ' + (config.baseUrl || 'https://api.giga.chat/v1'));
});

process.on('SIGTERM', () => { server.close(() => process.exit(0)); });
process.on('SIGINT', () => { server.close(() => process.exit(0)); });

// Краткое описание функционала файла:
// Принимает OpenAI-совместимые запросы OpenCode на 127.0.0.1:4190, получает и обновляет
// OAuth-токен GigaChat, пересылает запросы в api.giga.chat и пишет лог с меткой [GigaChat].

// Лог изменений:
// 26.50.1 (07.12.2026) — первая версия.
// 26.50.2 (07.12.2026) — /health помечает резервный режим (fallback=true).
// 26.50.3 (07.12.2026) — ключ GigaChat берётся из общего .env, если не задан в JSONC.
