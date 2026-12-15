const crypto = require('crypto');
const fs = require('fs');
const path = require('path');
const express = require('express');
const { createRelay } = require('./relay');
const { attachRelayWebSocket } = require('./websocket');

function normalizeBaseUrl(value) {
  if (!value) return '';
  return String(value).replace(/\/+$/, '');
}

function str(value) {
  if (value === undefined || value === null) return '';
  return String(value).trim();
}

function templateCandidates(role) {
  const file = role === 'host' ? 'host.luau' : role === 'bots' ? 'bots.luau' : 'bot.luau';
  return [
    path.join(__dirname, '..', 'luau', file),
    path.join(__dirname, 'luau', file),
    path.join(__dirname, file),
  ];
}

function readTemplate(role) {
  const candidates = templateCandidates(role);
  for (const candidate of candidates) {
    if (fs.existsSync(candidate)) return fs.readFileSync(candidate, 'utf8');
  }
  throw new Error(`script template not found, looked in: ${candidates.join(', ')}`);
}

function identityFrom(source) {
  const body = source || {};
  return {
    token: str(body.token),
    role: str(body.role).toLowerCase(),
    sessionId: str(body.sessionId),
    username: str(body.username),
    displayName: str(body.displayName),
    userId: str(body.userId),
    executor: str(body.executor),
    placeId: str(body.placeId),
    jobId: str(body.jobId),
  };
}

