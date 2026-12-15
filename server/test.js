const assert = require('assert');
const { createRelay, parseCommand } = require('./relay');
const { createApp } = require('./index');
const WSClient = require('ws');

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

async function main() {
  assert.deepStrictEqual(parseCommand('bring all'), ['bring', 'all']);
  assert.deepStrictEqual(parseCommand('tp "Cool Bot" Builderman'), ['tp', 'Cool Bot', 'Builderman']);
  assert.deepStrictEqual(parseCommand("tp Bot1 'Some One'"), ['tp', 'Bot1', 'Some One']);

  const unitRelay = createRelay();
  const unitHost = unitRelay.register({
    role: 'host',
    sessionId: 'unit-host',
    username: 'HostUser',
    displayName: 'HostUser',
    userId: '1',
  });
  unitRelay.register({
    role: 'bot',
    sessionId: 'unit-bot-1',
    username: 'BotOne',
    displayName: 'Cool Bot',
    userId: '2',
  });
  unitRelay.register({
    role: 'bot',
    sessionId: 'unit-bot-2',
    username: 'BotTwo',
    displayName: 'BotTwo',
    userId: '3',
  });

  const bringPlan = unitRelay.planCommand('bring all', unitHost);
  assert.strictEqual(bringPlan.verb, 'bring');
  assert.strictEqual(bringPlan.deliveries.length, 2);
  assert.strictEqual(bringPlan.deliveries[0].envelope.targetName, undefined);
  assert.strictEqual(bringPlan.deliveries[0].envelope.from.username, 'HostUser');

  const bringToPlan = unitRelay.planCommand('bring to Builderman BotOne', unitHost);
  assert.strictEqual(bringToPlan.deliveries.length, 1);
  assert.strictEqual(bringToPlan.deliveries[0].envelope.targetName, 'Builderman');

  const tpPlan = unitRelay.planCommand('tp Builderman "Cool Bot"', unitHost);
  assert.strictEqual(tpPlan.deliveries.length, 1);
  assert.strictEqual(tpPlan.deliveries[0].username, 'BotOne');
  assert.strictEqual(tpPlan.deliveries[0].envelope.targetName, 'Builderman');

  const commaBotsPlan = unitRelay.planCommand('bring BotOne,BotTwo', unitHost);
  assert.deepStrictEqual(commaBotsPlan.deliveries.map((d) => d.username), ['BotOne', 'BotTwo']);

  const commaTargetsPlan = unitRelay.planCommand('tp Player1,Player2 BotOne', unitHost);
  assert.strictEqual(commaTargetsPlan.deliveries.length, 1);
  assert.deepStrictEqual(commaTargetsPlan.deliveries[0].envelope.targetNames, ['Player1', 'Player2']);
  assert.strictEqual(commaTargetsPlan.deliveries[0].envelope.targetName, 'Player1');

  const commaBothPlan = unitRelay.planCommand('tp "Cool Bot",Builderman BotOne,BotTwo', unitHost);
  assert.strictEqual(commaBothPlan.deliveries.length, 2);
  assert.deepStrictEqual(commaBothPlan.deliveries[0].envelope.targetNames, ['Cool Bot', 'Builderman']);

  const flingPlan = unitRelay.planCommand('fling Builderman BotOne,BotTwo', unitHost);
  assert.strictEqual(flingPlan.verb, 'fling');
  assert.deepStrictEqual(flingPlan.deliveries.map((d) => d.username), ['BotOne', 'BotTwo']);
  assert.deepStrictEqual(flingPlan.deliveries[0].envelope.targetNames, ['Builderman']);

  const flingListPlan = unitRelay.planCommand('fling Player1,Player2 all', unitHost);
  assert.strictEqual(flingListPlan.deliveries.length, 2);
  assert.deepStrictEqual(flingListPlan.deliveries[0].envelope.targetNames, ['Player1', 'Player2']);

  const flingDefaultPlan = unitRelay.planCommand('fling Builderman', unitHost);
  assert.strictEqual(flingDefaultPlan.deliveries.length, 2);

  const flingBadPlan = unitRelay.planCommand('fling', unitHost);
  assert.strictEqual(flingBadPlan.deliveries.length, 0);
  assert.ok(flingBadPlan.errors.some((e) => e.includes('Usage: fling <player> <bots...>')));

  const tpDefaultPlan = unitRelay.planCommand('tp Builderman', unitHost);
  assert.strictEqual(tpDefaultPlan.deliveries.length, 2);
  assert.deepStrictEqual(tpDefaultPlan.deliveries[0].envelope.targetNames, ['Builderman']);

  const bringToDefaultPlan = unitRelay.planCommand('bring to Builderman', unitHost);
  assert.strictEqual(bringToDefaultPlan.deliveries.length, 2);
  assert.strictEqual(bringToDefaultPlan.deliveries[0].envelope.targetName, 'Builderman');

  const bringDefaultPlan = unitRelay.planCommand('bring', unitHost);
  assert.strictEqual(bringDefaultPlan.deliveries.length, 2);
  assert.strictEqual(bringDefaultPlan.deliveries[0].envelope.targetName, undefined);

  const followListPlan = unitRelay.planCommand('follow Player1,Player2 BotOne', unitHost);
  assert.deepStrictEqual(followListPlan.deliveries[0].envelope.targetNames, ['Player1', 'Player2']);

  const tptoAliasPlan = unitRelay.planCommand('tpto Builderman BotOne', unitHost);
  assert.strictEqual(tptoAliasPlan.verb, 'tp');
  assert.strictEqual(tptoAliasPlan.deliveries.length, 1);

  const resetAliasPlan = unitRelay.planCommand('reset BotOne', unitHost);
  assert.strictEqual(resetAliasPlan.verb, 'respawn');
  assert.strictEqual(resetAliasPlan.deliveries.length, 1);

  const noclipPlan = unitRelay.planCommand('noclip BotOne', unitHost);
  assert.strictEqual(noclipPlan.verb, 'noclip');
  assert.strictEqual(noclipPlan.deliveries.length, 1);
  assert.strictEqual(noclipPlan.deliveries[0].envelope.noclipState, undefined);

  const noclipOnPlan = unitRelay.planCommand('noclip on BotOne,BotTwo', unitHost);
  assert.strictEqual(noclipOnPlan.deliveries.length, 2);
  assert.strictEqual(noclipOnPlan.deliveries[0].envelope.noclipState, 'on');

  const noclipOffDefaultPlan = unitRelay.planCommand('noclip off', unitHost);
  assert.strictEqual(noclipOffDefaultPlan.deliveries.length, 2);
  assert.strictEqual(noclipOffDefaultPlan.deliveries[0].envelope.noclipState, 'off');

  const fetchAliasPlan = unitRelay.planCommand('fetch BotOne', unitHost);
  assert.strictEqual(fetchAliasPlan.verb, 'bring');
  assert.strictEqual(fetchAliasPlan.deliveries.length, 1);

  const tpSyntaxPlan = unitRelay.planCommand('tp', unitHost);
  assert.strictEqual(tpSyntaxPlan.deliveries.length, 0);
  assert.ok(tpSyntaxPlan.errors.some((e) => e.includes('Usage: tp <player> <bots...>')));

  const bringSyntaxPlan = unitRelay.planCommand('bring to', unitHost);
  assert.strictEqual(bringSyntaxPlan.deliveries.length, 0);
  assert.ok(bringSyntaxPlan.errors.some((e) => e.includes('Usage: bring [to <player>] <bots...>')));

  const missingPlan = unitRelay.planCommand('tp Builderman NoSuchBot', unitHost);
  assert.strictEqual(missingPlan.deliveries.length, 0);
  assert.ok(missingPlan.errors.some((e) => e.includes('NoSuchBot')));

  unitRelay.register({
    role: 'host',
    sessionId: 'unit-host-b',
    username: 'HostUser',
    displayName: 'HostUser',
    userId: '1',
    placeId: '111',
    jobId: 'job-a',
  });
  const botMovedMessagesA = unitRelay.drain('unit-bot-1');
  assert.ok(botMovedMessagesA.some((m) => m.type === 'host_moved' && m.jobId === 'job-a'));

  unitRelay.register({
    role: 'bot',
    sessionId: 'unit-bot-3',
    username: 'BotThree',
    displayName: 'BotThree',
    userId: '4',
    placeId: '222',
    jobId: 'job-x',
  });
  const lateBotMessages = unitRelay.drain('unit-bot-3');
  assert.ok(lateBotMessages.some((m) => m.type === 'host_moved' && m.jobId === 'job-a'));

  unitRelay.register({
    role: 'host',
    sessionId: 'unit-host-c',
    username: 'HostUser',
    displayName: 'HostUser',
    userId: '1',
    placeId: '111',
    jobId: 'job-b',
  });
  const botMovedMessagesB = unitRelay.drain('unit-bot-1');
  assert.ok(botMovedMessagesB.some((m) => m.type === 'host_moved' && m.jobId === 'job-b'));
  assert.strictEqual(unitRelay.hostLocation().jobId, 'job-b');

  const capturedLogs = [];
  const originalLog = console.log;
  console.log = (...args) => capturedLogs.push(args.join(' '));
  try {
    unitRelay.register({
      role: 'bot',
      sessionId: 'secret-sess',
      username: 'SecretBot',
      displayName: 'Secret Bot',
      userId: '77',
      placeId: '111',
      jobId: 'job-b',
    });
    const secretPlan = unitRelay.planCommand('bring SecretBot', unitHost);
    unitRelay.dispatch(secretPlan, unitHost, 'http');
    const secretRecord = unitRelay.getBySession('secret-sess');
    unitRelay.handleResult(secretRecord, {
      id: secretPlan.id,
      verb: 'bring',
      ok: true,
      message: 'teleported to HostUser',
    });
    unitRelay.markOffline('secret-sess', 'left the game');
    unitRelay.markOffline('unit-bot-1', 'left the game');
  } finally {
    console.log = originalLog;
  }
  const capturedText = capturedLogs.join('\n');
  assert.ok(!capturedText.includes('SecretBot'), 'server logs must not contain bot names');
  assert.ok(!capturedText.includes('Secret Bot'), 'server logs must not contain display names');
  assert.ok(!capturedText.includes('HostUser'), 'server logs must not contain host names');
  assert.ok(!unitRelay.listBots().some((b) => b.username === 'SecretBot'), 'disconnected bot must be forgotten');
  assert.ok(!unitRelay.listBots().some((b) => b.username === 'BotOne'), 'disconnected bot must be forgotten');

  const relay = createRelay();
  const app = createApp({ relay, botToken: 'test-token' });
  const server = app.listen(0);
  const { attachRelayWebSocket } = require('./websocket');
  attachRelayWebSocket(server, { relay, botToken: 'test-token' });
  await new Promise((resolve) => server.once('listening', resolve));
  const base = `http://127.0.0.1:${server.address().port}`;
  const wsBase = base.replace('http://', 'ws://');

  function identity(role, username, displayName, sessionId, userId) {
    return {
      token: 'test-token',
      role,
      sessionId,
      username,
      displayName: displayName || username,
      userId: userId || '1',
      executor: 'TestExecutor',
      placeId: '123',
      jobId: 'job-1',
    };
  }

  async function postJSON(route, body) {
    const response = await fetch(base + route, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(body),
    });
    const data = await response.json();
    return { status: response.status, data };
  }

  try {
    const botScriptResponse = await fetch(`${base}/bot?token=test-token`);
    assert.strictEqual(botScriptResponse.status, 200);
    const botScript = await botScriptResponse.text();
    assert.ok(botScript.includes('test-token'));
    assert.ok(botScript.includes(base.replace('http://', 'https://').replace('127.0.0.1', '127.0.0.1')) || botScript.includes('127.0.0.1'));
    assert.ok(!botScript.includes('__TOKEN__'));
    assert.ok(!botScript.includes('__ROLE__'));
    assert.ok(!botScript.includes('__BASE_URL__'));
    assert.ok(botScript.includes('handlerBring'));
    assert.ok(botScript.includes('handlerFling'));
    assert.ok(botScript.includes('targetRoot.AssemblyLinearVelocity.Magnitude'));
    assert.ok(botScript.includes('targetNamesOf'));
    assert.ok(botScript.includes('local function Glue(part)'));
    assert.ok(botScript.includes('PhysicsRepRootPart'));
    assert.ok(botScript.includes('PhysicsRepRootRef'));
    assert.ok(botScript.includes('sethiddenproperty'));
    assert.ok(botScript.includes('Glue(targetRoot)'));
    assert.ok(botScript.includes('local function Unglue()'));
    assert.ok(botScript.includes('RunService.PreSimulation:Wait()'));
    assert.ok(botScript.includes('GetNetworkOwner'));
    assert.ok(botScript.includes('noclipTrackedParts'));
    assert.ok(botScript.includes('cachedTargetRoot'));
    assert.ok(botScript.includes('cachedTargetCharacter'));
    assert.ok(botScript.includes('targetHumanoid.Health'));
    assert.ok(botScript.includes('pcall(followTick)'));
    assert.ok(botScript.includes('followRecovering'));
    assert.ok(botScript.includes('humanoid:MoveTo(destination)'));
    assert.ok(botScript.includes('handlerNoclip'));
    assert.ok(botScript.includes('hookmetamethod'));
    assert.ok(botScript.includes('getconnections'));
    assert.ok(botScript.includes('acquireNoclip("follow")'));
    assert.ok(botScript.includes('acquireNoclip("fling")'));
    assert.ok(botScript.includes('releaseNoclip("follow")'));
    assert.ok(!botScript.includes('setnetworkowner'));
    assert.ok(!botScript.includes('.Anchored = true'));
    assert.ok(botScript.includes('queueonteleport'));
    assert.ok(botScript.includes('TeleportToPlaceInstance'));
    assert.ok(botScript.includes('host_moved'));
    assert.ok(botScript.includes('__BotRelayDisabled'));

    const hostScriptResponse = await fetch(`${base}/host?token=test-token`);
    assert.strictEqual(hostScriptResponse.status, 200);
    const hostScript = await hostScriptResponse.text();
    assert.ok(hostScript.includes('test-token'));
    assert.ok(hostScript.includes('CenturionLibrary'));
    assert.ok(!hostScript.includes('/konsole?token='));
    assert.ok(!hostScript.includes('konsole.bundle'));
    assert.ok(!hostScript.includes('Konsole'));
    assert.ok(hostScript.includes('Centurion.register_command'));
    assert.ok(hostScript.includes('CenturionUI.Notify'));
    assert.ok(hostScript.includes('CenturionUI.Unmount'));
    assert.ok(hostScript.includes('BotHostCenturion'));
    assert.ok(hostScript.includes('BotHostSendCommand'));
    assert.ok(!hostScript.includes('CommandBar'));
    assert.ok(!hostScript.includes('Commandbarlib'));
    assert.ok(!hostScript.includes('BotLogs'));
    assert.ok(!hostScript.includes('appendLog'));
    assert.ok(hostScript.includes('defineRelayCommand("bring"'));
    assert.ok(hostScript.includes('defineRelayCommand("tp"'));
    assert.ok(hostScript.includes('Invalid syntax. Usage:'));
    assert.ok(hostScript.includes('validateRelaySyntax'));
    assert.ok(!hostScript.includes('showAddChat'));
    assert.ok(!hostScript.includes('overTextBox'));
    assert.ok(!hostScript.includes('client:show()'));
    assert.ok(hostScript.includes('queueonteleport'));
    assert.ok(hostScript.includes('__HostRelayDisabled'));
    assert.ok(hostScript.includes('register_command("disconnect"'));
    assert.ok(!hostScript.includes('BotHostGui'));
    assert.ok(!hostScript.includes('__TOKEN__'));

    const konsoleResponse = await fetch(`${base}/konsole?token=test-token`);
    assert.strictEqual(konsoleResponse.status, 404);
    assert.ok(!hostScript.includes('cmds/server'));
    assert.ok(!hostScript.includes('bringServer'));
    assert.ok(!hostScript.includes('OnClientEvent'));

    const forbidden = await fetch(`${base}/bot?token=wrong`);
    assert.strictEqual(forbidden.status, 403);

    const badSync = await postJSON('/sync', { ...identity('bot', 'Botty', 'Botty', 'sess-bad', '9'), token: 'nope' });
    assert.strictEqual(badSync.status, 403);

    const botInfo = identity('bot', 'Botty', 'Botty', 'sess-bot-1', '100');
    const botSync = await postJSON('/sync', botInfo);
    assert.strictEqual(botSync.data.ok, true);
    assert.deepStrictEqual(botSync.data.messages, []);

    const bot2Info = identity('bot', 'BotTwo', 'Cool Bot', 'sess-bot-2', '101');
    const bot2Sync = await postJSON('/sync', bot2Info);
    assert.strictEqual(bot2Sync.data.ok, true);

    const hostInfo = identity('host', 'HostUser', 'HostUser', 'sess-host-1', '1');
    const hostSync = await postJSON('/sync', hostInfo);
    assert.strictEqual(hostSync.data.ok, true);
    const rosterMessage = hostSync.data.messages.find((m) => m.type === 'roster');
    assert.ok(rosterMessage, 'host should receive roster on first connect');
    assert.deepStrictEqual(rosterMessage.bots.map((b) => b.username).sort(), ['BotTwo', 'Botty']);
    const botLocationSync = await postJSON('/sync', botInfo);
    assert.ok(botLocationSync.data.hostLocation, 'sync should include hostLocation');
    assert.strictEqual(botLocationSync.data.hostLocation.username, 'HostUser');
    assert.strictEqual(botLocationSync.data.hostLocation.jobId, 'job-1');

    const listCommand = await postJSON('/command', { ...hostInfo, raw: 'list' });
    assert.strictEqual(listCommand.data.ok, true);
    assert.ok(Array.isArray(listCommand.data.roster));
    assert.strictEqual(listCommand.data.roster.length, 2);

    const bringCommand = await postJSON('/command', { ...hostInfo, raw: 'bring all' });
    assert.strictEqual(bringCommand.data.ok, true);
    assert.deepStrictEqual(bringCommand.data.dispatched.sort(), ['BotTwo', 'Botty']);
    assert.deepStrictEqual(bringCommand.data.errors, []);

    const botPoll = await postJSON('/sync', botInfo);
    assert.strictEqual(botPoll.data.messages.length, 1);
    const bringMessage = botPoll.data.messages[0];
    assert.strictEqual(bringMessage.type, 'command');
    assert.strictEqual(bringMessage.verb, 'bring');
    assert.strictEqual(bringMessage.from.username, 'HostUser');

    const resultPost = await postJSON('/result', {
      ...botInfo,
      id: bringMessage.id,
      verb: 'bring',
      ok: true,
      message: 'teleported to HostUser',
    });
    assert.strictEqual(resultPost.data.ok, true);

    const hostPoll = await postJSON('/sync', hostInfo);
    const resultMessage = hostPoll.data.messages.find((m) => m.type === 'result' && m.id === bringMessage.id);
    assert.ok(resultMessage, 'host should receive bot result');
    assert.strictEqual(resultMessage.ok, true);
    assert.strictEqual(resultMessage.bot.username, 'Botty');
    assert.ok(resultMessage.message.includes('teleported to HostUser'));

    const tpCommand = await postJSON('/command', { ...hostInfo, raw: 'tp Builderman "Cool Bot"' });
    assert.deepStrictEqual(tpCommand.data.dispatched, ['BotTwo']);
    const bot2Poll = await postJSON('/sync', bot2Info);
    const tpMessage = bot2Poll.data.messages.find((m) => m.type === 'command' && m.verb === 'tp');
    assert.ok(tpMessage, 'BotTwo should receive the tp command');
    assert.strictEqual(tpMessage.targetName, 'Builderman');

    const errorCommand = await postJSON('/command', { ...hostInfo, raw: 'tp Builderman GhostBot' });
    assert.strictEqual(errorCommand.data.dispatched.length, 0);
    assert.ok(errorCommand.data.errors.some((e) => e.includes('GhostBot')));

    const flingCommand = await postJSON('/command', { ...hostInfo, raw: 'fling Builderman Botty' });
    assert.deepStrictEqual(flingCommand.data.dispatched, ['Botty']);
    const botPollFling = await postJSON('/sync', botInfo);
    const flingMessage = botPollFling.data.messages.find((m) => m.type === 'command' && m.verb === 'fling');
    assert.ok(flingMessage, 'Botty should receive the fling command');
    assert.deepStrictEqual(flingMessage.targetNames, ['Builderman']);

    const commaBringCommand = await postJSON('/command', { ...hostInfo, raw: 'bring Botty,BotTwo' });
    assert.deepStrictEqual(commaBringCommand.data.dispatched.sort(), ['BotTwo', 'Botty']);

    const defaultAllCommand = await postJSON('/command', { ...hostInfo, raw: 'tp Builderman' });
    assert.deepStrictEqual(defaultAllCommand.data.dispatched.sort(), ['BotTwo', 'Botty']);

    const disconnectCommand = await postJSON('/command', { ...hostInfo, raw: 'disconnect Botty' });
    assert.deepStrictEqual(disconnectCommand.data.dispatched, ['Botty']);
    const botPollDisconnect = await postJSON('/sync', botInfo);
    assert.ok(
      botPollDisconnect.data.messages.some((m) => m.type === 'command' && m.verb === 'disconnect'),
      'Botty should receive the disconnect command'
    );

    const badRoleCommand = await postJSON('/command', { ...botInfo, raw: 'bring all' });
    assert.strictEqual(badRoleCommand.status, 403);

    const wsBotInfo = identity('bot', 'WsBot', 'WsBot', 'sess-ws-bot', '200');
    const wsQuery = Object.entries(wsBotInfo).map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&');
    const wsClient = new WSClient(`${wsBase}/ws?${wsQuery}`);
    const wsMessages = [];
    wsClient.on('message', (data) => {
      try {
        wsMessages.push(JSON.parse(String(data)));
      } catch (err) {}
    });
    async function waitForWs(predicate, label) {
      const deadline = Date.now() + 10000;
      while (Date.now() < deadline) {
        const found = wsMessages.find(predicate);
        if (found) return found;
        await sleep(25);
      }
      throw new Error(`timed out waiting for ws message: ${label}`);
    }
    await new Promise((resolve, reject) => {
      wsClient.once('open', resolve);
      wsClient.once('error', reject);
    });
    await waitForWs((m) => m.type === 'connected', 'ws connected');

    const wsHostInfo = identity('host', 'HostUser', 'HostUser', 'sess-ws-host', '1');
    const wsHostQuery = Object.entries(wsHostInfo).map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&');
    const wsHost = new WSClient(`${wsBase}/ws?${wsHostQuery}`);
    const wsHostMessages = [];
    wsHost.on('message', (data) => {
      try {
        wsHostMessages.push(JSON.parse(String(data)));
      } catch (err) {}
    });
    await new Promise((resolve, reject) => {
      wsHost.once('open', resolve);
      wsHost.once('error', reject);
    });
    async function waitForHostWs(predicate, label) {
      const deadline = Date.now() + 10000;
      while (Date.now() < deadline) {
        const found = wsHostMessages.find(predicate);
        if (found) return found;
        await sleep(25);
      }
      throw new Error(`timed out waiting for host ws message: ${label}`);
    }
    await waitForHostWs((m) => m.type === 'connected', 'host ws connected');

    wsHost.send(JSON.stringify({ type: 'command', raw: 'ping WsBot' }));
    const wsCommand = await waitForWs((m) => m.type === 'command' && m.verb === 'ping', 'ping command');
    assert.ok(wsCommand.id);

    wsClient.send(JSON.stringify({ type: 'result', id: wsCommand.id, verb: 'ping', ok: true, message: 'pong' }));
    const wsResult = await waitForHostWs((m) => m.type === 'result' && m.bot && m.bot.username === 'WsBot', 'ws result');
    assert.strictEqual(wsResult.ok, true);
    assert.ok(wsResult.message.includes('pong'));

    const wsBot2 = new WSClient(`${wsBase}/ws?token=wrong&role=bot&sessionId=bad&username=BadBot`);
    const badWsError = await new Promise((resolve) => {
      const timer = setTimeout(() => resolve(null), 10000);
      wsBot2.once('open', () => {
        clearTimeout(timer);
        resolve(null);
      });
      wsBot2.once('error', (err) => {
        clearTimeout(timer);
        resolve(err);
      });
    });
    wsBot2.terminate();
    assert.ok(badWsError && /403|Unexpected server response/.test(badWsError.message), 'bad token ws should be rejected');

    wsClient.close();
    const disconnectNotice = await waitForHostWs(
      (m) => m.type === 'notice' && m.message.includes('WsBot') && m.message.includes('disconnected'),
      'ws bot disconnect notice'
    );
    assert.ok(disconnectNotice.message.includes('disconnected'));

    wsHost.close();
    console.log('all tests passed');
  } finally {
    server.close();
    if (typeof server.closeAllConnections === 'function') server.closeAllConnections();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
