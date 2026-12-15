const WebSocket = require('ws');

function attachRelayWebSocket(server, deps) {
  const relay = deps.relay;
  const botToken = deps.botToken || '';
  const wss = new WebSocket.Server({ noServer: true });

  function send(ws, payload) {
    if (!ws || ws.readyState !== WebSocket.OPEN) return false;
    try {
      ws.send(JSON.stringify(payload));
      return true;
    } catch (err) {
      return false;
    }
  }

  function handleUpgrade(req, socket, head) {
    let url;
    try {
      url = new URL(req.url || '', 'http://localhost');
    } catch (err) {
      return false;
    }
    if (url.pathname !== '/ws') return false;

    const info = {
      role: url.searchParams.get('role') || '',
      sessionId: url.searchParams.get('sessionId') || '',
      username: url.searchParams.get('username') || '',
      displayName: url.searchParams.get('displayName') || '',
      userId: url.searchParams.get('userId') || '',
      executor: url.searchParams.get('executor') || '',
      placeId: url.searchParams.get('placeId') || '',
      jobId: url.searchParams.get('jobId') || '',
    };
    const token = url.searchParams.get('token') || '';
    if (botToken && token !== botToken) {
      socket.write('HTTP/1.1 403 Forbidden\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
      socket.destroy();
      return true;
    }
    const record = relay.register(info);
    if (!record) {
      socket.write('HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n');
      socket.destroy();
      return true;
    }

    wss.handleUpgrade(req, socket, head, (ws) => {
      wss.emit('connection', ws, record);
    });
    return true;
  }

  wss.on('connection', (ws, recordAtConnect) => {
    const sessionId = recordAtConnect.sessionId;
    let cleaned = false;

    relay.setSocket(sessionId, {
      ref: ws,
      send: (message) => send(ws, message),
      close: () => {
        try {
          ws.close(4000, 'replaced connection');
        } catch (err) {}
      },
    });

    send(ws, {
      type: 'connected',
      ok: true,
      role: recordAtConnect.role,
      sessionId,
      ts: Date.now(),
    });

    ws.on('message', (data) => {
      let message = {};
      try {
        message = JSON.parse(String(data || ''));
      } catch (err) {
        send(ws, { type: 'notice', level: 'error', message: 'Invalid message.', ts: Date.now() });
        return;
      }
      const record = relay.getBySession(sessionId);
      if (!record) return;

      if (message.type === 'heartbeat' || message.type === 'ping') {
        relay.touch(sessionId, message);
        relay.flushQueue(record);
        send(ws, { type: 'heartbeat_ok', ok: true, sessionId, hostLocation: relay.hostLocation(), ts: Date.now() });
        return;
      }
      if (message.type === 'command') {
        if (record.role !== 'host') {
          send(ws, {
            type: 'notice',
            level: 'error',
            message: 'Only the host can send commands.',
            ts: Date.now(),
          });
          return;
        }
        relay.touch(sessionId, message);
        const plan = relay.planCommand(message.raw || '', record);
        relay.dispatch(plan, record, 'ws');
        return;
      }
      if (message.type === 'result') {
        if (record.role === 'bot' || record.role === 'bots') relay.handleResult(record, message);
        return;
      }
      if (message.type === 'notice') {
        if (record.role === 'bot' || record.role === 'bots') relay.handleNotice(record, message);
        return;
      }
      if (message.type === 'leave') {
        relay.markOffline(sessionId, 'left the game');
        return;
      }
    });

    function cleanup() {
      if (cleaned) return;
      cleaned = true;
      relay.clearSocket(sessionId, ws);
      const record = relay.getBySession(sessionId);
      if (record && record.sessionId === sessionId) {
        relay.markOffline(sessionId, 'disconnected');
      }
    }

    ws.on('close', cleanup);
    ws.on('error', cleanup);
  });

  server.on('upgrade', (req, socket, head) => {
    try {
      if (!handleUpgrade(req, socket, head)) {
        socket.destroy();
      }
    } catch (err) {
      socket.destroy();
    }
  });

  return { wss, handleUpgrade };
}

module.exports = { attachRelayWebSocket };
