local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")
local LP = Players.LocalPlayer

local BASE_URL = string.gsub("__BASE_URL__", "/+$", "")
local sharedState = if type(getgenv) == "function" then getgenv() else nil

if string.sub(BASE_URL, 1, 2) == "__" then
    warn("[bot] BASE_URL placeholder was not replaced - run the /bot loadstring from the relay server")
    return
end

if sharedState then
    sharedState.__BotRelayDisabled = nil
end

local S = {
    stopped = false,
    ws = nil,
    lastHostTp = 0,
    lastNotice = nil,
    lastNoticeAt = 0,
    sessionId = HttpService:GenerateGUID(false),
    startedAt = os.clock(),
}

local function botRecord()
    local ok, name = pcall(identifyexecutor)
    return {
        username = LP.Name,
        displayName = LP.DisplayName,
        userId = tostring(LP.UserId),
        executor = if ok and name and name ~= "" then tostring(name) else "Unknown",
        placeId = tostring(game.PlaceId),
        jobId = tostring(game.JobId),
    }
end

local function withIdentity(payload)
    local out = botRecord()
    out.role = "bot"
    out.sessionId = S.sessionId
    for key, value in pairs(payload) do
        out[key] = value
    end
    return out
end

local function urlEncode(value)
    return string.gsub(tostring(value), "([^%w%-%_%.%~])", function(char)
        return string.format("%%%02X", string.byte(char))
    end)
end

local function queueRestart()
    if type(queueonteleport) ~= "function" then
        return false
    end
    return pcall(queueonteleport, "if not (getgenv and getgenv().__BotRelayDisabled) then loadstring(game:HttpGet(" .. string.format("%q", BASE_URL .. "/bot") .. "))() end")
end

local function postJSON(path, payload)
    local url = BASE_URL .. path
    local body = HttpService:JSONEncode(payload)
    local requestFn = if type(syn) == "table" and syn.request ~= nil then syn.request elseif type(request) == "function" then request else http_request
    local reply = nil
    if requestFn ~= nil then
        local ok, response = pcall(requestFn, {
            Url = url,
            Method = "POST",
            Headers = {["Content-Type"] = "application/json"},
            Body = body,
        })
        if ok and type(response) == "table" then
            reply = response.Body or response.body
        end
    end
    if reply == nil then
        local ok, responseBody = pcall(HttpService.PostAsync, HttpService, url, body, Enum.HttpContentType.ApplicationJson)
        reply = if ok then responseBody else nil
    end
    if reply == nil then
        return nil
    end
    local ok, decoded = pcall(HttpService.JSONDecode, HttpService, reply)
    return if ok then decoded else nil
end

local botInstance = {}

local function stopBot(reason)
    if S.stopped then
        return
    end
    S.stopped = true
    if S.ws ~= nil and S.ws.IsClosed ~= true then
        pcall(S.ws.Send, S.ws, HttpService:JSONEncode(withIdentity({type = "leave"})))
    end
    pcall(postJSON, "/leave", withIdentity({type = "leave"}))
    if sharedState then
        sharedState.__BotRelayDisabled = true
        if sharedState.__botRelayRunning == botInstance then
            sharedState.__botRelayRunning = nil
        end
    end
    warn("[bot] " .. tostring(reason or "stopped"))
    if S.ws ~= nil then
        local socket = S.ws
        S.ws = nil
        pcall(function()
            if socket.Close then
                socket:Close()
            else
                socket:Disconnect()
            end
        end)
    end
end

botInstance.stop = function()
    stopBot("restarted by re-executing the bot script")
end

local function sendOutbound(payload)
    local full = withIdentity(payload)
    if S.ws ~= nil and pcall(S.ws.Send, S.ws, HttpService:JSONEncode(full)) then
        return true
    end
    local response = postJSON(if full.type == "notice" then "/notice" elseif full.type == "leave" then "/leave" else "/result", full)
    if response and response.code == "unauthorized" then
        stopBot(response.reason or "unauthorized")
        return false
    end
    return response ~= nil and response.ok == true
end

local function notifyHost(level, message)
    local text = tostring(message or "")
    local now = os.clock()
    if text == S.lastNotice and now - S.lastNoticeAt < 10 then
        return
    end
    S.lastNotice = text
    S.lastNoticeAt = now
    sendOutbound({type = "notice", level = level or "info", message = text})
end

local COMMANDS = {
    bots = function()
        local record = botRecord()
        record.uptime = math.floor(os.clock() - S.startedAt)
        return true, HttpService:JSONEncode({record})
    end,
}

