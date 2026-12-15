local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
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
local followTargetNames = {}
local guardTargetNames = {}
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

local function findPlayer(name)
    local wanted = string.lower(trimString(name))
    if wanted == "" then
        return nil, "missing player name"
    end
    local players = Players:GetPlayers()
    for _, player in ipairs(players) do
        if string.lower(player.Name) == wanted then
            return player
        end
    end
    for _, player in ipairs(players) do
        local display = ""
        pcall(function()
            display = tostring(player.DisplayName or "")
        end)
        if string.lower(display) == wanted then
            return player
        end
    end
    local matches = {}
    for _, player in ipairs(players) do
        local display = ""
        pcall(function()
            display = tostring(player.DisplayName or "")
        end)
        if string.sub(string.lower(player.Name), 1, #wanted) == wanted
            or string.sub(string.lower(display), 1, #wanted) == wanted then
            table.insert(matches, player)
        end
    end
    if #matches == 1 then
        return matches[1]
    end
    if #matches > 1 then
        local names = {}
        for index, player in ipairs(matches) do
            if index <= 4 then
                table.insert(names, player.Name)
            end
        end
        return nil, "multiple players match '" .. tostring(name) .. "' (" .. table.concat(names, ", ") .. "), use an exact name"
    end
    return nil, "player '" .. tostring(name) .. "' is not in this server"
end

local function getCharacterRoot(character)
    if character == nil then
        return nil
    end
    local root = character:FindFirstChild("HumanoidRootPart")
    if root then
        return root
    end
    local ok, primary = pcall(function()
        return character.PrimaryPart
    end)
    if ok and primary then
        return primary
    end
    return nil
end

local function teleportToPlayer(targetPlayer)
    local targetRoot = getCharacterRoot(targetPlayer.Character)
    if not targetRoot then
        return false, "target has no HumanoidRootPart yet"
    end
    local myRoot = getCharacterRoot(LP.Character)
    if not myRoot then
        return false, "bot character is not ready yet"
    end
    local ok, err = pcall(function()
        myRoot.CFrame = targetRoot.CFrame * CFrame.new(0, 3, 0)
    end)
    if not ok then
        return false, tostring(err)
    end
    return true
end

local glueSetHidden = nil
local glueGetHidden = nil
local glueInstanceHandle = nil
local glueSetSimulationRadius = nil
local glueSetFFlag = nil

do
    local env = nil
    if type(getgenv) == "function" then
        local ok, value = pcall(getgenv)
        if ok and type(value) == "table" then
            env = value
        end
    end
    if env ~= nil then
        if type(env.sethiddenproperty) == "function" then
            glueSetHidden = env.sethiddenproperty
        end
        if type(env.gethiddenproperty) == "function" then
            glueGetHidden = env.gethiddenproperty
        end
        if type(env.setsimulationradius) == "function" then
            glueSetSimulationRadius = env.setsimulationradius
        end
        if type(env.setfflag) == "function" then
            glueSetFFlag = env.setfflag
        end
        if type(env.InstanceHandle) == "table" then
            glueInstanceHandle = env.InstanceHandle
        end
    end
    if glueSetHidden == nil and type(sethiddenproperty) == "function" then
        glueSetHidden = sethiddenproperty
    end
    if glueGetHidden == nil and type(gethiddenproperty) == "function" then
        glueGetHidden = gethiddenproperty
    end
    if glueSetSimulationRadius == nil and type(setsimulationradius) == "function" then
        glueSetSimulationRadius = setsimulationradius
    end
    if glueSetFFlag == nil and type(setfflag) == "function" then
        glueSetFFlag = setfflag
    end
    if glueInstanceHandle == nil and type(getrenv) == "function" then
        local ok, value = pcall(getrenv)
        if ok and type(value) == "table" and type(value.InstanceHandle) == "table" then
            glueInstanceHandle = value.InstanceHandle
        end
    end
end

local glueRoot = nil
local gluePart = nil
local glueHandle = nil
local glueAppliedPart = nil
local glueAppliedRef = nil
local glueOriginalPart = nil
local glueOriginalRef = nil
local glueHumanoid = nil
local gluePreviousPlatformStand = nil
local lastGlueSimApplyAt = 0
local glueCachedCharacter = nil
local glueCachedRoot = nil
local glueCachedHumanoid = nil

local function readHiddenProperty(part, property)
    if glueGetHidden == nil then
        return nil
    end
    local ok, value = pcall(glueGetHidden, part, property)
    if ok then
        return value
    end
    return nil
end

local function Unglue()
    if glueRoot ~= nil and glueSetHidden ~= nil and glueRoot.Parent then
        pcall(glueSetHidden, glueRoot, "PhysicsRepRootRef", glueOriginalRef)
        pcall(glueSetHidden, glueRoot, "PhysicsRepRootPart", glueOriginalPart)
    end
    glueRoot = nil
    gluePart = nil
    glueHandle = nil
    glueAppliedPart = nil
    glueAppliedRef = nil
    glueOriginalPart = nil
    glueOriginalRef = nil
    if glueHumanoid ~= nil and glueHumanoid.Parent and gluePreviousPlatformStand ~= nil then
        local humanoid = glueHumanoid
        local previous = gluePreviousPlatformStand
        pcall(function()
            humanoid.PlatformStand = previous
        end)
    end
    glueHumanoid = nil
    gluePreviousPlatformStand = nil
end

local noclipEnabled = false
local noclipConnection = nil
local noclipOriginals = setmetatable({}, {__mode = "k"})
local noclipOldIndex = nil
local noclipDisabledConnections = {}
local noclipTrackedParts = {}
local noclipTrackedCharacter = nil
local noclipFrame = 0

local function readCanCollide(part)
    if noclipOldIndex ~= nil then
        local ok, value = pcall(noclipOldIndex, part, "CanCollide")
        if ok then
            return value == true
        end
    end
    local ok, value = pcall(function()
        return part.CanCollide
    end)
    if ok then
        return value == true
    end
    return false
end

local function applyNoclipPass()
    local character = LP.Character
    if character == nil then
        return
    end
    if noclipTrackedCharacter ~= character then
        noclipTrackedCharacter = character
        noclipTrackedParts = {}
    end
    if #noclipTrackedParts == 0 then
        for _, part in ipairs(character:GetDescendants()) do
            if part:IsA("BasePart") then
                table.insert(noclipTrackedParts, part)
            end
        end
    end
    for _, part in ipairs(noclipTrackedParts) do
        if part.Parent ~= nil then
            local current = readCanCollide(part)
            if noclipOriginals[part] == nil then
                noclipOriginals[part] = current
            end
            if current then
                pcall(function()
                    part.CanCollide = false
                end)
            end
        end
    end
end

local function restoreNoclipParts()
    for part, original in pairs(noclipOriginals) do
        if part.Parent then
            pcall(function()
                part.CanCollide = original
            end)
        end
    end
    noclipOriginals = setmetatable({}, {__mode = "k"})
    noclipTrackedParts = {}
    noclipTrackedCharacter = nil
end

local function installCanCollideHook()
    if noclipOldIndex ~= nil then
        return
    end
    if type(hookmetamethod) ~= "function" then
        return
    end
    local oldIndex = nil
    local function hookFunction(obj, property)
        if noclipEnabled and property == "CanCollide" and typeof(obj) == "Instance" and obj:IsA("BasePart") then
            local character = LP.Character
            if character ~= nil and obj:IsDescendantOf(character) then
                return true
            end
        end
        if oldIndex ~= nil then
            return oldIndex(obj, property)
        end
        return nil
    end
    local ok, result = pcall(function()
        return hookmetamethod(game, "__index", hookFunction)
    end)
    if ok and type(result) == "function" then
        oldIndex = result
        noclipOldIndex = result
    end
end

local function disableAntiNoclipConnections()
    if type(getconnections) ~= "function" then
        return
    end
    local ok, connections = pcall(getconnections, RunService.Stepped)
    if not ok or type(connections) ~= "table" then
        return
    end
    for _, connection in ipairs(connections) do
        local source = ""
        local fn = nil
        pcall(function()
            fn = connection.Function
        end)
        if fn ~= nil and type(debug) == "table" and type(debug.info) == "function" then
            local okInfo, info = pcall(debug.info, fn, "s")
            if okInfo and info ~= nil then
                source = string.lower(tostring(info))
            end
        end
        if string.find(source, "noclip", 1, true) ~= nil then
            local disabled = pcall(function()
                connection:Disable()
            end)
            if disabled then
                table.insert(noclipDisabledConnections, connection)
            end
        end
    end
end

local function enableAntiNoclipConnections()
    for _, connection in ipairs(noclipDisabledConnections) do
        pcall(function()
            connection:Enable()
        end)
    end
    noclipDisabledConnections = {}
end

local function setNoclip(enabled)
    noclipEnabled = enabled == true
    if noclipEnabled then
        disableAntiNoclipConnections()
        applyNoclipPass()
        installCanCollideHook()
        if noclipConnection == nil then
            noclipConnection = RunService.Stepped:Connect(function()
                noclipFrame += 1
                if noclipFrame % 60 == 0 then
                    noclipTrackedParts = {}
                end
                if noclipFrame % 3 == 0 then
                    applyNoclipPass()
                end
            end)
        end
    else
        if noclipConnection ~= nil then
            noclipConnection:Disconnect()
            noclipConnection = nil
        end
        restoreNoclipParts()
        enableAntiNoclipConnections()
    end
end

local noclipManual = false
local noclipHolds = {}

local function refreshNoclip()
    local shouldEnable = noclipManual or next(noclipHolds) ~= nil
    if shouldEnable ~= noclipEnabled then
        setNoclip(shouldEnable)
    elseif shouldEnable then
        applyNoclipPass()
    end
end

local function acquireNoclip(owner)
    noclipHolds[owner] = true
    refreshNoclip()
end

local function releaseNoclip(owner)
    noclipHolds[owner] = nil
    refreshNoclip()
end

local function handlerNoclip(command)
    if command.noclipState == "on" then
        noclipManual = true
    elseif command.noclipState == "off" then
        noclipManual = false
    else
        noclipManual = not noclipEnabled
    end
    refreshNoclip()
    return true, noclipEnabled and "noclip on" or "noclip off"
end

local function ensureGlueSimulationRadius()
    local now = os.clock()
    if now - lastGlueSimApplyAt < 1 then
        return
    end
    lastGlueSimApplyAt = now
    if glueSetHidden ~= nil then
        pcall(glueSetHidden, LP, "SimulationRadius", 1e9)
        pcall(glueSetHidden, LP, "MaximumSimulationRadius", 1e9)
    end
    if glueSetSimulationRadius ~= nil then
        pcall(glueSetSimulationRadius, 1e9)
    end
    if glueSetFFlag ~= nil then
        pcall(glueSetFFlag, "MinClientSimulationRadius", "1e9")
        pcall(glueSetFFlag, "MaxClientSimulationRadius", "1e9")
        pcall(glueSetFFlag, "MinimalSimRadiusBuffer", "1e9")
    end
end

local function Glue(part, behind, destOverride)
    local character = LP.Character
    if character ~= glueCachedCharacter then
        glueCachedCharacter = character
        glueCachedRoot = getCharacterRoot(character)
        glueCachedHumanoid = character and character:FindFirstChildOfClass("Humanoid")
    end
    local humanoid = glueCachedHumanoid
    local root = glueCachedRoot
    if not root or part == nil or not part.Parent then
        return false
    end
    if glueRoot ~= nil and glueRoot ~= root then
        Unglue()
    end
    if humanoid ~= nil and humanoid.Parent then
        if glueHumanoid ~= humanoid then
            glueHumanoid = humanoid
            gluePreviousPlatformStand = humanoid.PlatformStand
        end
        if not humanoid.PlatformStand then
            pcall(function()
                humanoid.PlatformStand = true
            end)
        end
    end
    local behindAmount = behind or 2
    local glueOffset = part.CFrame.LookVector * behindAmount
    local glueDest = destOverride or CFrame.new(part.Position - glueOffset) * (part.CFrame - part.CFrame.Position)
    root.CFrame = glueDest
    root.AssemblyLinearVelocity = Vector3.zero
    root.AssemblyAngularVelocity = Vector3.zero
    if glueSetHidden ~= nil then
        if glueRoot ~= root then
            glueRoot = root
            glueOriginalPart = readHiddenProperty(root, "PhysicsRepRootPart")
            glueOriginalRef = readHiddenProperty(root, "PhysicsRepRootRef")
            gluePart = nil
            glueHandle = nil
            glueAppliedPart = nil
            glueAppliedRef = nil
        end
        ensureGlueSimulationRadius()
        local hasHandleLibrary = type(glueInstanceHandle) == "table" and type(glueInstanceHandle.new) == "function"
        if gluePart ~= part or (hasHandleLibrary and glueHandle == nil) then
            local handle = nil
            if hasHandleLibrary then
                local ok, value = pcall(glueInstanceHandle.new, part)
                if ok and value then
                    handle = value
                end
            end
            glueHandle = handle
            if glueHandle ~= nil or not hasHandleLibrary then
                gluePart = part
            else
                gluePart = nil
            end
            glueAppliedRef = nil
            glueAppliedPart = nil
        end
        if glueGetHidden ~= nil then
            local currentPart = readHiddenProperty(root, "PhysicsRepRootPart")
            if currentPart ~= gluePart then
                glueAppliedPart = nil
            end
            if glueHandle ~= nil then
                local currentRef = readHiddenProperty(root, "PhysicsRepRootRef")
                if currentRef == nil then
                    glueAppliedRef = nil
                end
            end
        end
        local willApply = (glueHandle ~= nil and glueAppliedRef ~= glueHandle) or (gluePart ~= nil and glueAppliedPart ~= gluePart)
        if willApply then
            if glueOriginalPart then
                pcall(glueSetHidden, root, "PhysicsRepRootPart", glueOriginalPart)
            end
            if glueOriginalRef ~= nil then
                pcall(glueSetHidden, root, "PhysicsRepRootRef", glueOriginalRef)
            end
        end
        if glueHandle ~= nil and glueAppliedRef ~= glueHandle then
            local ok = pcall(glueSetHidden, root, "PhysicsRepRootRef", glueHandle)
            if ok then
                glueAppliedRef = glueHandle
            end
        end
        if gluePart ~= nil and glueAppliedPart ~= gluePart then
            local ok = pcall(glueSetHidden, root, "PhysicsRepRootPart", gluePart)
            if ok then
                glueAppliedPart = gluePart
            end
        end
    end
    local ok = pcall(function()
        root.CFrame = glueDest
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end)
    return ok
end

local function targetNamesOf(command)
    local names = {}
    if type(command.targetNames) == "table" then
        for _, name in ipairs(command.targetNames) do
            local text = trimString(name)
            if text ~= "" then
                table.insert(names, text)
            end
        end
    end
    if #names == 0 and command.targetName ~= nil and command.targetName ~= "" then
        table.insert(names, tostring(command.targetName))
    end
    return names
end

local function forEachTarget(names, action)
    local parts = {}
    local successes = 0
    for _, name in ipairs(names) do
        local target, err = findPlayer(name)
        if not target then
            table.insert(parts, tostring(name) .. ": " .. tostring(err))
        else
            local ok, message = action(target)
            if ok then
                successes = successes + 1
                table.insert(parts, tostring(name) .. ": " .. tostring(message or "done"))
            else
                table.insert(parts, tostring(name) .. ": " .. tostring(message or "failed"))
            end
        end
    end
    return successes == #names, table.concat(parts, "; ")
end

local function teleportAction(target)
    local ok, err = teleportToPlayer(target)
    if not ok then
        return false, tostring(err)
    end
    return true, "teleported"
end

local function flingPlayer(targetPlayer)
    local character = LP.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local myRoot = getCharacterRoot(character)
    if not myRoot or not humanoid or humanoid.Health <= 0 then
        return false, "bot character is not ready yet"
    end
    if character:FindFirstChildOfClass("ForceField") then
        return false, "bot has a ForceField"
    end
    local targetRoot = getCharacterRoot(targetPlayer.Character)
    if not targetRoot then
        return false, "target has no HumanoidRootPart yet"
    end
    acquireNoclip("fling")
    local deadline = os.clock() + 4
    local flung = false
    local lastError = nil
    while not flung and os.clock() < deadline do
        Glue(targetRoot, 0)
        local ok, err = pcall(function()
            RunService.Heartbeat:Wait()
            if not myRoot.Parent or not targetRoot.Parent then
                error("characters gone")
            end
            local vel = myRoot.AssemblyLinearVelocity
            myRoot.AssemblyLinearVelocity = vel * 8000 + Vector3.new(0, 7000, 0)
            RunService.RenderStepped:Wait()
            if targetRoot.AssemblyLinearVelocity.Magnitude > 60 then
                flung = true
            end
            if myRoot.Parent then
                myRoot.AssemblyLinearVelocity = vel
            end
            RunService.Stepped:Wait()
            if targetRoot.AssemblyLinearVelocity.Magnitude > 60 then
                flung = true
            end
            if myRoot.Parent then
                myRoot.AssemblyLinearVelocity = vel + Vector3.new(0, 0.1, 0)
            end
            RunService.PostSimulation:Wait()
            if targetRoot.AssemblyLinearVelocity.Magnitude > 60 then
                flung = true
            end
        end)
        if not ok then
            lastError = err
            break
        end
        if not myRoot.Parent or not targetRoot.Parent then
            lastError = "characters gone"
            break
        end
    end
    Unglue()
    releaseNoclip("fling")
    if flung then
        return true, "flung"
    end
    if lastError ~= nil then
        return false, tostring(lastError)
    end
    return false, "target velocity never spiked (could not fling)"
end

local function handlerBring(command)
    local names = targetNamesOf(command)
    if #names == 0 and type(command.from) == "table" and command.from.username then
        names = {tostring(command.from.username)}
    end
    if #names == 0 then
        return false, "bring has no target (host name missing)"
    end
    return forEachTarget(names, teleportAction)
end

local function handlerTeleportTo(command)
    local names = targetNamesOf(command)
    if #names == 0 then
        return false, "missing target player"
    end
    return forEachTarget(names, teleportAction)
end

local function handlerFling(command)
    local names = targetNamesOf(command)
    if #names == 0 then
        return false, "missing target player"
    end
    return forEachTarget(names, flingPlayer)
end

local function handlerFollow(command)
    local names = targetNamesOf(command)
    if #names == 0 then
        return false, "missing target player"
    end
    followTargetNames = names
    guardTargetNames = {}
    releaseNoclip("guard")
    acquireNoclip("follow")
    return true, "following " .. table.concat(names, ", ")
end

local function handlerUnfollow()
    followTargetNames = {}
    guardTargetNames = {}
    Unglue()
    releaseNoclip("follow")
    releaseNoclip("guard")
    return true, "stopped following"
end

local function handlerGuard(command)
    local names = targetNamesOf(command)
    if #names == 0 then
        return false, "missing target"
    end
    guardTargetNames = names
    followTargetNames = {}
    releaseNoclip("follow")
    acquireNoclip("guard")
    return true, "guarding " .. table.concat(names, ", ")
end

local function handlerJump()
    local character = LP.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid then
        return false, "bot character is not ready yet"
    end
    local ok, err = pcall(function()
        humanoid.Jump = true
    end)
    if not ok then
        return false, tostring(err)
    end
    pcall(function()
        humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
    end)
    return true, "jumped"
end

local function handlerRespawn()
    local character = LP.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    if not humanoid then
        return false, "bot character is not ready yet"
    end
    local ok, err = pcall(function()
        humanoid.Health = 0
    end)
    if not ok then
        return false, tostring(err)
    end
    return true, "respawned"
end

local function handlerPing()
    local hasCharacter = LP.Character ~= nil
    local uptime = math.floor(os.clock() - START_CLOCK)
    return true, string.format(
        "pong | place %s job %s uptime %ds char=%s",
        tostring(game.PlaceId),
        string.sub(tostring(game.JobId), 1, 8),
        uptime,
        tostring(hasCharacter)
    )
end

local function handlerHelp()
    return true, "commands: bring/fetch, tp/goto/teleport, fling, follow, guard, unfollow, ping, jump, noclip, respawn, leave, help"
end

local function handlerLeave()
    return true, "leaving the game"
end

local function handlerDisconnect()
    return true, "disconnecting"
end

local function handlerDisableReconnect()
    setAutoRestartDisabled()
    return true, "auto-reconnect disabled"
end

local COMMANDS = {
    bring = handlerBring,
    fetch = handlerBring,
    tp = handlerTeleportTo,
    tpbots = handlerTeleportTo,
    tpto = handlerTeleportTo,
    goto = handlerTeleportTo,
    teleport = handlerTeleportTo,
    fling = handlerFling,
    follow = handlerFollow,
    guard = handlerGuard,
    unfollow = handlerUnfollow,
    jump = handlerJump,
    noclip = handlerNoclip,
    respawn = handlerRespawn,
    reset = handlerRespawn,
    ping = handlerPing,
    help = handlerHelp,
    leave = handlerLeave,
    disconnect = handlerDisconnect,
    disablereconnect = handlerDisableReconnect,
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
        sendResult(command, false, "unknown command '" .. verb .. "'")
        return
    end
    if verb == "disconnect" then
        setAutoRestartDisabled()
        Unglue()
        sendResult(command, true, "disconnecting (auto-restart/rejoin disabled)")
        stopBot("Disconnected by host")
        local ok, err = pcall(function()
            LP:Kick("Disconnected by host")
        end)
        if not ok then
            warn("[bot] could not kick: " .. tostring(err))
            notifyHost("error", "could not kick: " .. tostring(err))
        end
        return
    end
    if verb == "leave" then
        sendResult(command, true, "leaving the game")
        local ok, err = pcall(function()
            LP:Kick("Left by host command")
        end)
        if not ok then
            warn("[bot] could not leave: " .. tostring(err))
            notifyHost("error", "could not leave: " .. tostring(err))
        end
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

local followRecovering = false
local followRecoveryUntil = 0
local followLostTicks = 0
local followNextWanderAt = 0
local cachedFollowName = nil
local lastFollowMissingName = nil
local cachedTargetRoot = nil
local cachedTargetCharacter = nil
local cachedOwnCharacter = nil
local cachedOwnRoot = nil
local cachedOwnHumanoid = nil
local guardLostTicks = 0
local cachedGuardName = nil
local cachedGuardRoot = nil
local cachedGuardCharacter = nil

local function hasNetworkOwnership(root)
    if root == nil then
        return false
    end
    local ok, owner = pcall(root.GetNetworkOwner, root)
    if not ok then
        return true
    end
    return owner == LP
end

local function followTick()
        local names = followTargetNames
        if #names > 0 then
            local index = (math.floor(os.clock() / 2) % #names) + 1
            local wantedName = names[index]
            if wantedName ~= cachedFollowName or cachedTargetRoot == nil or cachedTargetRoot.Parent == nil or cachedTargetCharacter == nil or not cachedTargetRoot:IsDescendantOf(cachedTargetCharacter) then
                local target = findPlayer(wantedName)
                cachedTargetCharacter = target and target.Character or nil
                cachedTargetRoot = cachedTargetCharacter and getCharacterRoot(cachedTargetCharacter)
                cachedFollowName = wantedName
                if target == nil then
                	if wantedName ~= lastFollowMissingName then
                		lastFollowMissingName = wantedName
                		notifyHost("warn", "follow target not found: " .. wantedName)
                	end
                elseif lastFollowMissingName == wantedName then
                	lastFollowMissingName = nil
                end
            end
            local targetHumanoid = cachedTargetCharacter and cachedTargetCharacter:FindFirstChildOfClass("Humanoid")
            local targetRoot = cachedTargetRoot
            if targetHumanoid == nil or targetHumanoid.Health <= 0 then
                targetRoot = nil
            end
            local character = LP.Character
            if character ~= cachedOwnCharacter then
                cachedOwnCharacter = character
                cachedOwnRoot = getCharacterRoot(character)
                cachedOwnHumanoid = character and character:FindFirstChildOfClass("Humanoid")
            end
            local root = cachedOwnRoot
            local humanoid = cachedOwnHumanoid
            if followRecovering then
                if root ~= nil and hasNetworkOwnership(root) then
                    followRecovering = false
                    followLostTicks = 0
                elseif os.clock() >= followRecoveryUntil then
                    followRecovering = false
                    followLostTicks = 0
                elseif humanoid ~= nil and humanoid.Health > 0 and root ~= nil and os.clock() >= followNextWanderAt then
                    followNextWanderAt = os.clock() + 1.5
                    local angle = math.random() * math.pi * 2
                    local destination = root.Position + Vector3.new(math.cos(angle) * 18, 0, math.sin(angle) * 18)
                    pcall(function()
                        humanoid:MoveTo(destination)
                    end)
                end
            elseif targetRoot ~= nil and root ~= nil then
                if hasNetworkOwnership(root) then
                    followLostTicks = 0
                    Glue(targetRoot)
                else
                    followLostTicks = followLostTicks + 1
                    if followLostTicks >= 30 then
                        followLostTicks = 0
                        followRecovering = true
                        followRecoveryUntil = os.clock() + 4
                        followNextWanderAt = 0
                        Unglue()
                        notifyHost("warn", "lost network ownership while following, trying to recover")
                    else
                        Glue(targetRoot)
                    end
                end
            else
                Unglue()
            end
            RunService.PreSimulation:Wait()
        else
            followRecovering = false
            followLostTicks = 0
            releaseNoclip("follow")
            if #guardTargetNames == 0 then
                task.wait(0.25)
            end
        end
end

local function guardTick()
    local names = guardTargetNames
    if #names == 0 then
        return
    end
    local index = (math.floor(os.clock() / 2) % #names) + 1
    local wantedName = names[index]
    if wantedName ~= cachedGuardName or cachedGuardRoot == nil or cachedGuardRoot.Parent == nil or cachedGuardCharacter == nil or not cachedGuardRoot:IsDescendantOf(cachedGuardCharacter) then
        local target = findPlayer(wantedName)
        cachedGuardCharacter = target and target.Character or nil
        cachedGuardRoot = cachedGuardCharacter and getCharacterRoot(cachedGuardCharacter)
        cachedGuardName = wantedName
    end
    local targetHumanoid = cachedGuardCharacter and cachedGuardCharacter:FindFirstChildOfClass("Humanoid")
    local targetRoot = cachedGuardRoot
    if targetHumanoid == nil or targetHumanoid.Health <= 0 then
        targetRoot = nil
    end
    local character = LP.Character
    local root = character and getCharacterRoot(character)
    if targetRoot == nil or root == nil then
        Unglue()
        RunService.PreSimulation:Wait()
        return
    end
    local playerNames = {}
    for _, player in ipairs(Players:GetPlayers()) do
        table.insert(playerNames, player.Name)
    end
    table.sort(playerNames)
    local myIndex = 1
    for i, name in ipairs(playerNames) do
        if name == LP.Name then
            myIndex = i
            break
        end
    end
    local angle = ((myIndex - 1) / math.max(#playerNames, 1)) * math.pi * 2
    local circlePos = targetRoot.Position + Vector3.new(math.cos(angle) * 8, 0, math.sin(angle) * 8)
    local dest = CFrame.lookAt(circlePos, Vector3.new(targetRoot.Position.X, circlePos.Y, targetRoot.Position.Z))
    if hasNetworkOwnership(root) then
        guardLostTicks = 0
        Glue(targetRoot, nil, dest)
    else
        guardLostTicks = guardLostTicks + 1
        if guardLostTicks >= 30 then
            guardLostTicks = 0
            notifyHost("warn", "lost network ownership while guarding, trying to recover")
            Unglue()
        else
            Glue(targetRoot, nil, dest)
        end
    end
    RunService.PreSimulation:Wait()
end


task.spawn(function()
    while not stopped do
        local ok, err = pcall(followTick)
        if not ok then
            warn("[bot] follow tick error: " .. tostring(err))
            notifyHost("error", "follow tick error: " .. tostring(err))
            task.wait()
        end
        local guardOk, guardErr = pcall(guardTick)
        if not guardOk then
            warn("[bot] guard tick error: " .. tostring(guardErr))
            notifyHost("error", "guard tick error: " .. tostring(guardErr))
            task.wait()
        end
    end
    Unglue()
    releaseNoclip("follow")
    releaseNoclip("guard")
end)

task.spawn(function()
    local ws = nil
    local wsAnnounced = false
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
                wsAnnounced = false
            else
                sent = sendWebSocket(ws, withIdentity({type = "heartbeat"}))
                if not sent then
                    closeWebSocket(ws)
                    ws = nil
                    if wsSocket == ws then
                        wsSocket = nil
                    end
                    wsAnnounced = false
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
                if sent then
                    failures = 0
                    if not wsAnnounced then
                        print("[bot] connected to relay over websocket")
                        wsAnnounced = true
                    end
                else
                    closeWebSocket(ws)
                    ws = nil
                    wsSocket = nil
                    wsAnnounced = false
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

