const crypto = require('crypto');

const ONLINE_MS = 30000;
const COMMAND_KEEP_MS = 10 * 60 * 1000;
const QUEUE_LIMIT = 100;

const TARGET_FIRST_VERBS = new Set(['tp', 'follow', 'guard']);
const BOTS_ONLY_VERBS = new Set(['bots', 'ping', 'jump', 'respawn', 'unfollow', 'leave', 'disconnect', 'disablereconnect']);
const COMMAND_ALIASES = { goto: 'tp', teleport: 'tp', tpto: 'tp', tpbots: 'tp', fetch: 'bring', reset: 'respawn' };
const META_VERBS = new Set(['list', 'online']);

function parseCommand(raw) {
  const text = String(raw || '');
  const tokens = [];
  let current = '';
  let quote = null;
  let escaped = false;
  let hasToken = false;
  for (const ch of text) {
    if (escaped) {
      current += ch;
      hasToken = true;
      escaped = false;
      continue;
    }
    if (ch === '\\' && quote) {
      escaped = true;
      continue;
    }
    if (quote) {
      if (ch === quote) {
        quote = null;
      } else {
        current += ch;
      }
      hasToken = true;
      continue;
    }
    if (ch === '"' || ch === "'") {
      quote = ch;
      hasToken = true;
      continue;
    }
    if (/\s/.test(ch)) {
      if (hasToken) {
        tokens.push(current);
        current = '';
        hasToken = false;
      }
      continue;
    }
    current += ch;
    hasToken = true;
  }
  if (hasToken) tokens.push(current);
  return tokens;
}

function lower(value) {
  return String(value == null ? '' : value).trim().toLowerCase();
}

function splitList(value) {
  return String(value == null ? '' : value)
    .split(',')
    .map((item) => item.trim())
    .filter(Boolean);
}

function str(value) {
  if (value === undefined || value === null) return '';
  return String(value).trim();
}

function botLabel(record) {
  if (!record) return 'Unknown bot';
  const name = record.username || 'Unknown';
  if (record.displayName && lower(record.displayName) !== lower(record.username)) {
    return `${name} (${record.displayName})`;
  }
  return name;
}

function publicClient(record) {
  return {
    username: record.username || '',
    displayName: record.displayName || '',
    userId: record.userId || '',
  };
}

