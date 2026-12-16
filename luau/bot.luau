local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local LP = Players.LocalPlayer

local BASE_URL = "__BASE_URL__"
BASE_URL = string.gsub(BASE_URL, "/+$", "")

local sharedState = nil
if type(getgenv) == "function" then
    local ok, value = pcall(getgenv)
    if ok and typeof(value) == "table" then
        sharedState = value
    end
end

if string.sub(BASE_URL, 1, 2) == "__" then
    warn("[bot] BASE_URL placeholder was not replaced - run the /bot loadstring from the relay server")
    return
end

if sharedState then
    sharedState.__BotRelayDisabled = nil
end

local stopped = false
local SESSION_ID = HttpService:GenerateGUID(false)
local START_CLOCK = os.clock()
local wsSocket = nil
local lastHostTeleportAt = 0

local function trimString(value)
    local text = tostring(value or "")
    text = string.gsub(text, "^%s+", "")
    text = string.gsub(text, "%s+$", "")
    return text
end

local function getExecutorName()
    if type(identifyexecutor) == "function" then
        local ok, name = pcall(identifyexecutor)
        if ok and name and name ~= "" then
            return tostring(name)
        end
    end
    if type(getexecutorname) == "function" then
        local ok, name = pcall(getexecutorname)
        if ok and name and name ~= "" then
            return tostring(name)
        end
    end
    return "Unknown"
end

local function getDisplayName()
    local ok, value = pcall(function()
        return LP.DisplayName
    end)
    if ok and value and tostring(value) ~= "" then
        return tostring(value)
    end
    return LP.Name
end

local function identityPayload()
    return {
        role = "bot",
        sessionId = SESSION_ID,
        username = LP.Name,
        displayName = getDisplayName(),
        userId = tostring(LP.UserId),
        executor = getExecutorName(),
        placeId = tostring(game.PlaceId),
        jobId = tostring(game.JobId),
    }
end

local function withIdentity(payload)
    local out = identityPayload()
    if type(payload) == "table" then
        for key, value in pairs(payload) do
            out[key] = value
        end
    end
    return out
end

local function urlEncode(value)
    return string.gsub(tostring(value), "([^%w%-%_%.%~])", function(char)
        return string.format("%%%02X", string.byte(char))
    end)
end

local autoRestartQueued = false

local function setAutoRestartDisabled()
    if sharedState then
        sharedState.__BotRelayDisabled = true
    end
end

local function queueAutoRestart()
    if autoRestartQueued then
        return true
    end
    if type(queueonteleport) ~= "function" then
        return false
    end
    local url = BASE_URL .. "/bot"
    local source = "if not (getgenv and getgenv().__BotRelayDisabled) then loadstring(game:HttpGet(" .. string.format("%q", url) .. "))() end"
    local ok = pcall(queueonteleport, source)
    if ok then
        autoRestartQueued = true
    end
    return ok
end

local function toWebSocketBaseUrl()
    local url = string.gsub(BASE_URL, "^https://", "wss://", 1)
    url = string.gsub(url, "^http://", "ws://", 1)
    return url
end

local function executorRequest(options)
    local fn = nil
    if type(syn) == "table" and type(syn.request) == "function" then
        fn = syn.request
    elseif type(request) == "function" then
        fn = request
    elseif type(http_request) == "function" then
        fn = http_request
    end
    if fn then
        local ok, response = pcall(fn, options)
        if ok and typeof(response) == "table" then
            return response.Body or response.body
        end
        return nil
    end
    return nil
end

local function postJSON(path, payload)
    local url = BASE_URL .. path
    local encoded = HttpService:JSONEncode(payload)
    local body = executorRequest({
        Url = url,
        Method = "POST",
        Headers = {["Content-Type"] = "application/json"},
        Body = encoded,
    })
    if body then
        local ok, decoded = pcall(function()
            return HttpService:JSONDecode(body)
        end)
        if ok then
            return decoded
        end
        return nil
    end
    local ok, responseBody = pcall(function()
        return HttpService:PostAsync(url, encoded, Enum.HttpContentType.ApplicationJson)
    end)
    if ok and responseBody then
        local decodeOk, decoded = pcall(function()
            return HttpService:JSONDecode(responseBody)
        end)
        if decodeOk then
            return decoded
        end
    end
    return nil
end

local function closeWebSocket(socket)
    if socket == nil then
        return
    end
    pcall(function()
        if socket.Close then
            socket:Close()
        elseif socket.Disconnect then
            socket:Disconnect()
        end
    end)
end

local botInstance = {}