local function followHost(location)
    if S.stopped or type(location) ~= "table" then
        return
    end
    local placeId = tostring(location.placeId or "")
    local jobId = tostring(location.jobId or "")
    if placeId == "" or jobId == "" or (tostring(game.PlaceId) == placeId and tostring(game.JobId) == jobId) then
        return
    end
    local now = os.clock()
    if now - S.lastHostTp < 30 then
        return
    end
    S.lastHostTp = now
    print("[bot] host is in place " .. placeId .. " job " .. string.sub(jobId, 1, 8) .. " - joining")
    queueRestart()
    local ok, err = pcall(TeleportService.TeleportToPlaceInstance, TeleportService, tonumber(placeId), jobId, LP)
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
        task.spawn(function()
            local verb = string.lower(tostring(message.verb or ""))
            local handler = COMMANDS[verb]
            if handler == nil then
                sendOutbound({
                    type = "result",
                    id = message.id,
                    verb = message.verb,
                    ok = false,
                    message = "unknown command '" .. verb .. "' (this bot only supports bots)",
                })
                return
            end
            local ok, success, text = pcall(handler, message)
            sendOutbound({
                type = "result",
                id = message.id,
                verb = message.verb,
                ok = ok and success == true,
                message = if ok then tostring(text or "done") else "error running " .. verb .. ": " .. tostring(success),
            })
        end)
    elseif message.type == "host_moved" then
        followHost(message)
    elseif message.type == "heartbeat_ok" and message.hostLocation ~= nil then
        followHost(message.hostLocation)
    elseif message.type == "unauthorized" or message.type == "kick" then
        stopBot(message.reason or "disconnected by server")
    end
end

local function connectSocket()
    local info = withIdentity({})
    local url = string.gsub(string.gsub(BASE_URL, "^https://", "wss://", 1), "^http://", "ws://", 1)
        .. "/ws?role=" .. urlEncode(info.role)
        .. "&sessionId=" .. urlEncode(info.sessionId)
        .. "&username=" .. urlEncode(info.username)
        .. "&displayName=" .. urlEncode(info.displayName)
        .. "&userId=" .. urlEncode(info.userId)
        .. "&executor=" .. urlEncode(info.executor)
        .. "&placeId=" .. urlEncode(info.placeId)
        .. "&jobId=" .. urlEncode(info.jobId)
    local socket = nil
    for _, library in {websocket or false, WebSocket or false} do
        if library then
            local ok, result = pcall(library.connect or library.Connect, url)
            if ok and result ~= nil then
                socket = result
                break
            end
        end
    end
    if socket == nil then
        return nil
    end
    S.ws = socket
    pcall(function()
        (socket.OnMessage or socket.OnMessageReceived):Connect(function(raw)
            local ok, decoded = pcall(HttpService.JSONDecode, HttpService, tostring(raw))
            if ok and type(decoded) == "table" then
                handleServerMessage(decoded)
            end
        end)
    end)
    pcall(function()
        (socket.OnClose or socket.OnDisconnect):Connect(function()
            if S.ws == socket then
                S.ws = nil
            end
        end)
    end)
    return socket
end

local function syncHttp()
    local response = postJSON("/sync", withIdentity({type = "sync"}))
    if type(response) ~= "table" then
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
    if response.hostLocation ~= nil then
        followHost(response.hostLocation)
    end
    return true
end

Players.PlayerRemoving:Connect(function(player)
    if player == LP then
        pcall(stopBot, "left the game")
    end
end)

if sharedState then
    local previous = sharedState.__botRelayRunning
    if previous ~= nil then
        if type(previous) ~= "table" or type(previous.stop) ~= "function" then
            warn("[bot] bot script is already running in this client (started by an older version without restart support - rejoin to reset it)")
            return
        end
        print("[bot] stopping previous bot instance")
        pcall(previous.stop)
        sharedState.__BotRelayDisabled = nil
    end
    sharedState.__botRelayRunning = botInstance
end

task.spawn(function()
    local nextRetry = 0
    local failures = 0

    print("[bot] starting as " .. LP.Name .. " (" .. LP.DisplayName .. ") relay=" .. BASE_URL)
    if not queueRestart() then
        warn("[bot] queueonteleport unavailable - auto-restart on teleport is disabled on this executor")
        notifyHost("warn", "queueonteleport unavailable - auto-restart on teleport is disabled on this executor")
    end

    while not S.stopped do
        local sent = false

        if S.ws ~= nil then
            local closed = false
            pcall(function()
                closed = S.ws.IsClosed == true
            end)
            if closed then
                S.ws = nil
            else
                sent = pcall(S.ws.Send, S.ws, HttpService:JSONEncode(withIdentity({type = "heartbeat"})))
                if not sent then
                    pcall(function()
                        if S.ws.Close then
                            S.ws:Close()
                        else
                            S.ws:Disconnect()
                        end
                    end)
                    S.ws = nil
                    nextRetry = os.clock() + 10
                end
            end
        end

        if S.ws == nil and not S.stopped and os.clock() >= nextRetry then
            pcall(function()
                S.ws = connectSocket()
            end)
            if S.ws ~= nil then
                sent = pcall(S.ws.Send, S.ws, HttpService:JSONEncode(withIdentity({type = "heartbeat"})))
                if not sent then
                    pcall(function()
                        if S.ws.Close then
                            S.ws:Close()
                        else
                            S.ws:Disconnect()
                        end
                    end)
                    S.ws = nil
                    nextRetry = os.clock() + 10
                end
            else
                nextRetry = os.clock() + 10
            end
        end

        if S.ws == nil then
            if syncHttp() then
                failures = 0
            else
                failures += 1
                if failures == 1 or failures % 10 == 0 then
                    warn("[bot] relay sync failed (" .. failures .. "), retrying")
                    notifyHost("error", "relay sync failing (" .. failures .. " consecutive failures), retrying")
                end
            end
            task.wait(2)
        else
            if sent then
                failures = 0
            end
            task.wait(3)
        end
    end
end)