function createRelay(options) {
  const opts = options || {};
  const nowFn = typeof opts.now === 'function' ? opts.now : Date.now;
  const clients = new Map();
  const commands = new Map();

  function logEvent(message) {
    console.log(`[relay] ${new Date().toISOString()} ${message}`);
  }

  function sessionTag(recordOrId) {
    const id = typeof recordOrId === 'string' ? recordOrId : recordOrId && recordOrId.sessionId;
    return id ? String(id).slice(0, 8) : 'unknown';
  }

  function isOnline(record, now) {
    const at = now == null ? nowFn() : now;
    return Boolean(record && record.online && at - Number(record.lastSeenAt || 0) <= ONLINE_MS);
  }

  function findByIdentity(role, username) {
    const wanted = lower(username);
    if (!wanted) return null;
    for (const record of clients.values()) {
      if (record.role === role && lower(record.username) === wanted) return record;
    }
    return null;
  }

  function notifyHosts(level, message, exceptSessionId) {
    const msg = {
      type: 'notice',
      level: ['info', 'ok', 'warn', 'error'].includes(level) ? level : 'info',
      message: String(message || ''),
      ts: Date.now(),
    };
    let count = 0;
    for (const record of Array.from(clients.values())) {
      if (record.role !== 'host') continue;
      if (exceptSessionId && record.sessionId === exceptSessionId) continue;
      if (!isOnline(record)) continue;
      if (enqueue(record, msg)) count += 1;
    }
    return count;
  }

  function enqueue(record, message) {
    if (!record) return false;
    if (typeof record.send === 'function') {
      try {
        if (record.send(message) !== false) return true;
      } catch (err) {}
    }
    record.queue.push(message);
    while (record.queue.length > QUEUE_LIMIT) record.queue.shift();
    return true;
  }

  function flushQueue(record) {
    if (!record || typeof record.send !== 'function') return 0;
    let sent = 0;
    while (record.queue.length) {
      const message = record.queue[0];
      let ok = false;
      try {
        ok = record.send(message) !== false;
      } catch (err) {
        ok = false;
      }
      if (!ok) break;
      record.queue.shift();
      sent += 1;
    }
    return sent;
  }

  function register(info) {
    const source = info || {};
    const role = lower(source.role);
    const sessionId = str(source.sessionId);
    const username = str(source.username);
    if ((role !== 'bot' && role !== 'bots' && role !== 'host') || !sessionId || !username) return null;

    let record = clients.get(sessionId) || null;
    const byIdentity = findByIdentity(role, username);
    if (byIdentity && byIdentity !== record) {
      if (record && record.role === byIdentity.role && lower(record.username) === lower(byIdentity.username)) {
        record = byIdentity;
      } else {
        if (typeof byIdentity.closeSocket === 'function') {
          try {
            byIdentity.closeSocket();
          } catch (err) {}
        }
        clients.delete(byIdentity.sessionId);
        record = byIdentity;
      }
    }
    const isNewIdentity = !record;
    const wasOffline = record ? !isOnline(record) : false;
    const prevPlaceId = record ? record.placeId || '' : '';
    const prevJobId = record ? record.jobId || '' : '';
    if (!record) {
      record = {
        sessionId,
        role,
        username: '',
        displayName: '',
        userId: '',
        executor: '',
        placeId: '',
        jobId: '',
        connectedAt: nowFn(),
        lastSeenAt: nowFn(),
        leftAt: null,
        online: false,
        queue: [],
        send: null,
        closeSocket: null,
        socketRef: null,
      };
    }
    if (record.sessionId !== sessionId) {
      clients.delete(record.sessionId);
      record.sessionId = sessionId;
      record.connectedAt = nowFn();
    }
    record.role = role;
    record.username = username;
    if (str(source.displayName)) record.displayName = str(source.displayName);
    if (!record.displayName) record.displayName = username;
    if (str(source.userId)) record.userId = str(source.userId);
    if (str(source.executor)) record.executor = str(source.executor);
    if (str(source.placeId) || str(source.place_id)) record.placeId = str(source.placeId || source.place_id);
    if (str(source.jobId) || str(source.job_id)) record.jobId = str(source.jobId || source.job_id);
    record.online = true;
    record.leftAt = null;
    record.lastSeenAt = nowFn();
    clients.set(record.sessionId, record);

    if ((role === 'bot' || role === 'bots') && (isNewIdentity || wasOffline)) {
      logEvent(`bot connected: ${sessionTag(record)} executor=${record.executor || 'unknown'} place=${record.placeId || 'unknown'}`);
      notifyHosts('info', `${botLabel(record)} connected`);
    }
    if (role === 'host' && (isNewIdentity || wasOffline)) {
      logEvent(`host connected: ${sessionTag(record)}`);
      enqueue(record, { type: 'roster', bots: listBots(), ts: Date.now() });
    }
    if (
      role === 'host' &&
      !isNewIdentity &&
      record.jobId &&
      (prevJobId !== record.jobId || prevPlaceId !== record.placeId)
    ) {
      logEvent(`host moved: ${sessionTag(record)} -> place ${record.placeId} job ${String(record.jobId).slice(0, 8)}`);
      const moved = hostMovedMessage(record);
      for (const client of Array.from(clients.values())) {
        if ((client.role === 'bot' || client.role === 'bots') && isOnline(client)) enqueue(client, moved);
      }
    }
    if ((role === 'bot' || role === 'bots') && (isNewIdentity || wasOffline)) {
      const host = newestOnlineHost();
      if (host && host.jobId && (host.jobId !== record.jobId || host.placeId !== record.placeId)) {
        enqueue(record, hostMovedMessage(host));
      }
    }
    return record;
  }

  function touch(sessionId, info) {
    const record = clients.get(str(sessionId));
    if (!record) return null;
    const source = info || {};
    if (str(source.displayName)) record.displayName = str(source.displayName);
    if (str(source.username)) record.username = str(source.username);
    if (str(source.userId)) record.userId = str(source.userId);
    if (str(source.executor)) record.executor = str(source.executor);
    if (str(source.placeId) || str(source.place_id)) record.placeId = str(source.placeId || source.place_id);
    if (str(source.jobId) || str(source.job_id)) record.jobId = str(source.jobId || source.job_id);
    record.online = true;
    record.leftAt = null;
    record.lastSeenAt = nowFn();
    return record;
  }

  function getBySession(sessionId) {
    return clients.get(str(sessionId)) || null;
  }

  function setSocket(sessionId, socketInfo) {
    const record = clients.get(str(sessionId));
    if (!record || !socketInfo) return null;
    if (record.socketRef && record.socketRef !== socketInfo.ref && typeof record.closeSocket === 'function') {
      try {
        record.closeSocket();
      } catch (err) {}
    }
    record.send = typeof socketInfo.send === 'function' ? socketInfo.send : null;
    record.closeSocket = typeof socketInfo.close === 'function' ? socketInfo.close : null;
    record.socketRef = socketInfo.ref || null;
    flushQueue(record);
    return record;
  }

  function clearSocket(sessionId, ref) {
    const record = clients.get(str(sessionId));
    if (!record) return;
    if (ref && record.socketRef !== ref) return;
    record.send = null;
    record.closeSocket = null;
    record.socketRef = null;
  }

  function markOffline(sessionId, reason) {
    const record = clients.get(str(sessionId));
    if (!record || !record.online) return false;
    const label = botLabel(record);
    const tag = sessionTag(record);
    record.send = null;
    record.closeSocket = null;
    record.socketRef = null;
    if ((record.role === 'bot' || record.role === 'bots')) {
      const suffix = reason ? ` (${reason})` : '';
      logEvent(`bot disconnected: ${tag}${suffix}`);
      notifyHosts('warn', `${label} disconnected${suffix}`);
    } else {
      logEvent(`host disconnected: ${tag}`);
    }
    clients.delete(record.sessionId);
    return true;
  }

  function drain(sessionId) {
    const record = clients.get(str(sessionId));
    if (!record) return [];
    const messages = record.queue.slice();
    record.queue.length = 0;
    return messages;
  }

  function listBots() {
    const now = nowFn();
    return Array.from(clients.values())
      .filter((record) => (record.role === 'bot' || record.role === 'bots'))
      .filter((record) => isOnline(record, now))
      .sort((a, b) => {
        const ao = isOnline(a, now) ? 0 : 1;
        const bo = isOnline(b, now) ? 0 : 1;
        if (ao !== bo) return ao - bo;
        return String(a.username).localeCompare(String(b.username));
      })
      .map((record) => ({
        username: record.username,
        displayName: record.displayName,
        userId: record.userId,
        executor: record.executor,
        placeId: record.placeId,
        online: isOnline(record, now),
        lastSeenAt: record.lastSeenAt ? new Date(record.lastSeenAt).toISOString() : null,
      }));
  }

  function onlineBots() {
    const now = nowFn();
    return Array.from(clients.values()).filter(
      (record) => (record.role === 'bot' || record.role === 'bots') && isOnline(record, now)
    );
  }

  function newestOnlineHost() {
    const now = nowFn();
    const hosts = Array.from(clients.values())
      .filter((record) => record.role === 'host' && isOnline(record, now) && record.jobId)
      .sort((a, b) => Number(b.lastSeenAt || 0) - Number(a.lastSeenAt || 0));
    return hosts[0] || null;
  }

  function hostLocation() {
    const host = newestOnlineHost();
    if (!host) return null;
    return {
      placeId: host.placeId,
      jobId: host.jobId,
      username: host.username,
      displayName: host.displayName,
    };
  }

  function hostMovedMessage(record) {
    return {
      type: 'host_moved',
      placeId: record.placeId,
      jobId: record.jobId,
      username: record.username,
      displayName: record.displayName,
      ts: Date.now(),
    };
  }

  function resolveSelectors(tokens) {
    const now = nowFn();
    const bots = Array.from(clients.values()).filter((record) => (record.role === 'bot' || record.role === 'bots'));
    const online = bots.filter((record) => isOnline(record, now));
    const matched = [];
    const seen = new Set();
    const errors = [];

    function add(record) {
      if (!record || seen.has(record.sessionId)) return;
      seen.add(record.sessionId);
      matched.push(record);
    }

    const flatTokens = tokens.flatMap((token) => splitList(token));
    for (const token of flatTokens) {
      const wanted = lower(token);
      if (!wanted) continue;
      if (wanted === 'all' || wanted === 'alll' || wanted === '*') {
        if (!online.length) {
          errors.push('No bots are online.');
        } else {
          for (const record of online) add(record);
        }
        continue;
      }
      let pool = online.filter((record) => lower(record.username) === wanted);
      if (!pool.length) pool = online.filter((record) => lower(record.displayName) === wanted);
      if (!pool.length) {
        pool = online.filter(
          (record) =>
            lower(record.username).startsWith(wanted) || lower(record.displayName).startsWith(wanted)
        );
      }
      if (pool.length === 1) {
        add(pool[0]);
        continue;
      }
      if (pool.length > 1) {
        errors.push(
          `Bot name "${token}" is ambiguous (matches ${pool.map(botLabel).join(', ')}). Use the exact username.`
        );
        continue;
      }
      const offline = bots.filter(
        (record) =>
          !isOnline(record, now) &&
          (lower(record.username) === wanted || lower(record.displayName) === wanted)
      );
      if (offline.length) {
        errors.push(`Bot "${token}" is offline.`);
      } else if (online.length) {
        errors.push(
          `Bot "${token}" not found. Online bots: ${online.map((record) => record.username).join(', ')}`
        );
      } else {
        errors.push(`Bot "${token}" not found. No bots are online.`);
      }
    }
    return { matched, errors };
  }

  const USAGE = {
    bots: 'bots [bots...]',
    bring: 'bring [to <player>] <bots...>',
    tp: 'tp <player> <bots...>',
    fling: 'fling <player> <bots...>',
    follow: 'follow <player> <bots...>',
    guard: 'guard [player] <bots...>',
    unfollow: 'unfollow <bots...>',
    ping: 'ping <bots...>',
    jump: 'jump <bots...>',
    noclip: 'noclip [on|off] <bots...>',
    respawn: 'respawn <bots...>',
    leave: 'leave <bots...>',
    list: 'list',
  };

  function helpText() {
    return [
      'Commands:',
      `${USAGE.bring} - bots teleport to you, or to the named player(s) (alias: fetch)`,
      `${USAGE.tp} - bots teleport to a player (each bot visits every listed player in turn; aliases: goto, teleport)`,
      `${USAGE.fling} - bots fling the player(s), e.g. fling Builderman all`,
      `${USAGE.noclip} - bots toggle noclip (on/off omitted = toggle)`,
      `${USAGE.follow} / ${USAGE.unfollow} - bots follow a player (cycling through listed players)`,
      `${USAGE.guard} - bots circle a player (cycling through listed players)`,
      `${USAGE.ping} / ${USAGE.jump} / ${USAGE.respawn} / ${USAGE.leave}`,
      `${USAGE.bots} - each bot answers with its own identity (shown in the host terminal history)`,
      `${USAGE.list} - show online bots`,
      '<bots> is always the last argument and can be omitted to mean all bots, e.g. tp Builderman',
      '<player> accepts comma-separated lists, e.g. tp Player1,Player2 Bot1,Bot2',
      '<bots> = bot name(s), username or DisplayName (quote names with spaces), or all',
    ].join('\n');
  }

  function planCommand(raw, fromRecord) {
    const rawText = str(raw);
    const tokens = parseCommand(rawText);
    const id = crypto.randomUUID();
    const plan = {
      id,
      verb: '',
      tokens,
      raw: rawText,
      targetName: null,
      targetNames: null,
      noclipState: null,
      deliveries: [],
      errors: [],
      meta: null,
      roster: null,
      help: null,
      from: fromRecord ? publicClient(fromRecord) : { username: 'host', displayName: '', userId: '' },
      fromSessionId: fromRecord ? fromRecord.sessionId : null,
    };
    if (!tokens.length) {
      plan.errors.push('Empty command.');
      return plan;
    }
    let verb = lower(tokens[0]);
    if (COMMAND_ALIASES[verb]) verb = COMMAND_ALIASES[verb];
    const args = tokens.slice(1);
    plan.verb = verb;

    if (META_VERBS.has(verb)) {
      plan.meta = 'list';
      plan.roster = listBots();
      return plan;
    }
    if (verb === 'help' && args.length === 0) {
      plan.meta = 'help';
      plan.help = helpText();
      return plan;
    }

    let botTokens = null;
    if (verb === 'bring') {
      if (args.length && lower(args[0]) === 'to') {
        if (args.length < 2 || !splitList(args[1]).length) {
          plan.errors.push(`Invalid syntax. Usage: ${USAGE.bring}`);
          return plan;
        }
        plan.targetNames = splitList(args[1]);
        plan.targetName = plan.targetNames[0] || null;
        botTokens = args.length > 2 ? args.slice(2) : ['all'];
      } else {
        botTokens = args.length ? args : ['all'];
      }
    } else if (verb === 'fling' || TARGET_FIRST_VERBS.has(verb)) {
      plan.targetNames = args.length ? splitList(args[0]) : [];
      if (!plan.targetNames.length && (verb === 'follow' || verb === 'guard' || verb === 'tp')) {
        plan.targetNames = [fromRecord ? fromRecord.username : 'host'];
      }
      plan.targetNames = plan.targetNames.map((name) => (lower(name) === '@me' ? (fromRecord ? fromRecord.username : name) : name));
      plan.targetName = plan.targetNames[0] || null;
      if (!plan.targetNames.length) {
        plan.errors.push(`Invalid syntax. Usage: ${USAGE[verb]}`);
        return plan;
      }
      botTokens = args.length > 1 ? args.slice(1) : ['all'];
    } else if (verb === 'noclip') {
      let rest = args;
      if (args.length && ['on', 'off', 'true', 'false', '1', '0'].includes(lower(args[0]))) {
        plan.noclipState = ['on', 'true', '1'].includes(lower(args[0])) ? 'on' : 'off';
        rest = args.slice(1);
      }
      botTokens = rest.length ? rest : ['all'];
    } else if (BOTS_ONLY_VERBS.has(verb) || verb === 'help') {
      botTokens = args.length ? args : ['all'];
    } else {
      botTokens = ['all'];
    }

    const resolved = resolveSelectors(botTokens);
    plan.errors.push(...resolved.errors);
    for (const record of resolved.matched) {
      plan.deliveries.push({
        sessionId: record.sessionId,
        username: record.username,
        envelope: {
          type: 'command',
          id,
          verb,
          args,
          raw: rawText,
          targetName: plan.targetName || undefined,
          targetNames: plan.targetNames && plan.targetNames.length ? plan.targetNames : undefined,
          noclipState: plan.noclipState || undefined,
          from: plan.from,
          ts: Date.now(),
        },
      });
    }
    return plan;
  }

  function dispatch(plan, fromRecord, origin) {
    const summary = {
      id: plan.id,
      dispatched: [],
      errors: plan.errors.slice(),
      roster: plan.roster || undefined,
      help: plan.help || undefined,
    };
    if (plan.meta === 'list') {
      logEvent(`command list from host ${sessionTag(fromRecord)} via ${origin}: ${plan.roster.length} bot(s) online`);
      if (origin === 'ws' && fromRecord) {
        enqueue(fromRecord, { type: 'roster', bots: plan.roster, ts: Date.now() });
      }
      return summary;
    }
    if (plan.meta === 'help') {
      logEvent(`command help from host ${sessionTag(fromRecord)} via ${origin}`);
      if (origin === 'ws' && fromRecord) {
        enqueue(fromRecord, {
          type: 'notice',
          level: 'info',
          message: plan.help,
          ts: Date.now(),
        });
      }
      return summary;
    }
    if (!plan.deliveries.length) {
      logEvent(
        `command ${plan.verb} from host ${sessionTag(fromRecord)} via ${origin} failed: ${plan.errors.length} error(s)`
      );
      if (origin === 'ws' && fromRecord) {
        for (const err of plan.errors) {
          enqueue(fromRecord, { type: 'notice', level: 'error', message: err, ts: Date.now() });
        }
      }
      return summary;
    }
    commands.set(plan.id, {
      fromSessionId: fromRecord ? fromRecord.sessionId : plan.fromSessionId,
      verb: plan.verb,
      createdAt: nowFn(),
    });
    for (const delivery of plan.deliveries) {
      const record = clients.get(delivery.sessionId);
      if (!record) continue;
      if (enqueue(record, delivery.envelope)) summary.dispatched.push(delivery.username);
    }
    logEvent(
      `command ${plan.verb} from host ${sessionTag(fromRecord)} via ${origin} -> [${plan.deliveries.map((d) => String(d.sessionId).slice(0, 8)).join(', ')}]${plan.errors.length ? ` with ${plan.errors.length} error(s)` : ''}`
    );
    if (origin === 'ws' && fromRecord) {
      for (const err of plan.errors) {
        enqueue(fromRecord, { type: 'notice', level: 'error', message: err, ts: Date.now() });
      }
    }
    return summary;
  }

  function handleResult(senderRecord, payload) {
    const source = payload || {};
    const id = str(source.id);
    const command = id ? commands.get(id) : null;
    const message = {
      type: 'result',
      id: id || null,
      verb: str(source.verb || (command && command.verb) || ''),
      ok: source.ok === true,
      message: str(source.message) || (source.ok ? 'done' : 'failed'),
      bot: senderRecord ? publicClient(senderRecord) : { username: '', displayName: '', userId: '' },
      ts: Date.now(),
    };
    logEvent(
      `result ${sessionTag(senderRecord)} ${message.ok ? 'ok' : 'FAIL'} ${message.verb || 'command'}`
    );
    const target = command && command.fromSessionId ? clients.get(command.fromSessionId) : null;
    if (target && isOnline(target)) {
      enqueue(target, message);
    } else {
      for (const record of Array.from(clients.values())) {
        if (record.role === 'host' && isOnline(record)) enqueue(record, message);
      }
    }
    return message;
  }

  function handleNotice(senderRecord, payload) {
    const source = payload || {};
    const level = ['info', 'ok', 'warn', 'error'].includes(source.level) ? source.level : 'info';
    const text = str(source.message);
    if (!text) return null;
    const label = senderRecord ? botLabel(senderRecord) : 'Bot';
    logEvent(`notice from ${sessionTag(senderRecord)} [${level}]`);
    const message = {
      type: 'notice',
      level,
      message: `${label}: ${text}`,
      bot: senderRecord ? publicClient(senderRecord) : null,
      ts: Date.now(),
    };
    for (const record of Array.from(clients.values())) {
      if (record.role === 'host' && isOnline(record)) enqueue(record, message);
    }
    return message;
  }

  function prune() {
    const now = nowFn();
    let disconnected = 0;
    let removed = 0;
    for (const record of Array.from(clients.values())) {
      if (record.online && now - Number(record.lastSeenAt || 0) > ONLINE_MS) {
        if (markOffline(record.sessionId, 'heartbeat timeout')) disconnected += 1;
      }
    }
    removed = disconnected;
    for (const [id, command] of Array.from(commands.entries())) {
      if (now - Number(command.createdAt || 0) > COMMAND_KEEP_MS) commands.delete(id);
    }
    return { disconnected, removed };
  }

  return {
    clients,
    commands,
    register,
    touch,
    getBySession,
    setSocket,
    clearSocket,
    markOffline,
    drain,
    flushQueue,
    enqueue,
    listBots,
    onlineBots,
    hostLocation,
    resolveSelectors,
    planCommand,
    dispatch,
    handleResult,
    handleNotice,
    notifyHosts,
    prune,
    isOnline,
    helpText,
  };
}

module.exports = {
  createRelay,
  parseCommand,
  splitList,
  ONLINE_MS,
};