local function stopBot(reason)
    if stopped then
        return
    end
    pcall(function()
        if wsSocket ~= nil and wsSocket.IsClosed ~= true then
            wsSocket:Send(HttpService:JSONEncode(withIdentity({type = "leave"})))
        end
    end)
    pcall(function()
        postJSON("/leave", withIdentity({type = "leave"}))
    end)
    stopped = true
    setAutoRestartDisabled()
    warn("[bot] " .. tostring(reason or "stopped"))
    if sharedState and sharedState.__botRelayRunning == botInstance then
        sharedState.__botRelayRunning = nil
    end
    if wsSocket ~= nil then
        local socket = wsSocket
        wsSocket = nil
        closeWebSocket(socket)
    end
end

botInstance.stop = function()
    stopBot("restarted by re-executing the bot script")
end

local function connectSignal(signal, handler)
    if signal == nil then
        return nil
    end
    local ok, result = pcall(function()
        return signal:Connect(handler)
    end)
    if ok then
        return result
    end
    return nil
end

local function tryConnectWebSocket(url)
    local libraries = {}
    if websocket ~= nil then
        table.insert(libraries, websocket)
    end
    if WebSocket ~= nil then
        table.insert(libraries, WebSocket)
    end
    for _, library in ipairs(libraries) do
        local connectFn = nil
        local okLookup, fn = pcall(function()
            return library.connect or library.Connect
        end)
        if okLookup then
            connectFn = fn
        end
        if type(connectFn) == "function" then
            local ok, socket = pcall(connectFn, url)
            if ok and socket ~= nil then
                return socket
            end
        end
    end
    return nil
end

local function sendWebSocket(socket, payload)
    if stopped or socket == nil then
        return false
    end
    local ok = pcall(function()
        if socket.IsClosed == true then
            error("websocket closed")
        end
        socket:Send(HttpService:JSONEncode(payload))
    end)
    return ok
end

local function sendOutbound(payload)
    local full = withIdentity(payload)
    if wsSocket ~= nil and sendWebSocket(wsSocket, full) then
        return true
    end
    local path = "/result"
    if full.type == "notice" then
        path = "/notice"
    elseif full.type == "leave" then
        path = "/leave"
    end
    local response = postJSON(path, full)
    if response and response.ok == false and response.code == "unauthorized" then
        stopBot(response.reason or "unauthorized")
        return false
    end
    return response ~= nil and response.ok == true
end

local lastBotNoticeMessage = nil
local lastBotNoticeAt = 0

local function notifyHost(level, message)
    local text = tostring(message or "")
    local now = os.clock()
    if text == lastBotNoticeMessage and now - lastBotNoticeAt < 10 then
        return
    end
    lastBotNoticeMessage = text
    lastBotNoticeAt = now
    sendOutbound({
        type = "notice",
        level = level or "info",
        message = text,
    })
end

local function botRecord()
    return {
        username = LP.Name,
        displayName = getDisplayName(),
        userId = tostring(LP.UserId),
        executor = getExecutorName(),
        placeId = tostring(game.PlaceId),
        jobId = tostring(game.JobId),
        uptime = math.floor(os.clock() - START_CLOCK),
    }
end

local function handlerBots(command)
    return true, HttpService:JSONEncode({botRecord()})
end

local COMMANDS = {
    bots = handlerBots,
}

local function sendResult(command, ok, message)
    sendOutbound({
        type = "result",
        id = command.id,
        verb = command.verb,
        ok = ok == true,
        message = tostring(message or "done"),
    })
end

local function runCommand(command)
    if type(command) ~= "table" then
        return
    end
    local verb = string.lower(trimString(command.verb))
    local handler = COMMANDS[verb]
    if not handler then
        sendResult(command, false, "unknown command '" .. verb .. "' (this bot only supports bots)")
        return
    end
    local ok, success, message = pcall(handler, command)
    if not ok then
        sendResult(command, false, "error running " .. verb .. ": " .. tostring(success))
        return
    end
    sendResult(command, success == true, tostring(message or "done"))
end

local function followHostLocation(location)
    if stopped or type(location) ~= "table" then
        return
    end
    local placeId = tostring(location.placeId or "")
    local jobId = tostring(location.jobId or "")
    if placeId == "" or jobId == "" then
        return
    end
    if tostring(game.PlaceId) == placeId and tostring(game.JobId) == jobId then
        return
    end
    local now = os.clock()
    if now - lastHostTeleportAt < 30 then
        return
    end
    lastHostTeleportAt = now
    print("[bot] host is in place " .. placeId .. " job " .. string.sub(jobId, 1, 8) .. " - joining")
    queueAutoRestart()
    local ok, err = pcall(function()
        TeleportService:TeleportToPlaceInstance(tonumber(placeId), jobId, LP)
    end)
    if not ok then
        warn("[bot] failed to join host server: " .. tostring(err))
        notifyHost("error", "failed to join host server: " .. tostring(err))
    end
end