function createApp(options) {
  const opts = options || {};
  const relay = opts.relay || createRelay();
  const botToken = opts.botToken || '';
  const app = express();
  app.set('trust proxy', true);
  app.use(express.json({ limit: '64kb' }));

  function tokenOk(candidate) {
    if (!botToken) return true;
    const a = crypto.createHash('sha256').update(String(candidate || '')).digest();
    const b = crypto.createHash('sha256').update(String(botToken)).digest();
    return crypto.timingSafeEqual(a, b);
  }

  function requireToken(req, res, candidate) {
    if (tokenOk(candidate)) return true;
    console.warn(`[relay] ${new Date().toISOString()} unauthorized ${req.method} ${req.path} from ${req.ip || 'unknown'}`);
    res.status(403).json({ ok: false, code: 'unauthorized', reason: 'Invalid token - re-run your loadstring' });
    return false;
  }

  function requestBaseUrl(req) {
    return normalizeBaseUrl(`${req.protocol}://${req.get('host')}`);
  }

  function serveScript(role, req, res) {
    const token = str(req.query.token);
    if (!tokenOk(token)) {
      console.warn(`[relay] ${new Date().toISOString()} unauthorized script fetch /${role} from ${req.ip || 'unknown'}`);
      return res.status(403).type('text/plain').send('forbidden\n');
    }
    let template;
    try {
      template = readTemplate(role);
    } catch (err) {
      console.error('[api] template error:', err.message);
      return res.status(500).type('text/plain').send('script template missing on server\n');
    }
    const script = template
      .split('__BASE_URL__').join(requestBaseUrl(req))
      .split('__TOKEN__').join(botToken || token);
    return res.type('text/plain').send(script);
  }

  app.get('/', (req, res) => {
    res.json({
      ok: true,
      service: 'bots-script-relay',
      botsOnline: relay.onlineBots().length,
      uptime: process.uptime(),
    });
  });

  app.get('/health', (req, res) => {
    res.json({
      ok: true,
      service: 'bots-script-relay',
      botsOnline: relay.onlineBots().length,
      uptime: process.uptime(),
    });
  });

  app.get('/bot', (req, res) => serveScript('bot', req, res));
  app.get('/host', (req, res) => serveScript('host', req, res));
  app.get('/bots', (req, res) => serveScript('bots', req, res));
  app.get('/script', (req, res) => {
    const requested = str(req.query.role).toLowerCase();
    const role = requested === 'host' ? 'host' : requested === 'bots' ? 'bots' : 'bot';
    serveScript(role, req, res);
  });

  function handleSync(req, res) {
    const info = identityFrom(req.body || {});
    if (!requireToken(req, res, info.token)) return;
    if ((info.role !== 'bot' && info.role !== 'bots' && info.role !== 'host') || !info.sessionId || !info.username) {
      return res.status(400).json({
        ok: false,
        code: 'missing_fields',
        reason: 'Missing role, sessionId or username',
      });
    }
    const record = relay.register(info);
    if (!record) {
      return res.status(400).json({ ok: false, code: 'missing_fields', reason: 'Missing role, sessionId...' });
    }
    const messages = relay.drain(record.sessionId);
    return res.json({ ok: true, messages, hostLocation: relay.hostLocation(), serverTime: Date.now() });
  }

  app.post('/sync', handleSync);
  app.post('/heartbeat', handleSync);

  app.post('/command', (req, res) => {
    const info = identityFrom(req.body || {});
    if (!requireToken(req, res, info.token)) return;
    if (info.role !== 'host' || !info.sessionId || !info.username) {
      return res.status(403).json({
        ok: false,
        code: 'unauthorized',
        reason: 'Only the host can send commands',
      });
    }
    const host = relay.register(info);
    const raw = str((req.body || {}).raw);
    if (!raw) {
      return res.status(400).json({ ok: false, code: 'missing_fields', reason: 'Missing command text' });
    }
    const plan = relay.planCommand(raw, host);
    const summary = relay.dispatch(plan, host, 'http');
    return res.json({
      ok: true,
      id: summary.id,
      dispatched: summary.dispatched,
      errors: summary.errors,
      roster: summary.roster,
      help: summary.help,
    });
  });

  app.post('/result', (req, res) => {
    const info = identityFrom(req.body || {});
    if (!requireToken(req, res, info.token)) return;
    const record = relay.getBySession(info.sessionId) || relay.register(info);
    if (!record || (record.role !== 'bot' && record.role !== 'bots')) {
      return res.status(403).json({ ok: false, code: 'unauthorized', reason: 'Only bots can send results' });
    }
    relay.handleResult(record, req.body || {});
    return res.json({ ok: true });
  });

  app.post('/notice', (req, res) => {
    const info = identityFrom(req.body || {});
    if (!requireToken(req, res, info.token)) return;
    const record = relay.getBySession(info.sessionId) || relay.register(info);
    if (!record || (record.role !== 'bot' && record.role !== 'bots')) {
      return res.status(403).json({ ok: false, code: 'unauthorized', reason: 'Only bots can send notices' });
    }
    relay.handleNotice(record, req.body || {});
    return res.json({ ok: true });
  });

  app.post('/leave', (req, res) => {
    const info = identityFrom(req.body || {});
    if (!requireToken(req, res, info.token)) return;
    const record = relay.getBySession(info.sessionId);
    if (record) relay.markOffline(record.sessionId, 'left the game');
    return res.json({ ok: true });
  });

  app.use((req, res) => {
    res.status(404).json({ ok: false, code: 'not_found', reason: 'Not found' });
  });

  return app;
}

async function main() {
  const port = Number(process.env.PORT || 3000);
  const botToken = process.env.BOT_TOKEN || '';
  const relay = createRelay();
  const app = createApp({ relay, botToken });

  const sweeper = setInterval(() => {
    relay.prune();
  }, 5000);
  sweeper.unref();

  const server = app.listen(port, () => {
    console.log(`[relay] listening on port ${port}`);
    if (!botToken) {
      console.log('[relay] BOT_TOKEN is not set - relay is OPEN, anyone who finds this URL can command your bots');
      console.log('[relay] set BOT_TOKEN on Render and use it in your /bot and /host loadstrings');
    }
  });
  attachRelayWebSocket(server, { relay, botToken });
}

if (require.main === module) {
  main().catch((err) => {
    console.error('[fatal]', err);
    process.exit(1);
  });
}

module.exports = { createApp, readTemplate, templateCandidates, normalizeBaseUrl };