local function handleServerMessage(message)
    if type(message) ~= "table" then
        return
    end
    if message.type == "command" then
        task.spawn(runCommand, message)
    elseif message.type == "host_moved" then
        followHostLocation(message)
    elseif message.type == "heartbeat_ok" then
        if message.hostLocation ~= nil then
            followHostLocation(message.hostLocation)
        end
    elseif message.type == "unauthorized" or message.type == "kick" then
        stopBot(message.reason or "disconnected by server")
    end
end

local function syncHttp()
    local response = postJSON("/sync", withIdentity({type = "sync"}))
    if not response then
        return false
    end
    if response.ok == false then
        if response.code == "unauthorized" then
            stopBot(response.reason or "unauthorized")
        end
        return false
    end
    if type(response.messages) == "table" then
        for _, message in ipairs(response.messages) do
            handleServerMessage(message)
        end
    end
    if type(response.hostLocation) == "table" then
        followHostLocation(response.hostLocation)
    end
    return true
end

local function connectWebSocket()
    local identity = identityPayload()
    local wsUrl = toWebSocketBaseUrl()
        .. "/ws?role=" .. urlEncode(identity.role)
        .. "&sessionId=" .. urlEncode(identity.sessionId)
        .. "&username=" .. urlEncode(identity.username)
        .. "&displayName=" .. urlEncode(identity.displayName)
        .. "&userId=" .. urlEncode(identity.userId)
        .. "&executor=" .. urlEncode(identity.executor)
        .. "&placeId=" .. urlEncode(identity.placeId)
        .. "&jobId=" .. urlEncode(identity.jobId)
    local socket = tryConnectWebSocket(wsUrl)
    if socket == nil then
        return nil
    end
    wsSocket = socket
    connectSignal(socket.OnMessage or socket.OnMessageReceived, function(raw)
        local ok, decoded = pcall(function()
            return HttpService:JSONDecode(tostring(raw))
        end)
        if ok and type(decoded) == "table" then
            handleServerMessage(decoded)
        end
    end)
    connectSignal(socket.OnClose or socket.OnDisconnect, function()
        if wsSocket == socket then
            wsSocket = nil
        end
    end)
    return socket
end

Players.PlayerRemoving:Connect(function(player)
    if player == LP then
        pcall(function()
            stopBot("left the game")
        end)
    end
end)

do
    local previous = sharedState and sharedState.__botRelayRunning or nil
    if previous ~= nil then
        if type(previous) == "table" and type(previous.stop) == "function" then
            print("[bot] stopping previous bot instance")
            pcall(previous.stop)
            if sharedState then
                sharedState.__BotRelayDisabled = nil
            end
        elseif previous == true then
            warn("[bot] bot script is already running in this client (started by an older version without restart support - rejoin to reset it)")
            return
        end
    end
    if sharedState then
        sharedState.__botRelayRunning = botInstance
    end
end

task.spawn(function()
    local ws = nil
    local nextWsRetry = 0
    local failures = 0

    print("[bot] starting as " .. LP.Name .. " (" .. getDisplayName() .. ") relay=" .. BASE_URL)
    if queueAutoRestart() then
        print("[bot] auto-restart on teleport queued")
    else
        warn("[bot] queueonteleport unavailable - auto-restart on teleport is disabled on this executor")
        notifyHost("warn", "queueonteleport unavailable - auto-restart on teleport is disabled on this executor")
    end

    while not stopped do
        local sent = false

        if ws ~= nil then
            local closed = false
            pcall(function()
                closed = ws.IsClosed == true
            end)
            if closed then
                ws = nil
                wsSocket = nil
            else
                sent = sendWebSocket(ws, withIdentity({type = "heartbeat"}))
                if not sent then
                    closeWebSocket(ws)
                    ws = nil
                    if wsSocket == ws then
                        wsSocket = nil
                    end
                    nextWsRetry = os.clock() + 10
                end
            end
        end

        if ws == nil and not stopped and os.clock() >= nextWsRetry then
            local okConnect, connected = pcall(connectWebSocket)
            if okConnect then
                ws = connected
            end
            if ws ~= nil then
                sent = sendWebSocket(ws, withIdentity({type = "heartbeat"}))
                if not sent then
                    closeWebSocket(ws)
                    ws = nil
                    wsSocket = nil
                    nextWsRetry = os.clock() + 10
                end
            else
                nextWsRetry = os.clock() + 10
            end
        end

        if ws == nil and not stopped then
            local ok = syncHttp()
            if stopped then
                break
            end
            if ok then
                failures = 0
            else
                failures = failures + 1
                if failures == 1 or failures % 10 == 0 then
                    warn("[bot] relay sync failed (" .. tostring(failures) .. "), retrying")
                    notifyHost("error", "relay sync failing (" .. tostring(failures) .. " consecutive failures), retrying")
                end
            end
            task.wait(2)
        else
            if ws ~= nil and sent then
                failures = 0
            end
            task.wait(3)
        end
    end
end)
