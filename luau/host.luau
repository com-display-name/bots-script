local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")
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

if sharedState and sharedState.__hostRelayRunning then
    warn("[host] host script is already running in this client")
    return
end
if sharedState then
    sharedState.__hostRelayRunning = true
end

if string.sub(BASE_URL, 1, 2) == "__" then
    warn("[host] BASE_URL placeholder was not replaced - run the /host loadstring from the relay server")
    if sharedState then
        sharedState.__hostRelayRunning = nil
    end
    return
end

if sharedState then
    sharedState.__HostRelayDisabled = nil
end

local stopped = false
local SESSION_ID = HttpService:GenerateGUID(false)
local wsSocket = nil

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
        role = "host",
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
        sharedState.__HostRelayDisabled = true
    end
end

local function queueAutoRestart()
    if autoRestartQueued then
        return true
    end
    if type(queueonteleport) ~= "function" then
        return false
    end
    local url = BASE_URL .. "/host"
    local source = "task.wait(2); if not (getgenv and getgenv().__HostRelayDisabled) then loadstring(game:HttpGet(" .. string.format("%q", url) .. "))() end"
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

local COMMAND_SYNTAX = {
}

local function editDistance(a, b)
    local lengthA = #a
    local lengthB = #b
    if lengthA == 0 then
        return lengthB
    end
    if lengthB == 0 then
        return lengthA
    end
    local previous = {}
    for j = 0, lengthB do
        previous[j] = j
    end
    for i = 1, lengthA do
        local current = {[0] = i}
        for j = 1, lengthB do
            local cost = 0
            if string.sub(a, i, i) ~= string.sub(b, j, j) then
                cost = 1
            end
            current[j] = math.min(previous[j] + 1, current[j - 1] + 1, previous[j - 1] + cost)
        end
        previous = current
    end
    return previous[lengthB]
end

local function tokenHasListItems(token)
    if token == nil then
        return false
    end
    local cleaned = string.gsub(tostring(token), "[,%s]", "")
    return cleaned ~= ""
end

local function validateRelaySyntax(verb, tokens)
    if verb == "bring" then
        if tokens[2] ~= nil and string.lower(tostring(tokens[2])) == "to" and not tokenHasListItems(tokens[3]) then
            return false
        end
        return true
    end
    if verb == "tp" or verb == "fling" then
        return tokenHasListItems(tokens[2])
    end
    return true
end

local CenturionLibrary
local BundleOk, BundleErr = pcall(function()
    CenturionLibrary = (function()
type ParseResult__DARKLUA_TYPE_a={
tokens:{Token__DARKLUA_TYPE_b},
unclosed_quote:boolean,
}

type Token__DARKLUA_TYPE_b={
span:vector,
text:string,
quoted:boolean,
}

type Command__DARKLUA_TYPE_c<T...> ={
read callback:(ctx:ExecutionContext__DARKLUA_TYPE_o,T...)->...any,
read description:string?,
read arguments:(()->T...)?,
read guards:{string|Guard__DARKLUA_TYPE_p}?,
}

type CommandDefinition__DARKLUA_TYPE_d<T...> ={
read description:string?,
read arguments:(()->T...)?,
read guards:{string|Guard__DARKLUA_TYPE_p}?,
}

type CommandBuilder__DARKLUA_TYPE_e<T...> ={
callback:(self:CommandBuilder__DARKLUA_TYPE_e<T...>,callback:(ctx:ExecutionContext__DARKLUA_TYPE_o,T...)->...any)->(),
}

type SuggestionData__DARKLUA_TYPE_f={
text:string,
description:string?,

aliases:{string}?,
}

type Suggestion__DARKLUA_TYPE_g=string|SuggestionData__DARKLUA_TYPE_f

type SuggestionList__DARKLUA_TYPE_h={read[number]:Suggestion__DARKLUA_TYPE_g}

type Argument__DARKLUA_TYPE_i<O=any> ={
name:string,
type:string,
optional:boolean?,
description:string?,
num_args:(number|"rest")?,
suggestions:SuggestionList__DARKLUA_TYPE_h?,
options:O?,
}

type SuggestionContext__DARKLUA_TYPE_j={

command:string,

arguments:{string},
}

type SingleArgumentType__DARKLUA_TYPE_k<T=unknown> ={
kind:"single",
transform:(text:string,executor:Player,arg:Argument__DARKLUA_TYPE_i)->Result__DARKLUA_TYPE_u<T>,
suggestions:((text:string,executor:Player,arg:Argument__DARKLUA_TYPE_i,context:SuggestionContext__DARKLUA_TYPE_j)->SuggestionList__DARKLUA_TYPE_h)?,

check:((text:string,executor:Player,arg:Argument__DARKLUA_TYPE_i)->string?)?,
}

type ListArgumentType__DARKLUA_TYPE_l<T=unknown> ={
kind:"list",
transform:(text:{string},executor:Player,arg:Argument__DARKLUA_TYPE_i)->Result__DARKLUA_TYPE_u<T>,
suggestions:((text:string,executor:Player,arg:Argument__DARKLUA_TYPE_i,context:SuggestionContext__DARKLUA_TYPE_j)->SuggestionList__DARKLUA_TYPE_h)?,
check:((text:{string},executor:Player,arg:Argument__DARKLUA_TYPE_i)->string?)?,
}

type ArgumentType__DARKLUA_TYPE_m<T=unknown> =SingleArgumentType__DARKLUA_TYPE_k<T>|ListArgumentType__DARKLUA_TYPE_l<T>

type ArgumentFn__DARKLUA_TYPE_n<T,O=any> =(
name:string,
description:string?,
suggestions:SuggestionList__DARKLUA_TYPE_h?,
options:O?
)->T

type ExecutionContext__DARKLUA_TYPE_o={
executor:Player,
command:string,
input:string,
arguments:{string},
response:Response__DARKLUA_TYPE_r?,

reply:(message:string)->(),
error:(message:string)->(),
}

type Guard__DARKLUA_TYPE_p=(context:ExecutionContext__DARKLUA_TYPE_o)->boolean

type FailReason__DARKLUA_TYPE_q="unknown"|"guard"|"arguments"|"callback"

type Response__DARKLUA_TYPE_r={
success:boolean,
message:string,
timestamp:number,
}

type Ok__DARKLUA_TYPE_s<T=unknown> ={
success:true,
read value:T,
}

type Err__DARKLUA_TYPE_t={
success:false,
read error:string,
}

type Result__DARKLUA_TYPE_u<T=unknown> =Ok__DARKLUA_TYPE_s<T>|Err__DARKLUA_TYPE_t

type CommandMap__DARKLUA_TYPE_v={[string]:Command__DARKLUA_TYPE_c<unknown>}

type ArgumentRange__DARKLUA_TYPE_w={
first:number,
last:number,
}

type LogLevel__DARKLUA_TYPE_x="warn"|"error"

type LogInfo__DARKLUA_TYPE_y={
executor:Player?,
command:string?,
input:string?,
guard:string?,
traceback:string?,
}

type Logger__DARKLUA_TYPE_z=(level:LogLevel__DARKLUA_TYPE_x,message:string,info:LogInfo__DARKLUA_TYPE_y)->()

type CaughtError__DARKLUA_TYPE_A={
message:string,
traceback:string,
}

type Resolution__DARKLUA_TYPE_B={

name:string?,

name_end:number,
args:{string},
tokens:{Token__DARKLUA_TYPE_b},
unclosed_quote:boolean,
}

type RegisterCallback__DARKLUA_TYPE_C=(name:string,command:Command__DARKLUA_TYPE_c<unknown>)->()

type Services__DARKLUA_TYPE_D={
Players:Players,
RunService:RunService,
Teams:Teams,
}

type Tier__DARKLUA_TYPE_E=(player:Player,text:string)->boolean

type PlayerOptions__DARKLUA_TYPE_F={

random:boolean?,
}

type PlayersOptions__DARKLUA_TYPE_G={
random:boolean?,

all:boolean?,
}

type UserInfo__DARKLUA_TYPE_H={
id:number,
name:string,
player:Player?,
}

type Argument__DARKLUA_TYPE_I<O=any> =Argument__DARKLUA_TYPE_i<O>

type ArgumentType__DARKLUA_TYPE_J<T=unknown> =ArgumentType__DARKLUA_TYPE_m<T>

type ArgumentFn__DARKLUA_TYPE_K<T,O=any> =ArgumentFn__DARKLUA_TYPE_n<T,O>

type Suggestion__DARKLUA_TYPE_L=Suggestion__DARKLUA_TYPE_g
type SuggestionData__DARKLUA_TYPE_M=SuggestionData__DARKLUA_TYPE_f
type SuggestionList__DARKLUA_TYPE_N=SuggestionList__DARKLUA_TYPE_h
type SuggestionContext__DARKLUA_TYPE_O=SuggestionContext__DARKLUA_TYPE_j
type Command__DARKLUA_TYPE_P<T...> =Command__DARKLUA_TYPE_c<T...>

type CommandDefinition__DARKLUA_TYPE_Q<T...> =CommandDefinition__DARKLUA_TYPE_d<T...>

type CommandBuilder__DARKLUA_TYPE_R<T...> =CommandBuilder__DARKLUA_TYPE_e<T...>

type Ok__DARKLUA_TYPE_S<T=unknown> =Ok__DARKLUA_TYPE_s<T>

type Err__DARKLUA_TYPE_T=Err__DARKLUA_TYPE_t
type Result__DARKLUA_TYPE_U<T=unknown> =Result__DARKLUA_TYPE_u<T>

type Context__DARKLUA_TYPE_V=ExecutionContext__DARKLUA_TYPE_o
type Response__DARKLUA_TYPE_W=Response__DARKLUA_TYPE_r
type FailReason__DARKLUA_TYPE_X=FailReason__DARKLUA_TYPE_q
type PlayerOptions__DARKLUA_TYPE_Y=PlayerOptions__DARKLUA_TYPE_F
type PlayersOptions__DARKLUA_TYPE_Z=PlayersOptions__DARKLUA_TYPE_G
type UserInfo__DARKLUA_TYPE__=UserInfo__DARKLUA_TYPE_H
type ArgumentRange__DARKLUA_TYPE_0=ArgumentRange__DARKLUA_TYPE_w
type LogLevel__DARKLUA_TYPE_1=LogLevel__DARKLUA_TYPE_x
type LogInfo__DARKLUA_TYPE_2=LogInfo__DARKLUA_TYPE_y
type Logger__DARKLUA_TYPE_3=Logger__DARKLUA_TYPE_z
type Token__DARKLUA_TYPE_4=Token__DARKLUA_TYPE_b
type ParseResult__DARKLUA_TYPE_5=ParseResult__DARKLUA_TYPE_a
type Resolution__DARKLUA_TYPE_6=Resolution__DARKLUA_TYPE_B
type Token__DARKLUA_TYPE_7={
read span:vector,
}

type MapInfo__DARKLUA_TYPE_8={
case_sensitive:boolean?,
min_score:number?,
}

type Suggestion__DARKLUA_TYPE_9={
name:string,
type:string,
description:string?,
}

type Options__DARKLUA_TYPE_aa={
hide_on_lost_focus:boolean,
activation_keys:{Enum.KeyCode},
theme:Theme__DARKLUA_TYPE_ac,
font:Font,
transparency:number,
format_date:(log:Log__DARKLUA_TYPE_ag)->string,
visible_suggestions:number,
max_suggestions:number,

header_title:string,
header_icon:string,
clear_button:boolean,

text_size:number,
subtext_size:number,

anchor:Vector2,
width:UDim,
position:UDim2,
display_order:number,
}

type OptionsPartial__DARKLUA_TYPE_ab={
hide_on_lost_focus:boolean?,
activation_keys:{Enum.KeyCode}?,
theme:Theme__DARKLUA_TYPE_ac?,
font:Font?,
transparency:number?,
format_date:((log:Log__DARKLUA_TYPE_ag)->string)?,
visible_suggestions:number?,
max_suggestions:number?,

header_title:string?,
header_icon:string?,
clear_button:boolean?,

text_size:number?,
subtext_size:number?,

anchor:Vector2?,
width:UDim?,
position:UDim2?,
display_order:number?,
}

type Theme__DARKLUA_TYPE_ac={
background:Color3,
surface:Color3,
text:Color3,
subtext:Color3,
highlight:Color3,
success:Color3,
error:Color3,
}

type AnalysisSuggestion__DARKLUA_TYPE_ad={
kind:"command"|"argument",
name:string,
description:string?,

matches:{vector},

span:vector,
replace:string,
}

type AnalysisArgument__DARKLUA_TYPE_ae={
index:number,
type:string,
kind:"single"|"list",
}

type AnalysisResult__DARKLUA_TYPE_af={
result:Result__DARKLUA_TYPE_U<unknown>,
command:string?,
argument:AnalysisArgument__DARKLUA_TYPE_ae?,
suggestions:{AnalysisSuggestion__DARKLUA_TYPE_ad},

hidden_suggestions:number?,
}

type Log__DARKLUA_TYPE_ag={
command:string,
response:Response__DARKLUA_TYPE_W,
}

type TextStyle__DARKLUA_TYPE_ah="normal"|"error"|"subtext"|"bg"|"highlight"

type TextSegment__DARKLUA_TYPE_ai={
first:number,
last:number,
color:Color3,
}

type SourceNode__DARKLUA_TYPE_aj<T> ={
cache:T,
[number]:Node__DARKLUA_TYPE_ak<T>
}

type Node__DARKLUA_TYPE_ak<T> ={
cache:T,
effect:((T)->T)|false,
cleanups:{()->()}|false,

context:{[number]:unknown}|false,

owned:{Node__DARKLUA_TYPE_ak<T>}|false,
owner:Node__DARKLUA_TYPE_ak<T>|false,

parents:{SourceNode__DARKLUA_TYPE_aj<T>},
[number]:Node__DARKLUA_TYPE_ak<T>
}

type Node__DARKLUA_TYPE_al<T> =Node__DARKLUA_TYPE_ak<T>

type Node__DARKLUA_TYPE_am<T> =Node__DARKLUA_TYPE_ak<T>

type userdata__DARKLUA_TYPE_an={__USERDATA:true}

type ProxyMT__DARKLUA_TYPE_ao={
proxy:userdata__DARKLUA_TYPE_an,
data:Data__DARKLUA_TYPE_ap,
__index:any,
__newindex:any
}

type Data__DARKLUA_TYPE_ap={
name:string,
parent:Data__DARKLUA_TYPE_ap?,
children:{Data__DARKLUA_TYPE_ap},
changed:{[string]:RBXScriptSignal},
properties:{[string]:unknown},
destroying:RBXScriptSignal,
class:string,
type:"Instance"
}

type Node__DARKLUA_TYPE_aq<T> =Node__DARKLUA_TYPE_ak<T>

type Action__DARKLUA_TYPE_ar={
priority:number,
callback:(Instance)->()
}

type Node__DARKLUA_TYPE_as<T> =Node__DARKLUA_TYPE_ak<T>

type Array__DARKLUA_TYPE_at<V> ={V}

type ArrayOrV__DARKLUA_TYPE_au<V> ={ArrayOrV__DARKLUA_TYPE_au<V>}|V

type Map__DARKLUA_TYPE_av<K,V> ={[K]:V}

type Cache__DARKLUA_TYPE_aw={

events:Array__DARKLUA_TYPE_at<
|string
|(()->())
>,


actions:Map__DARKLUA_TYPE_av<
number,
Array__DARKLUA_TYPE_at<(Instance)->()>
>,


parent:unknown,


nested_debug:Map__DARKLUA_TYPE_av<
number,
Map__DARKLUA_TYPE_av<string,true>
>,



nested_stack:{{}|number}
}

type Instances__DARKLUA_TYPE_ax={
Folder:Folder,
BillboardGui:BillboardGui,
CanvasGroup:CanvasGroup,
Frame:Frame,
ImageButton:ImageButton,
ImageLabel:ImageLabel,
ScreenGui:ScreenGui,
ScrollingFrame:ScrollingFrame,
SurfaceGui:SurfaceGui,
TextBox:TextBox,
TextButton:TextButton,
TextLabel:TextLabel,
UIAspectRatioConstraint:UIAspectRatioConstraint,
UICorner:UICorner,
UIGradient:UIGradient,
UIGridLayout:UIGridLayout,
UIListLayout:UIListLayout,
Camera:Camera,
WorldModel:WorldModel,
}

type function Properties__DARKLUA_TYPE_ay(instance:type?)
local a=types.newtable()

while instance do
for b,c in instance:properties()do
local d=c.read and c.read.tag=="table"and c.read:readproperty(types.singleton"Connect")
if d then
local e=d:parameters().head
if not e then continue end
local g=e[2]
if not g then continue end
a:setproperty(b,types.optional(g))
elseif c.write then
a:setproperty(b,types.optional(types.unionof(
c.write,
types.newfunction({},{head={c.write}})
)))
end
end

instance=instance:readparent()
end

a:setindexer(types.number,types.any)

return a
end

type Create__DARKLUA_TYPE_az=<Name>(Name|keyof<Instances__DARKLUA_TYPE_ax>|"")->(Properties__DARKLUA_TYPE_ay<index<Instances__DARKLUA_TYPE_ax,Name>>)->index<Instances__DARKLUA_TYPE_ax,Name>

type Node__DARKLUA_TYPE_aA<T> =Node__DARKLUA_TYPE_ak<T>

type Source__DARKLUA_TYPE_aB<T> =(()->T)&((value:T)->T)

type Destroyable__DARKLUA_TYPE_aC={destroy:(any)->()}|{Destroy:(any)->()}

type Disconnectable__DARKLUA_TYPE_aD={disconnect:(any)->()}|{Disconnect:(any)->()}

type Node__DARKLUA_TYPE_aE<T> =Node__DARKLUA_TYPE_ak<T>

type Node__DARKLUA_TYPE_aF<T> =Node__DARKLUA_TYPE_ak<T>

type Context__DARKLUA_TYPE_aG<T> =(()->T)&(<U>(T,()->U)->U)

type Array__DARKLUA_TYPE_aH<T> ={T}

type Map__DARKLUA_TYPE_aI<K,V> ={[K]:V}

type Source__DARKLUA_TYPE_aJ<T> =()->T

type Component__DARKLUA_TYPE_aK<T> =(Source__DARKLUA_TYPE_aJ<boolean>)->(T,...number)

type Array__DARKLUA_TYPE_aL<T> ={T}

type Source__DARKLUA_TYPE_aM<T> =()->T

type Array__DARKLUA_TYPE_aN<T> ={T}

type Map__DARKLUA_TYPE_aO<K,V> ={[K]:V}

type Source__DARKLUA_TYPE_aP<T> =()->T

type Array__DARKLUA_TYPE_aQ<T> ={T}

type Map__DARKLUA_TYPE_aR<K,V> ={[K]:V}

type Source__DARKLUA_TYPE_aS<T> =()->T

type Node__DARKLUA_TYPE_aT<T> =Node__DARKLUA_TYPE_ak<T>

type SourceNode__DARKLUA_TYPE_aU<T> =SourceNode__DARKLUA_TYPE_aj<T>

type Animatable__DARKLUA_TYPE_aV=number|CFrame|Color3|UDim|UDim2|Vector2|Vector3

type SpringState__DARKLUA_TYPE_aW<T> ={
k:number,
c:number,

x0_123:vector,x0_456:vector,
x_123:vector,x_456:vector,
x1_123:vector,x1_456:vector,
v_123:vector,v_456:vector,

source_value:T
}

type SpringSettings__DARKLUA_TYPE_aX<T> =({
position:T?,
velocity:T?,
impulse:T?
})->()

type TypeToVec6__DARKLUA_TYPE_aY<T> =(T)->(vector,vector)

type Vec6ToType__DARKLUA_TYPE_aZ<T> =(vector,vector)->T

type Source__DARKLUA_TYPE_a_<T> =Source__DARKLUA_TYPE_aB<T>

type source__DARKLUA_TYPE_a0<T> =Source__DARKLUA_TYPE_a_<T>

type Context__DARKLUA_TYPE_a1<T> =Context__DARKLUA_TYPE_aG<T>

type context__DARKLUA_TYPE_a2<T> =Context__DARKLUA_TYPE_a1<T>

type source__DARKLUA_TYPE_a3<T> =source__DARKLUA_TYPE_a0<T>

type Source__DARKLUA_TYPE_a4<T> =Source__DARKLUA_TYPE_a_<T>

type context__DARKLUA_TYPE_a5<T> =context__DARKLUA_TYPE_a2<T>

type Context__DARKLUA_TYPE_a6<T> =Context__DARKLUA_TYPE_a1<T>

type Can__DARKLUA_TYPE_a7<T> =T|(()->T)

type Background__DARKLUA_TYPE_a8={
read size:Can__DARKLUA_TYPE_a7<UDim2>?,
read position:Can__DARKLUA_TYPE_a7<UDim2>?,
read anchor:Can__DARKLUA_TYPE_a7<Vector2>?,
read color:Can__DARKLUA_TYPE_a7<Color3>?,
read zindex:Can__DARKLUA_TYPE_a7<number>?,
read auto:Can__DARKLUA_TYPE_a7<Enum.AutomaticSize|"X"|"Y"|"XY">?,
read order:Can__DARKLUA_TYPE_a7<number>?,
read transparency:Can__DARKLUA_TYPE_a7<number>?,
read visible:Can__DARKLUA_TYPE_a7<boolean>?,

[number]:unknown,
}

type Can__DARKLUA_TYPE_a9<T> =T|(()->T)

type Container__DARKLUA_TYPE_ba={
read size:Can__DARKLUA_TYPE_a9<UDim2>?,
read position:Can__DARKLUA_TYPE_a9<UDim2>?,
read anchor:Can__DARKLUA_TYPE_a9<Vector2>?,
read zindex:Can__DARKLUA_TYPE_a9<number>?,
read auto:Can__DARKLUA_TYPE_a9<Enum.AutomaticSize|"X"|"Y"|"XY">?,
read order:Can__DARKLUA_TYPE_a9<number>?,
read clip:Can__DARKLUA_TYPE_a9<boolean>?,
read visible:Can__DARKLUA_TYPE_a9<boolean>?,

[number]:unknown,
}

type Mode__DARKLUA_TYPE_bb="normal"|"even"|"scale"|"floor"|"ceil"

type Can__DARKLUA_TYPE_bc<T> =T|(()->T)

type Divider__DARKLUA_TYPE_bd={
read order:Can__DARKLUA_TYPE_bc<number>?,
read visible:Can__DARKLUA_TYPE_bc<boolean>?,
}

type Can__DARKLUA_TYPE_be<T> =T|(()->T)

type Image__DARKLUA_TYPE_bf={
read image:Can__DARKLUA_TYPE_be<string>,
read size:Can__DARKLUA_TYPE_be<UDim2>?,
read color:Can__DARKLUA_TYPE_be<Color3>?,
read transparency:Can__DARKLUA_TYPE_be<number>?,
read order:Can__DARKLUA_TYPE_be<number>?,
read visible:Can__DARKLUA_TYPE_be<boolean>?,

[number]:unknown,
}

type Can__DARKLUA_TYPE_bg<T> =T|(()->T)

type Text__DARKLUA_TYPE_bh={
read size:Can__DARKLUA_TYPE_bg<UDim2>?,
read auto:Can__DARKLUA_TYPE_bg<Enum.AutomaticSize|"X"|"Y"|"XY">?,
read order:Can__DARKLUA_TYPE_bg<number>?,

read text:Can__DARKLUA_TYPE_bg<string>,
read weight:Can__DARKLUA_TYPE_bg<Enum.FontWeight>?,
read text_size:Can__DARKLUA_TYPE_bg<number>?,
read text_style:Can__DARKLUA_TYPE_bg<TextStyle__DARKLUA_TYPE_ah>?,

read color:Can__DARKLUA_TYPE_bg<Color3>?,
read xalignment:Can__DARKLUA_TYPE_bg<Enum.TextXAlignment>?,
read wrapped:Can__DARKLUA_TYPE_bg<boolean>?,
read rich_text:Can__DARKLUA_TYPE_bg<boolean>?,
read zindex:Can__DARKLUA_TYPE_bg<number>?,
read transparency:Can__DARKLUA_TYPE_bg<number>?,

[number]:unknown,
}

type Can__DARKLUA_TYPE_bi<T> =T|(()->T)

type ButtonIcon__DARKLUA_TYPE_bj={
read key:Enum.KeyCode,
read order:Can__DARKLUA_TYPE_bi<number>?,
}

type Can__DARKLUA_TYPE_bk<T> =T|(()->T)

type Padding__DARKLUA_TYPE_bl={
read padding:Can__DARKLUA_TYPE_bk<number>?,
read x:Can__DARKLUA_TYPE_bk<number>?,
read y:Can__DARKLUA_TYPE_bk<number>?,
read left:Can__DARKLUA_TYPE_bk<number>?,
read right:Can__DARKLUA_TYPE_bk<number>?,
read top:Can__DARKLUA_TYPE_bk<number>?,
read bottom:Can__DARKLUA_TYPE_bk<number>?,
}

type Header__DARKLUA_TYPE_bm={
read order:number?,
read on_clear:()->(),
read on_close:()->(),
}

type Kind__DARKLUA_TYPE_bn="command"|"argument"|"string"|"invalid"

type Can__DARKLUA_TYPE_bo<T> =T|(()->T)

type TextBoxProps__DARKLUA_TYPE_bp={
read width:Can__DARKLUA_TYPE_bo<number>?,
read height:Can__DARKLUA_TYPE_bo<number>?,

read text:Can__DARKLUA_TYPE_bo<string>,
read text_size:Can__DARKLUA_TYPE_bo<number>?,
read text_style:Can__DARKLUA_TYPE_bo<TextStyle__DARKLUA_TYPE_ah>?,

read color:Can__DARKLUA_TYPE_bo<Color3>?,
read wrapped:Can__DARKLUA_TYPE_bo<boolean>?,
read weight:Can__DARKLUA_TYPE_bo<Enum.FontWeight>?,
read rich_text:Can__DARKLUA_TYPE_bo<boolean>?,
read background_color:Can__DARKLUA_TYPE_bo<Color3>?,
read background_transparency:Can__DARKLUA_TYPE_bo<number>?,
read placeholder:Can__DARKLUA_TYPE_bo<string>?,
read focused:Can__DARKLUA_TYPE_bo<boolean>?,
read xalignment:Can__DARKLUA_TYPE_bo<Enum.TextXAlignment>?,
read multiline:Can__DARKLUA_TYPE_bo<boolean>?,
read editable:Can__DARKLUA_TYPE_bo<boolean>?,
read transparency:Can__DARKLUA_TYPE_bo<number>?,

read submit_on_keyboard_return:boolean?,

read bind_open_keyboard:((open:()->())->())?,

read update_text:((string)->())?,
read update_focused:((focused:boolean,enter:boolean)->())?,

read enter:((string)->())?,

[number]:unknown,
}

type History__DARKLUA_TYPE_bq={
read max_lines:number|(()->number),

read max_height:(()->number)?,
read on_select:(command:string)->(),
read order:number?,

[number]:unknown,
}

type SegmentedText__DARKLUA_TYPE_br={
read text:()->string,
read segments:()->{TextSegment__DARKLUA_TYPE_ai},
read zindex:number?,


read bind_tint:((tint:()->ColorSequence?)->())?,
}

type Can__DARKLUA_TYPE_bs<T> =T|(()->T)

type Stroke__DARKLUA_TYPE_bt={
read color:Can__DARKLUA_TYPE_bs<Color3>?,
read thickness:Can__DARKLUA_TYPE_bs<number>?,
read transparency:Can__DARKLUA_TYPE_bs<number>?,
}

type Suggestions__DARKLUA_TYPE_bu={
read analysis:()->AnalysisResult__DARKLUA_TYPE_af,
read selected_suggestion:()->number,
read on_select:(suggestion:AnalysisSuggestion__DARKLUA_TYPE_ad)->(),

read on_press:(()->())?,

read on_release:(()->())?,

read max_height:(()->number)?,
read order:number?,

[number]:unknown,
}local a={cache={}::any}do do local function __modImpl()












local function parse_escaped_char(b:string):string
if b=="n"then
return"\n"
elseif b=="t"then
return"\t"
elseif b=="r"then
return"\r"
elseif b=="\\"then
return"\\"
elseif b=='"'then
return'"'
elseif b=="'"then
return"'"
end

return b
end

local function parse(b:string,c:string):ParseResult__DARKLUA_TYPE_a
local d:{Token__DARKLUA_TYPE_b}={}

local e
local g=false
local h:string?
local i=false
local j=""

for k=1,#b do
local l=b:sub(k,k)

if g then
if e==nil then
e=k-1
end

j=j..parse_escaped_char(l)
g=false
continue
end

if l=="\\"then
g=true
continue
end



if(l=='"'or l=="'")and e==nil then
h=l
i=true
e=k
continue
end

if l==h then
h=nil
continue
end

if not h and l==c then
if e~=nil then
table.insert(d,{
span=vector.create(e,k-1,0),
text=j,
quoted=i,
})
e=nil
j=""
i=false
end
continue
end

if e==nil then
e=k
end

j=j..l
end

if e~=nil then
table.insert(d,{
span=vector.create(e,#b,0),
text=j,
quoted=i,
})
end

return{
tokens=d,
unclosed_quote=h~=nil,
}
end

return parse end function a.a():typeof(__modImpl())local b=a.cache.a if not b then b={c=__modImpl()}a.cache.a=b end return b.c end end do local function __modImpl()














































































































return nil end function a.b():typeof(__modImpl())local b=a.cache.b if not b then b={c=__modImpl()}a.cache.b=b end return b.c end end do local function __modImpl()a.b()



local function success<T>(b:T):Ok__DARKLUA_TYPE_s<T>
return{
success=true,
value=b,
}
end

local function error(b:string):Err__DARKLUA_TYPE_t
return{
success=false,
error=b,
}
end

return{
success=success,
error=error,
}end function a.c():typeof(__modImpl())local b=a.cache.c if not b then b={c=__modImpl()}a.cache.c=b end return b.c end end do local function __modImpl()

local b=a.a()
local c=a.c()a.b()


local d:{[string]:ArgumentType__DARKLUA_TYPE_m<unknown>}={}



local function declarator<T,O>(e:string):ArgumentFn__DARKLUA_TYPE_n<T,O>
local function create(
g:string,
h:string?,
i:SuggestionList__DARKLUA_TYPE_h?,
j:O?
):Argument__DARKLUA_TYPE_i<O>
return{
name=g,
description=h,
type=e,
optional=false,
suggestions=i,
options=j,
}
end

return(create::any)::ArgumentFn__DARKLUA_TYPE_n<T,O>
end


local function register_type<T,O>(
e:string,
g:{
transform:(text:string,executor:Player,arg:Argument__DARKLUA_TYPE_i<O>)->Result__DARKLUA_TYPE_u<T>,
suggestions:((
text:string,
executor:Player,
arg:Argument__DARKLUA_TYPE_i<O>,
context:SuggestionContext__DARKLUA_TYPE_j
)->SuggestionList__DARKLUA_TYPE_h)?,
check:((text:string,executor:Player,arg:Argument__DARKLUA_TYPE_i<O>)->string?)?,
}
):ArgumentFn__DARKLUA_TYPE_n<T,O>
assert(d[e]==nil,`Argument type '{e}' is already registered.`)

d[e]={
kind="single",
transform=g.transform,
suggestions=g.suggestions,
check=g.check,
}::any

return declarator(e)
end

local function register_list_type<T,O>(
e:string,
g:{
transform:(text:{string},executor:Player,arg:Argument__DARKLUA_TYPE_i<O>)->Result__DARKLUA_TYPE_u<T>,
suggestions:((
text:string,
executor:Player,
arg:Argument__DARKLUA_TYPE_i<O>,
context:SuggestionContext__DARKLUA_TYPE_j
)->SuggestionList__DARKLUA_TYPE_h)?,
check:((text:{string},executor:Player,arg:Argument__DARKLUA_TYPE_i<O>)->string?)?,
}
):ArgumentFn__DARKLUA_TYPE_n<T,O>
assert(d[e]==nil,`Argument type '{e}' is already registered.`)

d[e]={
kind="list",
transform=g.transform,
suggestions=g.suggestions,
check=g.check,
}::any

return declarator(e)
end

local function enum(e:{string})
local g=function(g:string):Result__DARKLUA_TYPE_u<string>
if not table.find(e,g)then
return c.error(`'{g}' is not a valid option`)
end
return c.success(g)
end

local h=function()
return e
end

return{
transform=g,
suggestions=h,
}
end




local function num_args<T>(e:T,g:number):{T}
local h=table.clone(e::Argument__DARKLUA_TYPE_i)
h.num_args=g
return h::{T}
end

local function rest<T>(e:T):{T}
local g=table.clone(e::Argument__DARKLUA_TYPE_i)
g.num_args="rest"
return g::{T}
end

local function optional<T>(e:T):T|nil
local g=table.clone(e::Argument__DARKLUA_TYPE_i)
g.optional=true
return g
end






local function assign(e:{Argument__DARKLUA_TYPE_i},g:number):({ArgumentRange__DARKLUA_TYPE_w},number)
local h:{ArgumentRange__DARKLUA_TYPE_w}={}

local i=1
for j,k in e do
local l=k.num_args or 1
local m=math.min(if l=="rest"then g else i+l-1,g)

h[j]={first=i,last=m}
i=math.max(i,m+1)
end

return h,i
end



local function value_of(e:Player,g:Argument__DARKLUA_TYPE_i,h:string,i:boolean):Result__DARKLUA_TYPE_u<unknown>
local j=d[g.type]
assert(j,`Argument type '{g.type}' is not registered`)

local k={}
for l,m in b(h,j.kind=="single"and" "or",").tokens do
table.insert(k,m.text)
end


local l:any=if j.kind=="single"then k[1]or""else k
local m:any=j
local n:((any,Player,Argument__DARKLUA_TYPE_i)->string?)?=if i then m.check else nil
if n then
local o=n(l,e,g)
return if o then c.error(o)else c.success(nil)
end

return m.transform(l,e,g)
end

local function transform_value(e:Player,g:Argument__DARKLUA_TYPE_i,h:string):Result__DARKLUA_TYPE_u<unknown>
return value_of(e,g,h,false)
end

local function check_value(e:Player,g:Argument__DARKLUA_TYPE_i,h:string):Result__DARKLUA_TYPE_u<unknown>
return value_of(e,g,h,true)
end

local function run(
e:Player,
g:{string},
h:{Argument__DARKLUA_TYPE_i},
i:boolean
):Result__DARKLUA_TYPE_u<{unknown}>
local j:{unknown}={}
local k,l=assign(h,#g)

for m,n in h do
local o=n.num_args or 1
local p=k[m]
local q=p.last-p.first+1

if q<=0 then
if n.optional then
continue
end

return c.error(`Missing required argument: {n.name}`)
end

local r:{unknown}={}
for s=p.first,p.last do
local t=value_of(e,n,g[s],i)
if not t.success then
local u=if q>1 then` #{s-p.first+1}`else""
return c.error(`Invalid value{u} for '{n.name}': {t.error}`)
end
r[s-p.first+1]=t.value
end

if type(o)=="number"and q~=o then
return c.error(`Expected {o} {o==1 and"value"or"values"} for '{n.name}', got {q}`)
end

if n.num_args==nil then
j[m]=r[1]
else
j[m]=r
end
end

if l<=#g then
local m=l-1
if m==0 then
return c.error(`Expected no arguments, got {#g}`)
end

return c.error(`Expected at most {m} {m==1 and"argument"or"arguments"}, got {#g}`)
end

return c.success(j)
end

local function transform(e:Player,g:{string},h:{Argument__DARKLUA_TYPE_i}):Result__DARKLUA_TYPE_u<{unknown}>
return run(e,g,h,false)
end


local function check(e:Player,g:{string},h:{Argument__DARKLUA_TYPE_i}):Result__DARKLUA_TYPE_u<{unknown}>
return run(e,g,h,true)
end

return{
register_type=register_type,
register_list_type=register_list_type,
enum=enum,
optional=optional,
num_args=num_args,
rest=rest,
assign=assign,
transform_value=transform_value,
check_value=check_value,
transform=transform,
check=check,
types=d,
}end function a.d():typeof(__modImpl())local b=a.cache.d if not b then b={c=__modImpl()}a.cache.d=b end return b.c end end do local function __modImpl()





local function finite(b:string):number?
local c=tonumber(b)
if c==nil or c~=c or c==math.huge or c==-math.huge then
return nil
end
return c
end

return finite end function a.e():typeof(__modImpl())local b=a.cache.e if not b then b={c=__modImpl()}a.cache.e=b end return b.c end end do local function __modImpl()


local b=a.d()
local c=a.e()
local d=a.c()a.b()


local e=b.register_type

local g={
"White",
"Grey",
"Light yellow",
"Brick yellow",
"Light green (Mint)",
"Light reddish violet",
"Pastel Blue",
"Light orange brown",
"Nougat",
"Bright red",
"Med. reddish violet",
"Bright blue",
"Bright yellow",
"Earth orange",
"Black",
"Dark grey",
"Dark green",
"Medium green",
"Lig. Yellowich orange",
"Bright green",
"Dark orange",
"Light bluish violet",
"Transparent",
"Tr. Red",
"Tr. Lg blue",
"Tr. Blue",
"Tr. Yellow",
"Light blue",
"Tr. Flu. Reddish orange",
"Tr. Green",
"Tr. Flu. Green",
"Phosph. White",
"Light red",
"Medium red",
"Medium blue",
"Light grey",
"Bright violet",
"Br. yellowish orange",
"Bright orange",
"Bright bluish green",
"Earth yellow",
"Bright bluish violet",
"Tr. Brown",
"Medium bluish violet",
"Tr. Medi. reddish violet",
"Med. yellowish green",
"Med. bluish green",
"Light bluish green",
"Br. yellowish green",
"Lig. yellowish green",
"Med. yellowish orange",
"Br. reddish orange",
"Bright reddish violet",
"Light orange",
"Tr. Bright bluish violet",
"Gold",
"Dark nougat",
"Silver",
"Neon orange",
"Neon green",
"Sand blue",
"Sand violet",
"Medium orange",
"Sand yellow",
"Earth blue",
"Earth green",
"Tr. Flu. Blue",
"Sand blue metallic",
"Sand violet metallic",
"Sand yellow metallic",
"Dark grey metallic",
"Black metallic",
"Light grey metallic",
"Sand green",
"Sand red",
"Dark red",
"Tr. Flu. Yellow",
"Tr. Flu. Red",
"Gun metallic",
"Red flip/flop",
"Yellow flip/flop",
"Silver flip/flop",
"Curry",
"Fire Yellow",
"Flame yellowish orange",
"Reddish brown",
"Flame reddish orange",
"Medium stone grey",
"Royal blue",
"Dark Royal blue",
"Bright reddish lilac",
"Dark stone grey",
"Lemon metalic",
"Light stone grey",
"Dark Curry",
"Faded green",
"Turquoise",
"Light Royal blue",
"Medium Royal blue",
"Rust",
"Brown",
"Reddish lilac",
"Lilac",
"Light lilac",
"Bright purple",
"Light purple",
"Light pink",
"Light brick yellow",
"Warm yellowish orange",
"Cool yellow",
"Dove blue",
"Medium lilac",
"Slime green",
"Smoky grey",
"Dark blue",
"Parsley green",
"Steel blue",
"Storm blue",
"Lapis",
"Dark indigo",
"Sea green",
"Shamrock",
"Fossil",
"Mulberry",
"Forest green",
"Cadet blue",
"Electric blue",
"Eggplant",
"Moss",
"Artichoke",
"Sage green",
"Ghost grey",
"Lilac",
"Plum",
"Olivine",
"Laurel green",
"Quill grey",
"Crimson",
"Mint",
"Baby blue",
"Carnation pink",
"Persimmon",
"Maroon",
"Gold",
"Daisy orange",
"Pearl",
"Fog",
"Salmon",
"Terra Cotta",
"Cocoa",
"Wheat",
"Buttermilk",
"Mauve",
"Sunrise",
"Tawny",
"Rust",
"Cashmere",
"Khaki",
"Lily white",
"Seashell",
"Burgundy",
"Cork",
"Burlap",
"Beige",
"Oyster",
"Pine Cone",
"Fawn brown",
"Hurricane grey",
"Cloudy grey",
"Linen",
"Copper",
"Dirt brown",
"Bronze",
"Flint",
"Dark taupe",
"Burnt Sienna",
"Institutional white",
"Mid gray",
"Really black",
"Really red",
"Deep orange",
"Alder",
"Dusty Rose",
"Olive",
"New Yeller",
"Really blue",
"Navy blue",
"Deep blue",
"Cyan",
"CGA brown",
"Magenta",
"Pink",
"Deep orange",
"Teal",
"Toothpaste",
"Lime green",
"Camo",
"Grime",
"Lavender",
"Pastel light blue",
"Pastel orange",
"Pastel violet",
"Pastel blue-green",
"Pastel green",
"Pastel yellow",
"Pastel brown",
"Royal purple",
"Hot pink",
}

local h={}
for i,j in ipairs(g)do
h[j:lower()]=j
end

local i=e("brick_color",{
transform=function(i:string):Result__DARKLUA_TYPE_u<BrickColor>
local j=h[i:lower()]
if not j then
return d.error(`BrickColor '{i}' not found.`)
end
return d.success(BrickColor.new(j::any))
end,
suggestions=function(i:string,j:Player):{string}
return g
end,
})

local j="^#?%x%x%x%x%x%x$"
local k=e("hex_color",{
transform=function(k:string):Result__DARKLUA_TYPE_u<Color3>
if not k:match(j)then
return d.error(`Invalid hex code: {k}`)
end
return d.success(Color3.fromHex(k))
end,
})

local l=b.register_list_type("rgb_color",{
transform=function(l:{string},m:Player):Result__DARKLUA_TYPE_u<Color3>
if#l~=3 then
return d.error"RGB color must have exactly 3 components."
end

local n=c(l[1])
local o=c(l[2])
local p=c(l[3])

if not n or not o or not p then
return d.error"All RGB components must be valid numbers."
end

if n<0 or n>255 or o<0 or o>255 or p<0 or p>255 then
return d.error"RGB components must be between 0 and 255."
end

return d.success(Color3.fromRGB(n,o,p))
end,
})

return{
brick_color=i,
hex_color=k,
rgb_color=l,
}end function a.f():typeof(__modImpl())local b=a.cache.f if not b then b={c=__modImpl()}a.cache.f=b end return b.c end end do local function __modImpl()a.b()



local function context(b:Player,c:string,d:{string},e:string?):ExecutionContext__DARKLUA_TYPE_o
local g={
executor=b,
command=c,
input=e or(c..(#d>0 and(" "..table.concat(d," "))or"")),
arguments=d,
}::ExecutionContext__DARKLUA_TYPE_o



g.reply=function(h:string)
g.response={
success=true,
message=tostring(h),
timestamp=os.time(),
}
end

g.error=function(h:string)
g.response={
success=false,
message=tostring(h),
timestamp=os.time(),
}
end

return g
end

return context end function a.g():typeof(__modImpl())local b=a.cache.g if not b then b={c=__modImpl()}a.cache.g=b end return b.c end end do local function __modImpl()a.b()



local b={}
local c:{Guard__DARKLUA_TYPE_p}={}

local function register(d:string,e:Guard__DARKLUA_TYPE_p)
assert(b[d]==nil,"Guard with name '"..d.."' already exists.")

b[d]=e
end

local function unregister(d:string)
assert(b[d]~=nil,"Guard with name '"..d.."' is not registered.")

b[d]=nil
end



local function add_global(d:Guard__DARKLUA_TYPE_p):()->()
table.insert(c,d)

local e=false
return function()
if e then
return
end
e=true

local g=table.find(c,d)
if g then
table.remove(c,g)
end
end
end

return{
register=register,
unregister=unregister,
add_global=add_global,
guards=b,
global_guards=c,
}end function a.h():typeof(__modImpl())local b=a.cache.h if not b then b={c=__modImpl()}a.cache.h=b end return b.c end end do local function __modImpl()

























local function default_logger(b:LogLevel__DARKLUA_TYPE_x,c:string,d:LogInfo__DARKLUA_TYPE_y)
if d.traceback then
warn(`{c}\n{d.traceback}`)
else
warn(c)
end
end

local b:Logger__DARKLUA_TYPE_z=default_logger

local function set_logger(c:Logger__DARKLUA_TYPE_z?)
b=c or default_logger
end

local function log(c:LogLevel__DARKLUA_TYPE_x,d:string,e:LogInfo__DARKLUA_TYPE_y?)
local g:LogInfo__DARKLUA_TYPE_y=e or{}



local h,i=pcall(b,c,d,g)
if not h then
default_logger("warn",`Logger failed: {i}`,{})
default_logger(c,d,g)
end
end



local function capture(c:unknown):CaughtError__DARKLUA_TYPE_A
local d=string.gsub(debug.traceback(nil,2),"\n$","")

return{
message=tostring(c),
traceback=d,
}
end

return{
set_logger=set_logger,
warn=function(c:string,d:LogInfo__DARKLUA_TYPE_y?)
log("warn",c,d)
end,
error=function(c:string,d:LogInfo__DARKLUA_TYPE_y?)
log("error",c,d)
end,
capture=capture,
}end function a.i():typeof(__modImpl())local b=a.cache.i if not b then b={c=__modImpl()}a.cache.i=b end return b.c end end do local function __modImpl()

local b=a.a()a.b()



























local function resolve(c:CommandMap__DARKLUA_TYPE_v,d:string,e:{[string]:string}?):Resolution__DARKLUA_TYPE_B
local g=e
if g==nil then
local h={}
for i in c do
h[i:lower()]=i
end
g=h
end

local h=b(d," ")
local i=h.tokens

local j:string?
local k=0

local l={}
for m,n in i do
if n.quoted then
break
end

table.insert(l,n.text)

local o=(g::{[string]:string})[table.concat(l," "):lower()]
if o~=nil and c[o]then
j=o
k=m
end
end

local m={}
for n=k+1,#i do
local o=i[n]
table.insert(m,d:sub(o.span.x,o.span.y))
end

return{
name=j,
name_end=k,
args=m,
tokens=i,
unclosed_quote=h.unclosed_quote,
}
end

return resolve end function a.j():typeof(__modImpl())local b=a.cache.j if not b then b={c=__modImpl()}a.cache.j=b end return b.c end end do local function __modImpl()

local b=a.d()
local c=a.g()
local d=a.h()
local e=a.i()
local g=a.j()a.b()


local h:CommandMap__DARKLUA_TYPE_v={}

local i:{[string]:string}={}



local j:{RegisterCallback__DARKLUA_TYPE_C}={}
local k:{RegisterCallback__DARKLUA_TYPE_C}={}
local l:{(ctx:ExecutionContext__DARKLUA_TYPE_o)->()}={}
local m:{(ctx:ExecutionContext__DARKLUA_TYPE_o,reason:FailReason__DARKLUA_TYPE_q)->()}={}

local function notify(n:string,o:{(...any)->()},p:ExecutionContext__DARKLUA_TYPE_o,...:any)
for q,r in table.clone(o)do
local s,t=xpcall(r::any,e.capture,p,...)
if not s then
local u:CaughtError__DARKLUA_TYPE_A=t
e.error(`{n} listener failed for '{p.input}': {u.message}`,{
executor=p.executor,
command=p.command,
input=p.input,
traceback=u.traceback,
})
end
end
end

local function fail(n:ExecutionContext__DARKLUA_TYPE_o,o:FailReason__DARKLUA_TYPE_q):ExecutionContext__DARKLUA_TYPE_o
notify("on_command_fail",m::any,n,o)
return n
end

local function call_guard(n:ExecutionContext__DARKLUA_TYPE_o,o:string,p:(ctx:ExecutionContext__DARKLUA_TYPE_o)->boolean)
local q,r=xpcall(p::any,e.capture,n)
if not q then
local s:CaughtError__DARKLUA_TYPE_A=r
e.error(`Guard execution failed for '{o}': {s.message}`,{
executor=n.executor,
command=n.command,
input=n.input,
guard=o,
traceback=s.traceback,
})
n.error"Failed to execute command."
return false
end

if r==true then
return true
end

if r~=false then
e.warn(`Guard '{o}' returned {typeof(r)} instead of a boolean. Did you forget to return true?`,{
executor=n.executor,
command=n.command,
input=n.input,
guard=o,
})
end

if not n.response then
n.error"You cannot execute this command."
end

return false
end



local function check_access(
n:Player,
o:string,
p:Command__DARKLUA_TYPE_c<unknown>?
):(FailReason__DARKLUA_TYPE_q?,string?)
if p==nil or h[o]~=p then
return"unknown","Unknown command"
end

return nil,nil
end



local function execute(n:Player,o:string,p:{string}?,q:string?):ExecutionContext__DARKLUA_TYPE_o
local r=p or{}
local s=h[o]
local t,u=check_access(n,o,s)
if t then
local v=c(n,o,r,q)
v.error(u::string)
return fail(v,t)
end

if not s.callback then
local v=c(n,o,r,q)
v.error(
`Command '{o}' has no callback. In the client-only build, commands must be registered locally with a callback.`
)
return fail(v,"callback")
end

local v=c(n,o,r,q)



for w,x in table.clone(d.global_guards)do
if not call_guard(v,`global guard #{w}`,x)then
return fail(v,"guard")
end
end

if s.guards then
for w,x in s.guards do
if type(x)~="string"then
if not call_guard(v,`guard #{w}`,x::Guard__DARKLUA_TYPE_p)then
return fail(v,"guard")
end
continue
end



local y=d.guards[x]
if not y then
e.warn(`Guard '{x}' used by command '{o}' is not registered.`,{
executor=n,
command=o,
input=v.input,
guard=x,
})
v.error"Failed to execute command."
return fail(v,"guard")
end

if not call_guard(v,x,y)then
return fail(v,"guard")
end
end
end



local w:{Argument__DARKLUA_TYPE_i}=if s.arguments
then{s.arguments()}::{Argument__DARKLUA_TYPE_i}
else{}



local x,y=xpcall(b.transform::any,e.capture,n,r,w)
if not x then
local z:CaughtError__DARKLUA_TYPE_A=y
e.error(`Failed to transform arguments for '{v.input}': {z.message}`,{
executor=n,
command=o,
input=v.input,
traceback=z.traceback,
})
v.error"Failed to execute command."
return fail(v,"arguments")
end

if not y.success then
v.error(y.error)
return fail(v,"arguments")
end



t,u=check_access(n,o,s)
if t then
v.error(u::string)
return fail(v,t)
end



local z,A=xpcall(s.callback::any,e.capture,v,unpack(y.value,1,#w))
if not z then
local B:CaughtError__DARKLUA_TYPE_A=A
e.error(`Failed to execute '{v.input}': {B.message}`,{
executor=n,
command=o,
input=v.input,
traceback=B.traceback,
})
v.error"Failed to execute command."
return fail(v,"callback")
end

if type(A)=="string"then
v.reply(A)
end

notify("on_command_execute",l::any,v)
return v
end

local function execute_text(n:Player,o:string):ExecutionContext__DARKLUA_TYPE_o
local p=g(h,o,i)
if p.name==nil then
local q=c(n,"",p.args,o)
q.error"Unknown command"
return fail(q,"unknown")
end

return execute(n,p.name,p.args,o)
end

local function check_arity(n:string,o:(...any)->any,p:number,q:number)
local r,s=debug.info(o,"a")

if s or r==0 then
return
end

local t=(r::number)-q
if t~=p then
e.warn(
`Command '{n}' declares {p} {p==1 and"argument"or"arguments"} but its callback takes {t}.`,
{command=n}
)
end
end

local function validate_command(n:string,o:Command__DARKLUA_TYPE_c<unknown>)
local p:{Argument__DARKLUA_TYPE_i}=o.arguments and{o.arguments()}::{Argument__DARKLUA_TYPE_i}or{}

if o.guards then
for q,r in o.guards do
if type(r)=="string"then
assert(d.guards[r],`Guard '{r}' used by command '{n}' is not registered.`)
end
end
end

local q=false
for r,s in p do
assert(b.types[s.type],`Argument type '{s.type}' for argument '{s.name}' is not registered.`)

if s.optional then
q=true
elseif q then
error(`Required argument '{s.name}' cannot follow an optional argument.`)
end

local t=s.num_args
if t=="rest"then
if r~=#p then
error(`Argument '{s.name}' is declared as 'rest' but is not the last argument.`)
end
elseif t~=nil and(type(t)~="number"or t<1 or t%1~=0)then
error(`Argument '{s.name}' has an invalid num_args: {t}. Expected a whole number of at least 1.`)
end
end

if o.callback then
check_arity(n,o.callback::any,#p,1)
end
end

local function register<T...>(n:string|{string},o:Command__DARKLUA_TYPE_c<T...>)
local p:{string}=typeof(n)=="string"and{n}or(n::{string})

validate_command(p[1],o::Command__DARKLUA_TYPE_c<unknown>)



local q:{[string]:string}={}
for r,s in p do
assert(h[s]==nil,"Command with name '"..s.."' is already registered.")

local t=s:lower()
local u=i[t]or q[t]
if u~=nil then
error(`Command name '{s}' conflicts with '{u}', since command names ignore case.`)
end
q[t]=s
end

for r,s in p do
h[s]=o::any
i[s:lower()]=s
end


for r,s in p do
for t,u in table.clone(j)do
u(s,o::Command__DARKLUA_TYPE_c<unknown>)
end
end
end

local function command<T...>(n:string|{string},o:CommandDefinition__DARKLUA_TYPE_d<T...>):CommandBuilder__DARKLUA_TYPE_e<T...>
return{
callback=function(p,q)
local r=table.clone(o)::any
r.callback=q
register(n,r::Command__DARKLUA_TYPE_c<T...>)
end,
}
end

local function unregister(n:string)
assert(h[n]~=nil,"Command with name '"..n.."' is not registered.")

local o=h[n]


local p:{string}={}
for q,r in h do
if o==r then
table.insert(p,q)
end
end
table.sort(p)

for q,r in p do
h[r]=nil
i[r:lower()]=nil
end

for q,r in p do
for s,t in table.clone(k)do
t(r,o::Command__DARKLUA_TYPE_c<unknown>)
end
end
end

local function on_register(n:RegisterCallback__DARKLUA_TYPE_C)
table.insert(j,n)

return function()
local o=table.find(j,n)
if o then
table.remove(j,o)
end
end
end

local function on_unregister(n:RegisterCallback__DARKLUA_TYPE_C)
table.insert(k,n)

return function()
local o=table.find(k,n)
if o then
table.remove(k,o)
end
end
end

local function on_execute(n:(ctx:ExecutionContext__DARKLUA_TYPE_o)->())
table.insert(l,n)

return function()
local o=table.find(l,n)
if o then
table.remove(l,o)
end
end
end

local function on_fail(n:(ctx:ExecutionContext__DARKLUA_TYPE_o,reason:FailReason__DARKLUA_TYPE_q)->())
table.insert(m,n)

return function()
local o=table.find(m,n)
if o then
table.remove(m,o)
end
end
end

return{
execute=execute,
execute_text=execute_text,
register=register,
command=command,
unregister=unregister,
on_register=on_register,
on_unregister=on_unregister,
on_execute=on_execute,
on_fail=on_fail,
commands=h,
by_lower=i,
check_arity=check_arity,
}end function a.k():typeof(__modImpl())local b=a.cache.k if not b then b={c=__modImpl()}a.cache.k=b end return b.c end end do local function __modImpl()

local b=a.d()
local c=a.c()a.b()

local d=86400
local e=365.25
local g={}

local function unit(h:number,i:{string})
for j,k in i do
g[k]=h
end
end

unit(1,{"s","sec","second","seconds"})
unit(60,{"m","min","minute","minutes"})
unit(3600,{"h","hr","hour","hours"})
unit(d,{"d","day","days"})
unit(d*7,{"w","wk","week","weeks"})
unit(d*(e/12),{"mo","month","months"})
unit(d*e,{"y","yr","year","years"})

local h=b.register_type("duration",{
transform=function(h:string):Result__DARKLUA_TYPE_u<number>
if h=="0"then
return c.success(0)
end

local i=0
local j=h:find"[^%s,]"
while j do local
k, l, m, n=h:find("^(%d*%.?%d+)%s*(%a+)",j)
if not l then
return c.error(`Invalid duration format: {h}`)
end

local o=n and g[n:lower()]
if not o then
return c.error(`Invalid duration unit: {n}`)
end
i+=(tonumber(m)::number)*o
j=h:find("[^%s,]",l+1)
end

if i==0 then
return c.error(`Invalid duration format: {h}`)
end


if i==math.huge then
return c.error(`Duration is too long: {h}`)
end

return c.success(i)
end,
suggestions=function(h:string,i:Player):{string}
return{}
end,
})

return h end function a.l():typeof(__modImpl())local b=a.cache.l if not b then b={c=__modImpl()}a.cache.l=b end return b.c end end do local function __modImpl()









local b:Services__DARKLUA_TYPE_D={}::any

if game then
b.Players=game:GetService"Players"
b.RunService=game:GetService"RunService"
b.Teams=game:GetService"Teams"
end

return b end function a.m():typeof(__modImpl())local b=a.cache.m if not b then b={c=__modImpl()}a.cache.m=b end return b.c end end do local function __modImpl()

local b=a.d()
local c=a.c()
local d=a.m()a.b()


local e=b.register_type


local g=5



local function exact_name(h:Player,i:string):boolean
return h.Name:lower()==i
end



local h:{Tier__DARKLUA_TYPE_E}={exact_name}




local i:{Tier__DARKLUA_TYPE_E}={
exact_name,
function(i,j)
return i.DisplayName:lower()==j
end,
function(i,j)
return i.Name:lower():sub(1,#j)==j
end,
function(i,j)
return i.DisplayName:lower():sub(1,#j)==j
end,
}

local function not_found(j:string):Err__DARKLUA_TYPE_t
return c.error(`Player '{j}' not found.`)
end

local function ambiguous(j:string,k:{Player}):Err__DARKLUA_TYPE_t
local l={}
for m,n in k do
table.insert(l,n.Name)
end
table.sort(l)

local m=table.concat(l,", ",1,math.min(#l,g))
if#l>g then
m..=` and {#l-g} more`
end

return c.error(`'{j}' matches more than one player: {m}.`)
end

local function random_player():Result__DARKLUA_TYPE_u<Player>
local j=d.Players:GetPlayers()
if#j==0 then
return c.error"There are no players to choose from."
end
return c.success(j[math.random(1,#j)])
end

local j:((player:Player)->boolean)?

local function set_skid_filter(k:((player:Player)->boolean)?)
j=k
end

local k:{[string]:boolean}={
["@team"]=true,
["@nonteam"]=true,
["@friends"]=true,
["@nonfriends"]=true,
["@skids"]=true,
["@nonskids"]=true,
}

local function filter_players(l:(player:Player)->boolean,m:boolean):{Player}
local n={}
for o,p in d.Players:GetPlayers()do
if l(p)~=m then
table.insert(n,p)
end
end
return n
end



local function operator_matches(l:string,m:Player):{Player}?
local n=false
local o=l
if o:sub(1,4)=="@non"then
n=true
o="@"..o:sub(5)
end

if o=="@team"then
local p=m.Team
return filter_players(function(q)
return p~=nil and q.Team==p
end,n)
elseif o=="@friends"then
return filter_players(function(p)
return typeof(m.IsFriendsWith)=="function"and m:IsFriendsWith(p.UserId)
end,n)
elseif o=="@skids"then
if j==nil then
return nil
end
local p=j::(Player)->boolean
return filter_players(p,n)
end
return nil
end

local function match(l:string,m:{Tier__DARKLUA_TYPE_E}):{Player}
local n=d.Players:GetPlayers()
for o,p in m do
local q={}
for r,s in n do
if p(s,l)then
table.insert(q,s)
end
end

if#q>0 then
return q
end
end
return{}
end












local function options_of<O>(l:Argument__DARKLUA_TYPE_i<O>?):O?
return if l then l.options else nil
end

local function not_allowed(l:string):Err__DARKLUA_TYPE_t
return c.error(`'{l}' can't be used here.`)
end

local function find_player(l:string,m:Player,n:{Tier__DARKLUA_TYPE_E},o:boolean):Result__DARKLUA_TYPE_u<Player>
local p=l:lower()
if p=="@me"or p=="."then
return c.success(m)
end

if p=="@random"or p=="?"then
return if o then random_player()else not_allowed(l)
end

if k[p]then
local q=operator_matches(p,m)
if q==nil then
return c.error(`'{l}' is not available: no skid filter is configured.`)
end
if#q==1 then
return c.success(q[1])
elseif#q>1 then
return ambiguous(l,q)
end
return not_found(l)
end


if p==""then
return not_found(l)
end

local q=match(p,n)
if#q==1 then
return c.success(q[1])
elseif#q>1 then
return ambiguous(l,q)
end


if n~=i then
local r=match(p,i)
if#r==1 then
return c.error(`Player '{l}' not found. Did you mean {r[1].Name}?`)
end
end

return not_found(l)
end

local l:SuggestionData__DARKLUA_TYPE_f={text="@me",description="Yourself"}
local m:SuggestionData__DARKLUA_TYPE_f={text="@random",description="A random player"}
local n:SuggestionData__DARKLUA_TYPE_f={text="@all",description="Every player"}
local o:SuggestionData__DARKLUA_TYPE_f={text="@others",description="Every player except you"}
local p:SuggestionData__DARKLUA_TYPE_f={text="@team",description="Everyone on your team"}
local q:SuggestionData__DARKLUA_TYPE_f={text="@nonteam",description="Everyone not on your team"}
local r:SuggestionData__DARKLUA_TYPE_f={text="@friends",description="Your online friends"}
local s:SuggestionData__DARKLUA_TYPE_f={text="@nonfriends",description="Online players who are not your friends"}
local t:SuggestionData__DARKLUA_TYPE_f={text="@skids",description="Players on the skid list"}
local u:SuggestionData__DARKLUA_TYPE_f={text="@nonskids",description="Online players not on the skid list"}


local function player_suggestions(v:boolean,w:boolean):{Suggestion__DARKLUA_TYPE_g}
local x:{Suggestion__DARKLUA_TYPE_g}={l}
if v then
table.insert(x,m)
end
table.insert(x,p)
table.insert(x,r)
table.insert(x,t)
if w then
table.insert(x,n)
table.insert(x,o)
table.insert(x,q)
table.insert(x,s)
table.insert(x,u)
end

for y,z in d.Players:GetPlayers()do
if z.DisplayName==z.Name then
table.insert(x,z.Name)
else
table.insert(x,{
text=z.Name,
description=z.DisplayName,
aliases={z.DisplayName},
})
end
end
return x
end

local function register_types(v:string,w:string,x:{Tier__DARKLUA_TYPE_E})
local y=e(v,{
transform=function(y:string,z:Player,A:Argument__DARKLUA_TYPE_i<PlayerOptions__DARKLUA_TYPE_F>):Result__DARKLUA_TYPE_u<Player>
local B:PlayerOptions__DARKLUA_TYPE_F=options_of(A)or{}
return find_player(y,z,x,B.random~=false)
end,
suggestions=function(y:string,z:Player,A:Argument__DARKLUA_TYPE_i<PlayerOptions__DARKLUA_TYPE_F>)
local B:PlayerOptions__DARKLUA_TYPE_F=options_of(A)or{}
return player_suggestions(B.random~=false,false)
end,
})

local z=b.register_list_type(w,{
transform=function(
z:{string},
A:Player,
B:Argument__DARKLUA_TYPE_i<PlayersOptions__DARKLUA_TYPE_G>
):Result__DARKLUA_TYPE_u<{Player}>
local C:PlayersOptions__DARKLUA_TYPE_G=options_of(B)or{}
local D=C.all~=false

local E={}
for F,G in z do
local H=G:lower()
if H=="@all"or H=="@others"then
if not D then
return not_allowed(G)
end

if H=="@all"then
return c.success(d.Players:GetPlayers())
end

for I,J in d.Players:GetPlayers()do
if J~=A then
E[J]=true
end
end
continue
end

if k[H]then
local I=operator_matches(H,A)
if I==nil then
return c.error(`'{G}' is not available: no skid filter is configured.`)
end
for J,K in I do
E[K]=true
end
continue
end

local I=find_player(G,A,x,C.random~=false)
if not I.success then
return I
end
E[I.value]=true
end

local F={}
for G,H in E do
table.insert(F,G)
end
return c.success(F)
end,
suggestions=function(z:string,A:Player,B:Argument__DARKLUA_TYPE_i<PlayersOptions__DARKLUA_TYPE_G>)
local C:PlayersOptions__DARKLUA_TYPE_G=options_of(B)or{}
return player_suggestions(C.random~=false,C.all~=false)
end,
})

return y,z
end

local v,w=register_types("player","players",h)
local x,y=register_types("fuzzy_player","fuzzy_players",i)

return{
player=v,
players=w,
fuzzy_player=x,
fuzzy_players=y,
suggestions=player_suggestions,
set_skid_filter=set_skid_filter,
}end function a.n():typeof(__modImpl())local b=a.cache.n if not b then b={c=__modImpl()}a.cache.n=b end return b.c end end do local function __modImpl()

local b=a.d()
local c=a.e()
local d=a.c()a.b()


local e=b.register_type

local g=e("string",{
transform=function(g:string):Result__DARKLUA_TYPE_u<string>
return d.success(g)
end,
})

local h=e("number",{
transform=function(h:string):Result__DARKLUA_TYPE_u<number>
local i=h:lower()
if i=="inf"or i=="infinity"or i=="+inf"or i=="+infinity"then
return d.success(math.huge)
elseif i=="-inf"or i=="-infinity"then
return d.success(-math.huge)
elseif i=="nan"then
return d.success(0/0)
end

local j=c(h)
if j==nil then
return d.error(`'{h}' is not a number`)
end
return d.success(j)
end,
suggestions=function(h:string,i:Player):{string}
return{"inf","-inf","infinity","-infinity","nan"}
end,
})

local i=e("integer",{
transform=function(i:string):Result__DARKLUA_TYPE_u<number>
local j=c(i)
if j==nil or math.floor(j)~=j then
return d.error(`'{i}' is not an integer`)
end
return d.success(j)
end,
})

local j={
["true"]=true,
["false"]=false,
yes=true,
ye=true,
on=true,
no=false,
y=true,
off=false,
n=false,
}

local k=e("boolean",{
transform=function(k:string):Result__DARKLUA_TYPE_u<boolean>
local l=j[k:lower()]
if l==nil then
return d.error(`'{k}' is not a boolean`)
end
return d.success(l)
end,
suggestions=function(k:string,l:Player):{string}
return{"true","false","on","off"}
end,
})

return{
string=g,
number=h,
integer=i,
boolean=k,
}end function a.o():typeof(__modImpl())local b=a.cache.o if not b then b={c=__modImpl()}a.cache.o=b end return b.c end end do local function __modImpl()

local b=a.d()
local c=a.c()
local d=a.m()a.b()


local e=b.register_type("team",{
transform=function(e:string,g:Player):Result__DARKLUA_TYPE_u<Team>
local h=d.Teams:FindFirstChild(e)
if h==nil or h.ClassName~="Team"then
return c.error(`Team '{e}' not found.`)
end
return c.success(h::Team)
end,
suggestions=function(e:string,g:Player):{string}
local h:{string}={}
for i,j in pairs(d.Teams:GetChildren())do
if j.ClassName~="Team"then
continue
end
table.insert(h,j.Name)
end
return h
end,
})

return e end function a.p():typeof(__modImpl())local b=a.cache.p if not b then b={c=__modImpl()}a.cache.p=b end return b.c end end do local function __modImpl()

local b=a.d()
local c=a.n()
local d=a.c()
local e=a.m()a.b()








local function from_player(g:Player):UserInfo__DARKLUA_TYPE_H
return{id=g.UserId,name=g.Name,player=g}
end

local function is_me(g:string):boolean
local h=g:lower()
return h=="@me"or h=="."
end


local function parse_id(g:string):number?
local h=g:match"^#(%d+)$"
local i=if h then tonumber(h)else nil
return if i and i>0 then i else nil
end

local function is_username(g:string):boolean
return#g>=3 and#g<=20 and g:match"^[%w_]+$"~=nil
end


local function check(g:string):string?
if is_me(g)or parse_id(g)or is_username(g)then
return nil
end
return`'{g}' is not a valid username or #id.`
end

local function by_id(g:number):Result__DARKLUA_TYPE_u<UserInfo__DARKLUA_TYPE_H>
local h=e.Players:GetPlayerByUserId(g)
if h then
return d.success(from_player(h))
end

local i,j=pcall(e.Players.GetNameFromUserIdAsync,e.Players,g)
if not i then
return d.error(`User #{g} not found.`)
end
local k:UserInfo__DARKLUA_TYPE_H={id=g,name=j}
return d.success(k)
end



local function find_user(g:string,h:Player):Result__DARKLUA_TYPE_u<UserInfo__DARKLUA_TYPE_H>
local i=check(g)
if i then
return d.error(i)
end

if is_me(g)then
return d.success(from_player(h))
end

local j=parse_id(g)
if j then
return by_id(j)
end

local k=g:lower()
for l,m in e.Players:GetPlayers()do
if m.Name:lower()==k then
return d.success(from_player(m))
end
end


local l,m=pcall(e.Players.GetUserIdFromNameAsync,e.Players,g)
if not l then
return d.error(`User '{g}' not found.`)
end

local n=by_id(m)
if n.success then
return n
end

local o:UserInfo__DARKLUA_TYPE_H={id=m,name=g}
return d.success(o)
end

return b.register_type("user",{
transform=function(g:string,h:Player):Result__DARKLUA_TYPE_u<UserInfo__DARKLUA_TYPE_H>
return find_user(g,h)
end,
check=check,
suggestions=function()
return c.suggestions(false,false)
end,
})end function a.q():typeof(__modImpl())local b=a.cache.q if not b then b={c=__modImpl()}a.cache.q=b end return b.c end end do local function __modImpl()

local b=a.d()
local c=a.e()
local d=a.c()a.b()


local e=b.register_list_type("vector2",{
transform=function(e:{string},g:Player):Result__DARKLUA_TYPE_u<Vector2>
if#e~=2 then
return d.error"Vector must have 2 components."
end

local h=c(e[1])
local i=c(e[2])

if not h or not i then
return d.error"All vector components must be valid numbers."
end
return d.success(Vector2.new(h,i))
end,
})

local g=b.register_list_type("vector3",{
transform=function(g:{string},h:Player):Result__DARKLUA_TYPE_u<vector>
if#g~=3 then
return d.error"Vector must have 3 components."
end

local i=c(g[1])
local j=c(g[2])
local k=c(g[3])

if not i or not j or not k then
return d.error"All vector components must be valid numbers."
end
return d.success(vector.create(i,j,k))
end,
})

return{
vector2=e,
vector3=g,
}end function a.r():typeof(__modImpl())local b=a.cache.r if not b then b={c=__modImpl()}a.cache.r=b end return b.c end end do local function __modImpl()

local b=a.d()
local c=a.f()
local d=a.k()
local e=a.l()
local g=a.h()
local h=a.i()
local i=a.a()
local j=a.n()
local k=a.o()
local l=a.j()
local m=a.c()
local n=a.p()a.b()

local o=a.q()
local p=a.r()
local q=a.m()

if q.RunService and q.RunService:IsRunning()and q.RunService:IsServer()then
error"Centurion (client-only build) cannot be used on the server. Require it from a LocalScript instead."
end
































return{
register_command=d.register,
command=d.command,
register_guard=g.register,
unregister_guard=g.unregister,
add_global_guard=g.add_global,
register_type=b.register_type,
register_list_type=b.register_list_type,
set_skid_filter=j.set_skid_filter,
unregister_command=d.unregister,

create_enum=b.enum,
optional=b.optional,
num_args=b.num_args,
rest=b.rest,
transform_args=b.transform,
check_args=b.check,
transform_arg=b.transform_value,
check_arg=b.check_value,
assign_args=b.assign,

execute_command=d.execute,
execute_text=function(r:string):ExecutionContext__DARKLUA_TYPE_o
return d.execute_text(q.Players.LocalPlayer,r)
end,
set_logger=h.set_logger,

parse_text=i,
resolve_command=function(r:string):Resolution__DARKLUA_TYPE_B
return l(d.commands,r,d.by_lower)
end,

result={
ok=m.success,
err=m.error,
},

registry={
commands=d.commands,
types=b.types,
guards=g.guards,
global_guards=g.global_guards,
},
args={
string=k.string,
boolean=k.boolean,
number=k.number,
integer=k.integer,
player=j.player,
players=j.players,
fuzzy_player=j.fuzzy_player,
fuzzy_players=j.fuzzy_players,
user=o,
brick_color=c.brick_color,
hex_color=c.hex_color,
rgb_color=c.rgb_color,
team=n,
duration=e,
vector2=p.vector2,
vector3=p.vector3,
},
events={
on_command_register=d.on_register,
on_command_unregister=d.on_unregister,
on_command_execute=d.on_execute,
on_command_fail=d.on_fail,
},
}end function a.s():typeof(__modImpl())local b=a.cache.s if not b then b={c=__modImpl()}a.cache.s=b end return b.c end end do local function __modImpl()








local function locate(b:{read[number]:Token__DARKLUA_TYPE_7},c:number):(number,boolean)
local d=0
for e,g in b do
if c>=g.span.x and c<=g.span.y+1 then
return e,false
end

if g.span.y+1<c then
d=e
end
end

return d+1,true
end

return{
locate=locate,
}end function a.t():typeof(__modImpl())local b=a.cache.t if not b then b={c=__modImpl()}a.cache.t=b end return b.c end end do local function __modImpl()




local function match(b:string,c:string):{vector}
if#b==0 then
return{}
end

local d=b:lower()
local e=c:lower()

local g=string.find(e,d,1,true)
if g then
return{vector.create(g,g+#b-1,0)}
end


local h:{vector}={}
local i=1
for j=1,#d do
local k=string.find(e,d:sub(j,j),i,true)
if not k then

return{}
end

local l=h[#h]
if l and l.y==k-1 then
h[#h]=vector.create(l.x,k,0)
else
table.insert(h,vector.create(k,k,0))
end
i=k+1
end

return h
end

return match end function a.u():typeof(__modImpl())local b=a.cache.u if not b then b={c=__modImpl()}a.cache.u=b end return b.c end end do local function __modImpl()















local b=table.create(0x10000,0)
local c=-math.huge
local d=table.create
local e=bit32.rshift
local g=bit32.lshift
local h=string.split
local i=string.lower
local j=string.find
local k=string.byte
local l=table.sort
local m=math.ceil
local n=bit32.bxor
local o=bit32.band
local p=bit32.bnot
local q=bit32.bor
local r=math.min

local function APPLY_CASE_SENSITIVITY(s:boolean?,t:string,u:string):(string,string)
if s then
return t,u
else
return i(t),i(u)
end
end

local function GET_BYTES(s:string,t:number):{number}
return{k(s,1,t)}
end

local function myers_32(s:string,t:string,u:number,v:number):number
local w=g(1,u-1)
local x=GET_BYTES(s,u)
local y=GET_BYTES(t,v)
local z=u
local A=-1
local B=0


for C,D in x do
b[D]=q(b[D],g(1,C-1))
end

for C,D in y do
local E=b[D]
local F=q(E,B)
local G=q(E,n(o(E,A)+A,A))
local H=q(B,p(q(G,A)))
local I=o(A,G)

if o(H,w)~=0 then
z+=1
end

if o(I,w)~=0 then
z-=1
end

local J=q(g(H,1),1)
A=q(g(I,1),p(q(F,J)))
B=o(J,F)
end


for C,D in x do
b[D]=0
end

return z
end

local function myers_x(s:string,t:string,u:number,v:number):number
local w=m(u/32)
local x=m(v/32)
local y=d(w,-1)
local z=d(w,0)
local A=GET_BYTES(t,u)
local B=GET_BYTES(s,v)
local C=r(32,v)
local D=1

for E=1,x-1 do
local F=E-1
local G=(C+F)*32
local H=F*32
local I=-1
local J=0
D+=1


for K=H+1,G,-H do
local L=B[K]
b[L]=q(b[L],g(1,K-H))
end

for K,L in A do
local M=(K//32)+1
local N=K%32

local O=y[M]
local P=z[M]
local Q=b[L]
local R=o(e(O,N),1)
local S=o(e(P,N),1)
local T=q(Q,J)
local U=q(n(o(q(q(Q,S),I),I)+I,I),Q,S)
local V=q(J,p(q(U,I)))
local W=o(I,U)
if n(e(V,31),R)==1 then
y[M]=n(O,g(1,N))
end
if n(e(W,31),S)==1 then
z[M]=n(P,g(1,N))
end

I=q(q(g(W,1),S),p(q(T,V)))
J=o(q(g(V,1),R),T)
end


for K=H+1,G do
b[B[K] ]=0
end
end

local E=(D-1)*32
local F=r(32,v-E)+E
local G=-1
local H=0


for I=E+1,F,-E do
local J=B[I]
b[J]=q(b[J],g(1,I))
end

local I=v

for J,K in A do
local L=(J//32)+1
local M=J%32

local N=y[L]
local O=z[L]
local P=b[K]
local Q=o(e(N,M),1)
local R=o(e(O,M),1)
local S=q(P,H)
local T=q(n(o(q(q(P,R),G),G)+G,G),P,R)
local U=q(H,p(q(T,G)))
local V=o(G,T)
local W=v-1
I+=o(e(U,W),1)-o(e(V,W),1)

if n(e(U,31),Q)==1 then
y[L]=n(N,g(1,M))
end

if n(e(V,31),R)==1 then
z[L]=n(O,g(1,M))
end

G=q(q(g(V,1),R),p(q(S,U)))
H=o(q(g(U,1),Q),S)
end


for J=E+1,F do
b[B[J] ]=0
end

return I
end









local function score(s:string,t:string,u:boolean?):number
s,t=APPLY_CASE_SENSITIVITY(u,s,t)
local v=#s
local w=#t

if v<w then
v,w=w,v
s,t=t,s
end

if w==0 then
return v
elseif v<=32 then
return myers_32(s,t,v,w)
else
return myers_x(s,t,v,w)
end
end

local s={
score=score,
}









function s.map(t:string,u:{string},v:MapInfo__DARKLUA_TYPE_8?):{string}
local w=v and v.min_score or c
local x=v and v.case_sensitive or false
local y=d(#u)::{{string|number}}

for z,A in u do
local B=(score(t,A,x))

if B>w then
y[z]={B,A}::any
end
end

l(y,function(z,A)
return z[1]<A[1]
end)

for z,A in y do
y[z]=A[2]::any
end

return y::any
end









function s.has_match(t:string,u:string,v:boolean?):boolean
t,u=APPLY_CASE_SENSITIVITY(v,t,u)
local w:number?=1

for x,y in h(u,"")do
w=j(t,y,w,true)

if w then
w+=1
else
return false
end
end
return true
end









function s.closest(t:string,u:{string},v:boolean?):(string,number)
local w=math.huge
local x:string

for y,z in u do
local A=score(t,z,v)

if A<w then
x=z
w=A
end
end
return x,w
end

return table.freeze(s)end function a.v():typeof(__modImpl())local b=a.cache.v if not b then b={c=__modImpl()}a.cache.v=b end return b.c end end do local function __modImpl()

local b=a.v()

local c=-math.huge
local d=100

local function word_start(e:string,g:number):boolean
return g==1 or string.find(string.sub(e,g-1,g-1),"[%s_%-]")~=nil
end




local function subsequence_bonus(e:string,g:string):number
local h=string.sub(e,1,1)
local i=0

local j=string.find(g,h,1,true)
while j do
local k=j
for l=2,#e do
local m=string.find(g,string.sub(e,l,l),k+1,true)
if not m then

return i
end
k=m
end

local l=#e/(k-j+1)

local m=d*l^1.5
if not word_start(g,j)then
m/=2
end
i=math.max(i,m)

j=string.find(g,h,j+1,true)
end

return i
end

local function score(e:string,g:string):number
if g:sub(1,#e):lower()==e then
return 1000-(#g-#e)
end

local h=b.score(e,g,false)
return(1-h/math.max(#e,#g))*100+subsequence_bonus(e,g:lower())
end

local function identity(e:any):{string}
return{e}
end




local function suggest<T>(
e:string,
g:{T},
h:number?,
i:((candidate:T)->{string})?
):({T},number)
if#e==0 then
if h and#g>h then
return{unpack(g,1,h)},#g
end
return g,#g
end

local j=i or identity
local k=e:lower()
local l={}
for m,n in g do
local o=c
for p,q in j(n)do
o=math.max(o,score(k,q))
end

if o>c then
table.insert(l,{value=n,score=o})
end
end

table.sort(l,function(m,n)
return m.score>n.score
end)

local m={}
for n=1,math.min(h or#l,#l)do
table.insert(m,l[n].value)
end
return m,#l
end

return suggest end function a.w():typeof(__modImpl())local b=a.cache.w if not b then b={c=__modImpl()}a.cache.w=b end return b.c end end do local function __modImpl()a.s()








































































































return nil end function a.x():typeof(__modImpl())local b=a.cache.x if not b then b={c=__modImpl()}a.cache.x=b end return b.c end end do local function __modImpl()


local b=a.s()
local c=a.t()
local d=a.u()
local e=a.w()a.x()



local function normalize(g:Suggestion__DARKLUA_TYPE_L):SuggestionData__DARKLUA_TYPE_M
if type(g)=="string"then
return{text=g}
end
return g
end

local function suggestion_keys(g:SuggestionData__DARKLUA_TYPE_M):{string}
local h={g.text}
if g.aliases then
for i,j in g.aliases do
table.insert(h,j)
end
end
return h
end

local function analyse(
g:Player,
h:string,
i:number,
j:number?
):AnalysisResult__DARKLUA_TYPE_af
local k=b.resolve_command(h)
local l=k.tokens

if#l==0 then
return{
result={
success=true,
value=nil::any,
},
suggestions={},
}
end

local m=b.registry.commands

local n:string?=k.name
local o:number?=n and k.name_end or nil

local p:{Token__DARKLUA_TYPE_4}=o and{select(2,unpack(l,o))}or{}

local q=false
if o and i-1>l[o].span.y then
q=true
end

local r,s=c.locate(p,i)

local function process_arg():AnalysisResult__DARKLUA_TYPE_af?
if not n then
return nil
end

if not o then
return nil
end

local t=m[n]
if not t then
return nil
end

local u:{Argument__DARKLUA_TYPE_I}=if t.arguments
then{t.arguments()}::{Argument__DARKLUA_TYPE_I}
else{}
local v=k.args



if#u==0 then
if#p==0 then
return nil
end

return{
result=b.check_args(g,v,u),
suggestions={},
}
end

local w=b.check_args(g,v,u)

if not q then
return{
result=w,
suggestions={},
}
end



local x=if s then#p+1 else#p
local y=b.assign_args(u,x)

local z:number?
for A,B in y do
if r>=B.first and r<=B.last then
z=A
break
end
end


if not z then
return{
result=w,
suggestions={},
}
end

local A=u[z]
local B=b.registry.types[A.type]
assert(B,"Unknown argument type: "..tostring(A.type))

local C:Token__DARKLUA_TYPE_4
if s then

C={
span=vector.create(i,i-1,0),
text="",
quoted=false,
}
else
C=p[r]
end

if B.kind=="list"then
local D=b.parse_text(h:sub(C.span.x,C.span.y),",")

local E=false
for F,G in D.tokens do
if G.span.y+C.span.x-1>=i-1 then
E=true
C={
span=vector.create(G.span.x+C.span.x-1,G.span.y+C.span.x-1,0),
text=G.text,
quoted=G.quoted,
}
break
end
end

if not E and#D.tokens>0 then
local F=D.tokens[#D.tokens]
C={
span=vector.create(
F.span.y+C.span.x+1,
F.span.y+C.span.x+1,
0
),
text="",
quoted=false,
}
end
end



local D:{SuggestionData__DARKLUA_TYPE_M}={}
local E:{[string]:true}={}
local function add(F:SuggestionList__DARKLUA_TYPE_N?)
if not F then
return
end

for G,H in F do
local I=normalize(H)
if not E[I.text]then
E[I.text]=true
table.insert(D,I)
end
end
end

if B.suggestions then


local F=table.move(v,1,r-1,1,{})
add(B.suggestions(C.text,g,A,{command=n,arguments=F}))
end
add(A.suggestions)

local F={}
local G=0
if#D>0 then
local H,I=e(C.text,D,j,suggestion_keys)
G=I-#H



local J:string?
if C.quoted then
local K=h:sub(C.span.x,C.span.x)
if K=='"'or K=="'"then
J=K
end
end

for K,L in H do
local M=L.text
local N={}
for O,P in b.parse_text(M," ").tokens do
table.insert(N,P.text)
end

local O=table.concat(N," ")
local P
if J and not O:find(J,1,true)then
P=J..O..J
elseif#N==1 then
P=O
else
P='"'..O..'"'
end

local Q={
kind="argument",
name=M,
description=L.description,
matches=d(C.text,M),

span=C.span,
replace=P,
}::AnalysisSuggestion__DARKLUA_TYPE_ad
table.insert(F,Q)
end
end

return{
result=w,
argument={
index=z,
type=A.type,
kind=B.kind,
},
suggestions=F,
hidden_suggestions=G,
}::AnalysisResult__DARKLUA_TYPE_af
end

local function process_command():AnalysisResult__DARKLUA_TYPE_af
local t:{string}={}
for u,v in m do
if u==n then
continue
end
table.insert(t,u)
end





local u,v=c.locate(l,i)
local w=if v then u-1 else u
w=math.clamp(math.max(w,o or 0),1,#l)

local x={}
for y=1,w do
table.insert(x,l[y].text)
end

local y=table.concat(x," ")
local z,A=e(y,t,j)
local B=A-#z
if n then
table.insert(z,1,n)
end

local C:Result__DARKLUA_TYPE_U<unknown>
if n then
C={
success=true,
value=nil::any,
}
else
C={
success=false::false,
error="Unknown command",
}
end

local D={}
for E,F in z do
local G={
kind="command",
name=F,
description=m[F].description,
matches=d(y,F),

span=vector.create(1,l[w].span.y,0),
replace=F,
}::AnalysisSuggestion__DARKLUA_TYPE_ad
table.insert(D,G)
end

return{
result=C,
suggestions=D,
hidden_suggestions=B,
}::AnalysisResult__DARKLUA_TYPE_af
end

local t:Result__DARKLUA_TYPE_U<unknown>

local u=process_arg()
local v=process_command()
if k.unclosed_quote then
t={
success=false,


error="Unclosed quote at position "..l[#l].span.x,
}
else
if u then
t=u.result
else
t=v.result
end
end

local w=v.suggestions
local x=v.hidden_suggestions
if q and u then
w=u.suggestions
x=u.hidden_suggestions



if n and r==1 then
local y=n.." "
local z:{AnalysisSuggestion__DARKLUA_TYPE_ad}={}

for A,B in v.suggestions do
if B.name~=n and B.name:sub(1,#y)==y then
table.insert(z,B)
end
end

if#z>0 then
for A,B in w do
table.insert(z,B)
end

if j then
for A=#z,j+1,-1 do
z[A]=nil
x=(x or 0)+1
end
end

w=z
end
end
end

return{
result=t,
command=n,
argument=u and u.argument or nil,
suggestions=w,
hidden_suggestions=x,
}
end

return analyse end function a.y():typeof(__modImpl())local b=a.cache.y if not b then b={c=__modImpl()}a.cache.y=b end return b.c end end do local function __modImpl()

local function inline_test():string
return debug.info(1,"n")
end

local b=inline_test()~="inline_test"

return{
strict=not b,
defaults=true,
defer_nested_properties=true,
batch=false,
}end function a.z():typeof(__modImpl())local b=a.cache.z if not b then b={c=__modImpl()}a.cache.z=b end return b.c end end do local function __modImpl()

local b=a.z()




















local c={n=0}::{[number]:Node__DARKLUA_TYPE_ak<any>,n:number}

local function efn(d:string)
local e=debug.traceback(d,2)

if string.find(d,"^effect error stacktrace")then
e=string.gsub("    "..e,"\n",function()
return"\n    "
end)
end

e..="\nsource update stacktrace:"
return e
end

local function ycall<T,U>(d:(T)->U,e:T):(boolean,string|U)

local g=coroutine.create(xpcall)

local h,i,j=coroutine.resume(g,d,efn,e)

assert(h)

if coroutine.status(g)~="dead"then
return false,debug.traceback(g,"attempt to yield in reactive scope")
end

return i,j
end

local function get_scope():Node__DARKLUA_TYPE_ak<unknown>?
return c[c.n]
end

local function assert_stable_scope():Node__DARKLUA_TYPE_ak<unknown>
local d=get_scope()

if not d then
local e=debug.info(2,"n")
return error(`cannot use {e}() outside a stable or reactive scope`,0)
elseif d.effect then
error("cannot create a new reactive scope inside another reactive scope",0)
end

return d
end

local function push_child<T>(d:SourceNode__DARKLUA_TYPE_aj<any>,e:Node__DARKLUA_TYPE_ak<any>)
table.insert(d,e)
table.insert(e.parents,d)
end

local function push_scope<T>(d:Node__DARKLUA_TYPE_ak<T>)
local e=c.n+1
c.n=e
c[e]=d
end

local function pop_scope()
local d=c.n
c.n=d-1
c[d]=nil
end

local function push_cleanup<T>(d:Node__DARKLUA_TYPE_ak<T>,e:()->())
if d.cleanups then
table.insert(d.cleanups,e)
else
d.cleanups={e}
end
end

local function flush_cleanups<T>(d:Node__DARKLUA_TYPE_ak<T>)
if d.cleanups then
for e,g in d.cleanups do
local h,i:string?=xpcall(g,debug.traceback)
if not h then error(`cleanup error: {i}`,0)end
end

table.clear(d.cleanups)
end
end

local function find_and_swap_pop<T>(d:{T},e:T)
local g=table.find(d,e)::number
local h=#d
d[g]=d[h]
d[h]=nil
end

local function unparent<T>(d:Node__DARKLUA_TYPE_ak<T>)
local e=d.parents

for g,h in e do
find_and_swap_pop(h,d)
e[g]=nil
end
end

local function destroy<T>(d:Node__DARKLUA_TYPE_ak<T>)
if b.strict and table.find(c,d)then
error("attempt to destroy an active scope",0)
end

flush_cleanups(d)
unparent(d)

if d.owner then
find_and_swap_pop(d.owner.owned::{Node__DARKLUA_TYPE_ak<T>},d)
d.owner=false
end

if d.owned then
local e=d.owned
while e[1]do destroy(e[1])end
end
end

local function destroy_owned<T>(d:Node__DARKLUA_TYPE_ak<T>)
if d.owned then
local e=d.owned
while e[1]do destroy(e[1])end
end
end

local d={n=0}::{n:number,[number]:Node__DARKLUA_TYPE_ak<any>}

local function evaluate_node<T>(e:Node__DARKLUA_TYPE_ak<T>)
if b.strict then
if table.find(c,e)then
error("a scope, that should rerun due to the update of a source, is already active",0)
end

local g=e.cache

for h=1,2 do
local i=e.cache

flush_cleanups(e)
destroy_owned(e)

push_scope(e)
local j,k=ycall(e.effect::(T)->T,i)
pop_scope()

if not j then
table.clear(d)
d.n=0
error(`effect error stacktrace\n{k::string}`,0)
end

e.cache=k::T
end

return g~=e.cache
else
local g=e.cache

flush_cleanups(e)
destroy_owned(e)

push_scope(e)
local h,i=pcall(e.effect::(T)->T,e.cache)
pop_scope()

if not h then
table.clear(d)
d.n=0
error(`effect error:\n{i}\n`,0)
end

e.cache=i
return g~=i
end
end

local function queue_children_for_update<T>(e:SourceNode__DARKLUA_TYPE_aj<T>)
local g=d.n
while e[1]do
g+=1
d[g]=e[1]
unparent(e[1])
end
d.n=g
end

local function get_update_queue_length()
return d.n
end

local function flush_update_queue(e:number)
local g=e+1
while g<=d.n do
local h=d[g]


if h.owner and evaluate_node(h)then
queue_children_for_update(h)
end

d[g]=false::any
g+=1
end

d.n=e
end

local function update_descendants<T>(e:SourceNode__DARKLUA_TYPE_aj<T>)
local g=d.n
queue_children_for_update(e)

if b.batch then return end

local h=g+1
while h<=d.n do
local i=d[h]



if i.owner and evaluate_node(i)then
queue_children_for_update(i)
end

d[h]=false::any
h+=1
end

d.n=g
end

local function push_scope_as_child_of<T>(e:SourceNode__DARKLUA_TYPE_aj<T>)
local g=get_scope()
if g and g.effect then
push_child(e,g)
end
end

local function create_node<T>(e:false|Node__DARKLUA_TYPE_ak<any>,g:false|((T)->T),h:T):Node__DARKLUA_TYPE_ak<T>
local i:Node__DARKLUA_TYPE_ak<T> ={
cache=h,
effect=g,
cleanups=false,

context=false,

owner=e,
owned=false,

parents={},
}

if e then
if e.owned then
table.insert(e.owned,i)
else
e.owned={i}
end
end

return i
end

local function create_source_node<T>(e:T):SourceNode__DARKLUA_TYPE_aj<T>
return{cache=e}
end

local function get_children<T>(e:Node__DARKLUA_TYPE_ak<T>):{Node__DARKLUA_TYPE_ak<unknown>}
return{unpack(e)}::{Node__DARKLUA_TYPE_ak<any>}
end

local function set_context<T>(e:Node__DARKLUA_TYPE_ak<T>,g:number,h:unknown)
if e.context then
e.context[g]=h
else
e.context={[g]=h}
end
end

return table.freeze{
push_scope=push_scope,
pop_scope=pop_scope,
evaluate_node=evaluate_node,
get_scope=get_scope,
assert_stable_scope=assert_stable_scope,
push_cleanup=push_cleanup,
destroy=destroy,
flush_cleanups=flush_cleanups,
push_scope_as_child_of=push_scope_as_child_of,
update_descendants=update_descendants,
push_child=push_child,
create_node=create_node,
create_source_node=create_source_node,
get_children=get_children,
flush_update_queue=flush_update_queue,
get_update_queue_length=get_update_queue_length,
set_context=set_context,
scopes=c,

q=d
}end function a.A():typeof(__modImpl())local b=a.cache.A if not b then b={c=__modImpl()}a.cache.A=b end return b.c end end do local function __modImpl()

local b=a.A()

local c=b.create_node
local d=b.push_scope
local e=b.pop_scope
local g=b.destroy

local h={}

local function root<T...>(i:(destroy:()->())->T...):(()->(),T...)
local j=c(false,false,false)

h[j]=true

local k=function()
if not h[j]then error"root already destroyed"end
h[j]=nil
g(j)
end

d(j)

local l={xpcall(i,debug.traceback,k)}

e()

if not l[1]then
k()
error(`error while running root():\n\n{l[2]}`,0)
end

return k,unpack(l::any,2)
end

return root::<T...>(fn:(destroy:()->())->T...)->(()->(),T...)end function a.B():typeof(__modImpl())local b=a.cache.B if not b then b={c=__modImpl()}a.cache.B=b end return b.c end end do local function __modImpl()

local b=a.A()

local c=b.create_node
local d=b.push_scope
local e=b.pop_scope
local g=b.destroy
local h=b.get_scope

local function branch<T>(i:()->T):(()->(),T)
local j=h()
if not j then
error(`cannot use branch() outside a stable or reactive scope`,0)
end

local k=j.owner
if not k then
error(`current scope is not owned by a scope`,0)
end

local l=c(k,false,false)

local m=function()
g(l)
end

d(l)

local n,o=xpcall(i,debug.traceback)

e()

if not n then
m()
error(`error while running branch():\n\n{o}`,0)
end

return m,o
end

return branch end function a.C():typeof(__modImpl())local b=a.cache.C if not b then b={c=__modImpl()}a.cache.C=b end return b.c end end do local function __modImpl()







local b={}::any do
b.__index=b
b.__type="RBXScriptSignal"

local function new_connection(c,d)
return{
signal=c,
fn=d,

Disconnect=function(e)
local g=table.find(c.connections,e)
if not g then return end
table.remove(c.connections,g)
end
}
end

function b.new()
return setmetatable({
connections={}
},b)
end

function b.Connect(c,d)
local e=new_connection(c,d)
table.insert(c.connections,e)
return e
end

function b.fire(c,...)
for d=#c.connections,1,-1 do
c.connections[d].fn(...)
end
end
end

local c={}::any do






























local function deep_clone<T>(d:T&{}):T
local e=table.clone(d::{})::{}

for g,h in next,e do
if type(h)=="table"then
e[g]=deep_clone(h)
end
end

return e::T&{}
end

local d={}::{[Data__DARKLUA_TYPE_ap]:userdata__DARKLUA_TYPE_an?}
setmetatable(d::any,{__mode="v"})


local e,g

local function get_data(h:userdata__DARKLUA_TYPE_an):Data__DARKLUA_TYPE_ap
local function f(i:userdata__DARKLUA_TYPE_an):ProxyMT__DARKLUA_TYPE_ao
return getmetatable(i::any)
end

return f(h).data
end

local function get_proxy(h:Data__DARKLUA_TYPE_ap):userdata__DARKLUA_TYPE_an
return d[h]or(function()
local i=newproxy(true)
local j=getmetatable(i)
j.proxy=i
j.data=h
j.__index=e
j.__newindex=g
d[h]=i
return i
end)()
end

local function is_instance(h:unknown):boolean
local i=getmetatable(h::any)
return i and i.data and i.data.type=="Instance"
end

local h={}

e=function(i:userdata__DARKLUA_TYPE_an,j:string):()
local k=get_data(i)
return if h[j]then h[j]
elseif j=="Name"then k.name
elseif j=="Parent"then(k.parent and get_proxy(k.parent))
elseif j=="Destroying"then k.destroying
else k.properties[j]
end

g=function(i:userdata__DARKLUA_TYPE_an,j:string,k:unknown)
local l=get_data(i)
if j=="Name"then
if type(k)~="string"then error("name must be a string",2)end
l.name=k::string
elseif j=="Parent"then
assert(k==nil or is_instance(k),"attempt to set non-instance as parent")
local m=l.parent
if m then
l.parent=nil
table.remove(m.children,table.find(m.children,l))
end
if k then
l.parent=get_data(k::userdata__DARKLUA_TYPE_an)
table.insert(get_data(k::userdata__DARKLUA_TYPE_an).children,l)
end
else
l.properties[j]=k
end

if l.changed[j]then
b.fire(l.changed[j])
end
end

function c.new(i:string):Instance
local j={
name="UNNAMED",
parent=nil,
children={},
changed={},
properties={},
class=i,
destroying=b.new()::any,
type="Instance"::"Instance"
}

return get_proxy(j)::any
end

function c.is_instance(i:unknown):boolean
return is_instance(i)
end

function h.Clone(i:userdata__DARKLUA_TYPE_an):userdata__DARKLUA_TYPE_an
local j=get_data(i)
local k=(c.new""::any)::userdata__DARKLUA_TYPE_an
local l=get_data(k)

for m,n in next,deep_clone(j)do
l[m]=n
end

return k
end

function h.FindFirstChild(i:userdata__DARKLUA_TYPE_an,j:string):userdata__DARKLUA_TYPE_an?
local k=get_data(i)
for l,m in k.children do
if m.name==j then
return get_proxy(m)
end
end
return nil
end

function h.GetChildren(i:userdata__DARKLUA_TYPE_an):{userdata__DARKLUA_TYPE_an}
local j=get_data(i).children
local k=table.create(#j)

for l,m in next,j do
k[l]=get_proxy(m)
end

return k
end

function h.GetPropertyChangedSignal(i:userdata__DARKLUA_TYPE_an,j:string):RBXScriptSignal
local k=get_data(i)
if not k.changed[j]then
k.changed[j]=b.new()::any
end
return k.changed[j]
end

function h.Destroy(i:userdata__DARKLUA_TYPE_an)
local j=get_data(i);
b.fire(j.destroying)
j.parent=nil
if j.changed.Parent then
b.fire(j.changed.Parent)
end
end
end

local function table_to_proxy(d:any)
local e=newproxy(true)
local g=getmetatable(e)

for h,i in getmetatable(d)do
g[h]=i
end

function g.__index(h,i)
return d[i]
end

function g.__newindex(h,i,j)
d[i]=j
end

return e
end

local d={__type="Color3"}::any do
function d.new(e,g,h)
return table_to_proxy(setmetatable({r=e,g=g,b=h},d))
end

function d.__eq(e,g)
return e.r==g.r and e.g==g.g and e.b==g.b
end
end

local e={__type="Vector2"}::any do
function e.new(g,h)
return table_to_proxy(setmetatable({x=g,y=h},e))
end

function e.__eq(g,h)
return g.x==h.x and g.y==h.y
end
end

local g={__type="UDim2"}::any do
function g.new(h,i,j,k)
return table_to_proxy(setmetatable({x={scale=h,offset=i},y={scale=j,offset=k}},g))
end

function g.fromScale(h,i)
return table_to_proxy(setmetatable({x={scale=h,offset=0},y={scale=i,offset=0}},g))
end

function g.__eq(h,i)
return h.x.scale==i.x.scale and
i.x.offset==i.x.offset and
h.y.scale==i.y.scale and
h.y.offset==i.y.offset
end
end

local h={}::any do
setmetatable(h,{__index=function(i,j)
local k=setmetatable({},{__index=function(k,l)
k[l]=true
return true
end})
i[j]=k
return k
end})
end

local i=function(i)
return if c.is_instance(i)then"Instance"
elseif getmetatable(i)and getmetatable(i).__type then getmetatable(i).__type
else type(i)
end::any

return{
Signal=b,
Instance=c::typeof(c),
Color3=d::typeof(d),
Vector2=e::typeof(e),
UDim2=g::typeof(g),
Enum=h::typeof(h),
typeof=i::typeof(i)
}end function a.D():typeof(__modImpl())local b=a.cache.D if not b then b={c=__modImpl()}a.cache.D=b end return b.c end end do local function __modImpl()

local b=a.A()

local c=b.create_node
local d=b.assert_stable_scope
local e=b.get_scope
local g=b.evaluate_node
local h=b.push_cleanup

local function update_property_effect(i:{
instance:Instance,
property:string,
source:()->unknown
})
(i.instance::any)[i.property]=i.source()
return i
end

local function update_parent_effect(i:{
instance:Instance,
source:()->Instance
})
i.instance.Parent=i.source()
return i
end


local function update_children_effect(i:{
instance:Instance,
cur_children_set:{[Instance]:true},
new_children_set:{[Instance]:true},
source:()->Instance|{Instance}
})
local j:{[Instance]:true}=i.cur_children_set
local k:{[Instance]:true}=i.new_children_set

local l=i.source()

local function process_child(m:Instance|{Instance})
if type(m)=="userdata"then
if k[m]then return end

k[m]=true

if not j[m]then
m.Parent=i.instance
else
j[m]=nil
end
elseif type(m)=="table"then
for n,o in m do
process_child(o)
end
elseif type(m)=="function"then
local n=c(assert(e()),update_children_effect,{
instance=i.instance,
cur_children_set={},
new_children_set={},
source=m
})

g(n)

h(assert(e()),function()
for o in n.cache.cur_children_set do
o.Parent=nil
end
end)
end
end

process_child(l)

for m in j do
m.Parent=nil
end

table.clear(j)
i.cur_children_set,i.new_children_set=k,j

return i
end

return{
property=function(i,j,k)
local l=c(d(),update_property_effect,{
instance=i,
property=j,
source=k
})

g(l)

return l
end,

parent=function(i,j)
local k=c(d(),update_parent_effect,{
instance=i,
source=j
})

g(k)

return k
end,

children=function(i,j)
local k=c(d(),update_children_effect,{
instance=i,
cur_children_set={},
new_children_set={},
source=j
})

g(k)

h(d(),function()
for l in k.cache.cur_children_set do
l.Parent=nil
end
end)

return k
end
}end function a.E():typeof(__modImpl())local b=a.cache.E if not b then b={c=__modImpl()}a.cache.E=b end return b.c end end do local function __modImpl()






local b=table.freeze{}

local function is_action(c:any)
return getmetatable(c)==b
end

local function action(c:(Instance)->(),d:number?):Action__DARKLUA_TYPE_ar
local e={
priority=d or 1,
callback=c
}

setmetatable(e::any,b)

return table.freeze(e)
end

return function()
return action,is_action
end end function a.F():typeof(__modImpl())local b=a.cache.F if not b then b={c=__modImpl()}a.cache.F=b end return b.c end end do local function __modImpl()

local b=game and typeof or a.D().typeof::never

local c=a.z()
local d=a.E()local
e, g=a.F()()a.A()


































local h:Cache__DARKLUA_TYPE_aw?

local function borrow_cache():Cache__DARKLUA_TYPE_aw
if h then
local i=h
h=nil
return i
else
return{
events={},
actions=setmetatable({}::any,{
__index=function(i,j)i[j]={};return i[j]end
}),
parent=nil,
nested_debug=setmetatable({}::any,{
__index=function(i,j:number)i[j]={};return i[j]end
}),
nested_stack={}
}
end
end

local function return_cache(i:Cache__DARKLUA_TYPE_aw)
h=i
end

local function process_properties(i:Map__DARKLUA_TYPE_av<unknown,unknown>,j:Instance,k:Cache__DARKLUA_TYPE_aw,l:number)
for m,n in i do
if type(m)=="string"then
if c.strict then
if k.nested_debug[l][m]then
error(`duplicate property {m} at depth {l}`,0)
end
k.nested_debug[l][m]=true
end

if m=="Parent"then
k.parent=n
continue
end

if type(n)=="function"then
if b((j::any)[m])=="RBXScriptSignal"then
table.insert(k.events,m)
table.insert(k.events,n::()->())
else
d.property(j,m,n::()->())
end
else
(j::any)[m]=n
end
elseif type(m)=="number"then
if type(n)=="function"then
d.children(j,n::()->ArrayOrV__DARKLUA_TYPE_au<Instance>)
elseif type(n)=="table"then
if g(n)then
table.insert(k.actions[(n::any).priority],(n::any).callback::()->())
elseif c.defer_nested_properties then
table.insert(k.nested_stack,n::{})
table.insert(k.nested_stack,l+1)
else
process_properties(n::Map__DARKLUA_TYPE_av<unknown,unknown>,j,k,l+1)
end
elseif type(n)=="userdata"then
(n::Instance).Parent=j
end
end
end
end


local function apply<T>(i:T&Instance,j:{[unknown]:unknown}):T
if not j then
error"attempt to call a constructor returned by create() with no properties"
end

local k=borrow_cache()
local l=k.events
local m=k.actions
local n=k.nested_debug
local o=k.nested_stack


local p=1
repeat
process_properties(j,i,k,p)
p=table.remove(o)::number
j=table.remove(o)::{}
until not j

for q=1,#l,2 do
local r=l[q]
local s=l[q+1]
;(i::any)[r]:Connect(s)
end

for q,r in m do
for s,t in r do
t(i)
end
end

local q=k.parent
if q then
if type(q)=="function"then
d.parent(i,q::()->Instance)
else
i.Parent=q::Instance
end
end

table.clear(l)
for r,s in m do table.clear(s)end
k.parent=nil
if c.strict then table.clear(n)end
table.clear(o)

return_cache(k)

return i
end

return apply end function a.G():typeof(__modImpl())local b=a.cache.G if not b then b={c=__modImpl()}a.cache.G=b end return b.c end end do local function __modImpl()

local b=a.B()
local c=a.G()

local function mount<T>(d:()->T,e:Instance?):()->()
return b(function()
local g=d()
if e then c(e,{g})end
end)
end

return mount::(<T>(component:()->T,target:Instance)->()->())&((component:()->())->()->())end function a.H():typeof(__modImpl())local b=a.cache.H if not b then b={c=__modImpl()}a.cache.H=b end return b.c end end do local function __modImpl()

local b=game and Enum or a.D().Enum::never
local c=game and Color3 or a.D().Color3::never

return{
Part={
Material=b.Material.SmoothPlastic,
Size=vector.create(1,1,1),
Anchored=true
},

BillboardGui={
ResetOnSpawn=false,
ZIndexBehavior=b.ZIndexBehavior.Sibling
},

CanvasGroup=nil,

Frame={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0
},

ImageButton={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0,
AutoButtonColor=false
},

ImageLabel={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0,
},

ScreenGui={
ResetOnSpawn=false,
ZIndexBehavior=b.ZIndexBehavior.Sibling
},

ScrollingFrame={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0,
ScrollBarImageColor3=c.new(0,0,0)
},

SurfaceGui={
ResetOnSpawn=false,
ZIndexBehavior=b.ZIndexBehavior.Sibling,

PixelsPerStud=50,
SizingMode=b.SurfaceGuiSizingMode.PixelsPerStud
},

TextBox={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0,
ClearTextOnFocus=false,
Font=b.Font.SourceSans,
Text="",
TextColor3=c.new(0,0,0)
},

TextButton={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0,
AutoButtonColor=false,
Font=b.Font.SourceSans,
Text="",
TextColor3=c.new(0,0,0)
},

TextLabel={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0,
Font=b.Font.SourceSans,
Text="",
TextColor3=c.new(0,0,0)
},

UIListLayout={
SortOrder=b.SortOrder.LayoutOrder
},

UIGridLayout={
SortOrder=b.SortOrder.LayoutOrder
},

UITableLayout={
SortOrder=b.SortOrder.LayoutOrder
},

UIPageLayout={
SortOrder=b.SortOrder.LayoutOrder
},

VideoFrame={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0
},

ViewportFrame={
BackgroundColor3=c.new(1,1,1),
BorderColor3=c.new(0,0,0),
BorderSizePixel=0
}
}::{[string]:{[string]:unknown}}end function a.I():typeof(__modImpl())local b=a.cache.I if not b then b={c=__modImpl()}a.cache.I=b end return b.c end end do local function __modImpl()

local b=game and typeof or a.D().typeof::never
local c=game and Instance or a.D().Instance::never

local d=a.I()
local e=a.G()
local g=a.z()

local function create_constructor_for_class(h:string):({[unknown]:unknown})->Instance
local function constructor(i:{[unknown]:unknown}):Instance
local j,k:Instance=pcall(c.new,h::any)
if not j then error(`invalid class name {h}`,0)end

if g.defaults then
local l:{[string]:unknown}?=d[h]
if l then
for m,n in l do
(k::any)[m]=n
end
end
end

return e(k,i)
end

return constructor
end

local h={}::{[string]:({[unknown]:unknown})->Instance}


local function create(i:string|Instance,j:{[unknown]:unknown}?):unknown
if type(i)~="string"and b(i)~="Instance"then
error("bad argument #1, expected string or instance, got "..b(i),0)
end

local k:({[unknown]:unknown})->Instance
if type(i)=="string"then
k=h[i]
if not k then
k=create_constructor_for_class(i)
h[i]=k
end
else
k=function(l)
local m=assert(i:Clone(),"attempt to clone a non-archivable instance")
return e(m,l)
end
end

return if j
then k(j)
else k
end





















































return create::Create__DARKLUA_TYPE_az end function a.J():typeof(__modImpl())local b=a.cache.J if not b then b={c=__modImpl()}a.cache.J=b end return b.c end end do local function __modImpl()

local b=a.A()

local c=b.create_source_node
local d=b.push_scope_as_child_of
local e=b.update_descendants



local function source<T>(g:T):Source__DARKLUA_TYPE_aB<T>
local h=c(g)

local function update_source(...):T
if select("#",...)==0 then
d(h)
return h.cache
end

local i=...::T
if h.cache==i and(type(i)~="table"or table.isfrozen(i))then
return i
end

h.cache=i
e(h)
return i
end

return update_source
end

return source::(<T>(initial_value:T)->Source__DARKLUA_TYPE_aB<T>)&(<T>()->Source__DARKLUA_TYPE_aB<T>)end function a.K():typeof(__modImpl())local b=a.cache.K if not b then b={c=__modImpl()}a.cache.K=b end return b.c end end do local function __modImpl()

local b=a.A()
local c=b.create_node
local d=b.assert_stable_scope
local e=b.evaluate_node

local function effect<T>(g:(T)->T,h:T)
local i=c(d(),g,h)

e(i)
end

return effect::(<T>(callback:(T)->T,initial_value:T)->())&((callback:()->())->())end function a.L():typeof(__modImpl())local b=a.cache.L if not b then b={c=__modImpl()}a.cache.L=b end return b.c end end do local function __modImpl()

local b=a.A()
local c=b.create_node
local d=b.push_scope_as_child_of
local e=b.assert_stable_scope
local g=b.evaluate_node

local function derive<T>(h:()->T):()->T
local i=c(e(),h,false::any)

g(i)

return function()
d(i)
return i.cache
end
end

return derive end function a.M():typeof(__modImpl())local b=a.cache.M if not b then b={c=__modImpl()}a.cache.M=b end return b.c end end do local function __modImpl()

local b=game and typeof or a.D().typeof::never

local c=a.A()
local d=c.get_scope
local e=c.push_cleanup

local function helper(g:any)
return
if b(g)=="RBXScriptConnection"then function()g:Disconnect()end
elseif type(g)=="thread"then function()task.cancel(g)end
elseif b(g)=="Instance"then function()g:Destroy()end
elseif g.destroy then function()g:destroy()end
elseif g.disconnect then function()g:disconnect()end
elseif g.Destroy then function()g:Destroy()end
elseif g.Disconnect then function()g:Disconnect()end
else error"cannot cleanup given object"
end

local function cleanup(g:unknown)
local h=d()

if not h then
error"cannot cleanup outside a stable or reactive scope"
end;assert(h)

if type(g)=="function"then
e(h,g::()->())
else
e(h,helper(g))
end
end




return cleanup::
((callback:()->())->())&
((thread:thread)->())&
((instance:Destroyable__DARKLUA_TYPE_aC)->())&
((connection:Disconnectable__DARKLUA_TYPE_aD)->())&
((instance:Instance)->())&
((connection:RBXScriptConnection)->())end function a.N():typeof(__modImpl())local b=a.cache.N if not b then b={c=__modImpl()}a.cache.N=b end return b.c end end do local function __modImpl()


local b=a.A()

local c=b.get_scope

local function untrack<T>(d:()->T):T
local e=c()

if e then

local g=e.effect
e.effect=false

local h,i=xpcall(d,debug.traceback)

e.effect=g::()->()

if not h then error(i,0)end

return i::T
else
return d()
end
end

return untrack::(<T>(fn:()->T)->T)&((fn:()->())->())end function a.O():typeof(__modImpl())local b=a.cache.O if not b then b={c=__modImpl()}a.cache.O=b end return b.c end end do local function __modImpl()

local function read<T>(b:T|(()->T)):T
return if type(b)=="function"then b()else b
end

return read end function a.P():typeof(__modImpl())local b=a.cache.P if not b then b={c=__modImpl()}a.cache.P=b end return b.c end end do local function __modImpl()

local b=a.z()
local c=a.A()

local function batch(d:()->())
local e=b.batch
local g

if not e then
b.batch=true
g=c.get_update_queue_length()
end

local h,i:string?=xpcall(d,debug.traceback)

if not e then
b.batch=false
c.flush_update_queue(g)
end

if not h then error(`error occured while batching updates: {i}`,0)end
end

return batch end function a.Q():typeof(__modImpl())local b=a.cache.Q if not b then b={c=__modImpl()}a.cache.Q=b end return b.c end end do local function __modImpl()

local b=a.A()

local c=b.create_node
local d=b.get_scope
local e=b.push_scope
local g=b.pop_scope
local h=b.set_context



local i=newproxy()
local j=0

local function context<T>(...:T):Context__DARKLUA_TYPE_aG<T>
j+=1
local k=j

local l=select("#",...)>0
local m=...

return function<T>(...):any
local n:(Node__DARKLUA_TYPE_aF<unknown>?)|false=d()

if select("#",...)==0 then
while n do
local o=n.context

if not o then
n=n.owner
continue
end

local p=(o::{unknown})[k]

if p==nil then
n=n.owner
continue
end

return(if p~=i then p else nil)::T
end

if l~=nil then
return m
else
error("attempt to get context when no context is set and no default context is set",0)
end
else
if not n then return error("attempt to set context outside of a vide scope",0)end

local o,p=...

local q=c(n,false,false)
h(q,k,if o==nil then i else o)

e(q)

local function efn(r:string)return debug.traceback(r,3)end
local r,s=xpcall(p,efn)

g()

if not r then
error(`error while running context:\n\n{s}`,0)
end

return s
end

return nil::any
end
end

return context end function a.R():typeof(__modImpl())local b=a.cache.R if not b then b={c=__modImpl()}a.cache.R=b end return b.c end end do local function __modImpl()

local b={}::{
{t:number,fn:()->(),cancel:boolean}
}

local function timeout(c:number,d:()->())
local e={t=c,fn=d,cancel=false}
table.insert(b,e)
return e
end

local function update_timeouts(c:number)
for d=#b,1,-1 do
local e=b[d]
e.t-=c

if e.cancel or e.t<=0 then
b[d]=b[#b]
b[#b]=nil

if not e.cancel then
e.fn()
end
end
end
end

return function()return timeout,update_timeouts end end function a.S():typeof(__modImpl())local b=a.cache.S if not b then b={c=__modImpl()}a.cache.S=b end return b.c end end do local function __modImpl()

local b=a.C()
local c=a.K()
local d=a.L()
local e=a.S()()






local function switch_map<K,Obj>(
g:Source__DARKLUA_TYPE_aJ<K>,
h:Map__DARKLUA_TYPE_aI<K,Component__DARKLUA_TYPE_aK<Obj>>
):Source__DARKLUA_TYPE_aJ<nil|Obj|Array__DARKLUA_TYPE_aH<Obj>>
local i={}::Map__DARKLUA_TYPE_aI<K,{
destroy:()->(),
object:Obj,
delay:number,
present:(boolean?)->boolean,
timeout:{cancel:boolean}?
}>

local j=c(nil::nil|Obj|Array__DARKLUA_TYPE_aH<Obj>)
local function update_output()
local k={}

for l,m in i do
table.insert(k,m.object)
end

j(
if k[2]then k
elseif k[1]then k[1]
else nil
)
end

d(function()
local k:K?=g()


for l,m in i do
if l==k then continue end

m.present(false)

if m.delay==0 then
m.destroy()
i[l]=nil
else
if m.timeout==nil then
m.timeout=e(m.delay,function()
m.destroy()
i[l]=nil
update_output()
end)
end
end
end


if k~=nil then
local l=i[k]

if l then
l.present(true)

if l.timeout then
l.timeout.cancel=true
l.timeout=nil
end
else
local m=h[k]

if m~=nil then
if type(m)~="function"then
error("map must map a value to a function",0)
end

local n=c(false)

local o=nil::number?
local p,q=b(function()
local p,q=m(n)
o=q
return p
end)

n(true)

i[k]={
destroy=p,
object=q,
delay=o or 0,
present=n,
timeout=nil
}
end
end
end

update_output()
end)

return j
end

local function switch<K,Obj>(g:Source__DARKLUA_TYPE_aJ<K>):(map:Map__DARKLUA_TYPE_aI<K,Component__DARKLUA_TYPE_aK<Obj>>)->Source__DARKLUA_TYPE_aJ<nil|Obj|Array__DARKLUA_TYPE_aH<Obj>>
return function(h)
return switch_map(g,h)
end
end

return switch end function a.T():typeof(__modImpl())local b=a.cache.T if not b then b={c=__modImpl()}a.cache.T=b end return b.c end end do local function __modImpl()

local b=a.K()
local c=a.M()
local d=a.L()a.O()

local e=a.T()




local function show<T,Obj>(
g:Source__DARKLUA_TYPE_aM<T?>,
h:(Source__DARKLUA_TYPE_aM<T>,Source__DARKLUA_TYPE_aM<boolean>)->(Obj,...number),
i:((Source__DARKLUA_TYPE_aM<boolean>)->(Obj,...number))?
):Source__DARKLUA_TYPE_aM<nil|Obj|Array__DARKLUA_TYPE_aL<Obj>>
local j=b()

d(function()
local k=g()
if k then
j(k)
end
end)

local k=c(function()
return not not g()
end)

return e(k){
[true]=function(l)
return h(j,l)
end,
[false]=i
}
end

return show end function a.U():typeof(__modImpl())local b=a.cache.U if not b then b={c=__modImpl()}a.cache.U=b end return b.c end end do local function __modImpl()a.z()


local b=a.C()
local c=a.K()
local d=a.L()
local e=a.S()()





local function indexes<K,V,Obj>(
g:Source__DARKLUA_TYPE_aP<Map__DARKLUA_TYPE_aO<K,V>>,
h:(Source__DARKLUA_TYPE_aP<V>,K,Source__DARKLUA_TYPE_aP<boolean>)->(Obj,...number)
):Source__DARKLUA_TYPE_aP<Array__DARKLUA_TYPE_aN<Obj>>
local i=0
local j={}::Map__DARKLUA_TYPE_aO<K,{
destroy:()->(),
object:Obj,
value:V?,
value_source:(V?)->V,
count:number,
delay:number,
present:(boolean?)->boolean,
timeout:{cancel:boolean}?,
}>

local k=c({}::Array__DARKLUA_TYPE_aN<Obj>)
local function update_output()
local l=table.create(4)

for m,n in j do
table.insert(l,n.object)
end

k(l)
end

d(function()
local l=g()

local m=i
i+=1

local n=false


for o,p in l do
local q=j[o]

if q==nil then
local r=c(p)
local s=c(false)

local t=nil::number?
local u,v=b(function()
local u,v=h(r,o,s)
t=v
return u
end)

s(true)

n=true

j[o]={
destroy=u,
object=v,
value=p,
value_source=r,
count=m,
delay=t or 0,
present=s,
timeout=nil,
}
else
q.count=m

if q.value~=p then
if q.timeout then
q.timeout.cancel=true
q.timeout=nil
q.present(true)
end

q.value=p
q.value_source(p)
end
end
end


for o,p in j do
if p.count<m then
p.present(false)

if p.delay==0 then
p.destroy()
j[o]=nil
n=true
else
p.value=nil
if p.timeout==nil then
p.timeout=e(p.delay,function()
p.destroy()
j[o]=nil
update_output()
end)
end
end
end
end

if n then
update_output()
end
end)

return k
end

return indexes end function a.V():typeof(__modImpl())local b=a.cache.V if not b then b={c=__modImpl()}a.cache.V=b end return b.c end end do local function __modImpl()

local b=a.z()
local c=a.C()
local d=a.K()
local e=a.L()
local g=a.S()()





local function values<K,V,Obj>(
h:Source__DARKLUA_TYPE_aS<Map__DARKLUA_TYPE_aR<K,V>>,
i:(V,Source__DARKLUA_TYPE_aS<K>,Source__DARKLUA_TYPE_aS<boolean>)->(Obj,...number)
):Source__DARKLUA_TYPE_aS<Array__DARKLUA_TYPE_aQ<Obj>>
local j=0
local k={}::Map__DARKLUA_TYPE_aR<V,{
destroy:()->(),
object:Obj,
index:K?,
index_source:(K?)->K,
count:number,
delay:number,
present:(boolean?)->boolean,
timeout:{cancel:boolean}?,
}>

local l=d({}::Array__DARKLUA_TYPE_aQ<Obj>)
local function update_output()
local m=table.create(4)

for n,o in k do
table.insert(m,o.object)
end

l(m)
end

e(function()
local m=h()

local n=j
j+=1

local o=false

if b.strict then
local p={}
for q,r in m do
if p[r]then
error("table source passed to `values()` contains duplicate values",0)
end
p[r]=true
end
end


for p,q in m do
local r=k[q]

if r==nil then
local s=d(p)
local t=d(false)

local u=nil::number?
local v,w=c(function()
local v,w=i(q,s,t)
u=w
return v
end)

t(true)

o=true

k[q]={
destroy=v,
object=w,
index=p,
index_source=s,
count=n,
delay=u or 0,
present=t,
timeout=nil,
}
else
r.count=n

if r.index~=p then
if r.timeout then
r.timeout.cancel=true
r.timeout=nil
r.present(true)
end

r.index=p
r.index_source(p)
end
end
end


for p,q in k do
if q.count<n then
q.present(false)

if q.delay==0 then
q.destroy()
k[p]=nil
o=true
else
q.index=nil
if q.timeout==nil then
q.timeout=g(q.delay,function()
q.destroy()
k[p]=nil
update_output()
end)
end
end
end
end

if o then
update_output()
end
end)

return l
end

return values end function a.W():typeof(__modImpl())local b=a.cache.W if not b then b={c=__modImpl()}a.cache.W=b end return b.c end end do local function __modImpl()

local b=a.A()


local c=b.create_node
local d=b.create_source_node
local e=b.assert_stable_scope
local g=b.evaluate_node
local h=b.update_descendants
local i=b.push_scope_as_child_of

local j=120
local k=10_000
































local l={
number=function(l)
return vector.create(l,0,0),vector.zero
end::TypeToVec6__DARKLUA_TYPE_aY<number>,

CFrame=function(l)
return l.Position,vector.create(l:ToEulerAnglesXYZ())
end::TypeToVec6__DARKLUA_TYPE_aY<CFrame>,

Color3=function(l)

return vector.create(l.R,l.G,l.B),vector.zero
end::TypeToVec6__DARKLUA_TYPE_aY<Color3>,

UDim=function(l)
return vector.create(l.Scale,l.Offset,0),vector.zero
end::TypeToVec6__DARKLUA_TYPE_aY<UDim>,

UDim2=function(l)
return vector.create(l.X.Scale,l.X.Offset,l.Y.Scale),vector.create(l.Y.Offset,0,0)
end::TypeToVec6__DARKLUA_TYPE_aY<UDim2>,

Vector2=function(l)
return vector.create(l.X,l.Y,0),vector.zero
end::TypeToVec6__DARKLUA_TYPE_aY<Vector2>,

Vector3=function(l)
return l,vector.zero
end::TypeToVec6__DARKLUA_TYPE_aY<Vector3>,

Rect=function(l)
return vector.create(l.Min.X,l.Min.Y,l.Max.X),vector.create(l.Max.Y,0,0)
end::TypeToVec6__DARKLUA_TYPE_aY<Rect>,

table=function(l)
return vector.create(l[1]or 0,l[2]or 0,l[3]or 0),vector.create(l[4]or 0,0,0)
end::TypeToVec6__DARKLUA_TYPE_aY<{number}>
}

local m={
number=function(m,n)
return m.X
end::Vec6ToType__DARKLUA_TYPE_aZ<number>,

CFrame=function(m,n)
return CFrame.new(m)*CFrame.fromEulerAnglesXYZ(n.X,n.Y,n.Z)
end::Vec6ToType__DARKLUA_TYPE_aZ<CFrame>,

Color3=function(m)
return Color3.new(math.clamp(m.X,0,1),math.clamp(m.Y,0,1),math.clamp(m.Z,0,1))
end::Vec6ToType__DARKLUA_TYPE_aZ<Color3>,

UDim=function(m)
return UDim.new(m.X,math.round(m.Y))
end::Vec6ToType__DARKLUA_TYPE_aZ<UDim>,

UDim2=function(m,n)
return UDim2.new(m.X,math.round(m.Y),m.Z,math.round(n.X))
end::Vec6ToType__DARKLUA_TYPE_aZ<UDim2>,

Vector2=function(m)
return Vector2.new(m.X,m.Y)
end::Vec6ToType__DARKLUA_TYPE_aZ<Vector2>,

Vector3=function(m)
return m
end::Vec6ToType__DARKLUA_TYPE_aZ<Vector3>,

Rect=function(m,n)
return Rect.new(m.X,m.Y,m.Z,n.X)
end::Vec6ToType__DARKLUA_TYPE_aZ<Rect>,

table=function(m,n)
return{m.X,m.Y,m.Z,n.X}
end::Vec6ToType__DARKLUA_TYPE_aZ<{number}>
}

local n={
__index=function(n,o:string)
error(`cannot spring type {o}`,0)
end
}

setmetatable(l,n)
setmetatable(m,n)



local o:{[SpringState__DARKLUA_TYPE_aW<unknown>]:SourceNode__DARKLUA_TYPE_aU<unknown>}={}
setmetatable(o::any,{__mode="v"})

local function spring<T>(p:()->T,q:number?,r:number?):(()->T,SpringSettings__DARKLUA_TYPE_aX<T>)
local s=e()


local t=2*math.pi/(q or 1)
local u=r or 1
local v=t^2
local w=2*t
local x=u*w



if x>j*2 then
error("spring damping too high, consider reducing damping or increasing period",0)
end

local y:SpringState__DARKLUA_TYPE_aW<T> ={
k=v,
c=x,

x0_123=vector.zero,
x_123=vector.zero,
x1_123=vector.zero,
v_123=vector.zero,

x0_456=vector.zero,
x_456=vector.zero,
x1_456=vector.zero,
v_456=vector.zero,

source_value=false::any,
}

local z=d(false::any)

local function updater_effect()
local A=p()
y.x1_123,y.x1_456=l[typeof(A)](A)
y.source_value=A
o[y]=z
return A
end

local A=c(s,updater_effect,false::any)
g(A)


y.x_123,y.x_456=y.x1_123,y.x1_456


z.cache=y.source_value

local B=function(B)
local C=B.position
local D=B.velocity
local E=B.impulse

if C then
local F,G=l[typeof(C)](C)
y.x_123,y.x_456=F,G
y.x0_123,y.x0_456=F,G
end

if D then
y.v_123,y.v_456=l[typeof(D)](D)
end

if E then
local F,G=l[typeof(E)](E)
y.v_123+=F
y.v_456+=G
end


o[y]=z
end::SpringSettings__DARKLUA_TYPE_aX<T>

return function(...)
if select("#",...)==0 then
i(z)
return z.cache
end


local C=...::T
y.x_123,y.x_456=l[typeof(C)](C)


y.v_123=vector.zero
y.v_456=vector.zero


o[y]=z


z.cache=C

return C
end,B
end


local function get_min_step(p:number):number
return p/k
end
local function get_min_vector_step(p:vector):vector
return vector.create(
get_min_step(p.x),
get_min_step(p.y),
get_min_step(p.z)
)
end

local function step_springs(p:number)
for q in o do
local r=q.k
local s=q.c
local t,u=q.x_123,q.x_456
local v,w=q.x1_123,q.x1_456
local x,y=q.v_123,q.v_456


local z=t-v
local A=u-w


local B=z*-r
local C=A*-r


local D=x*-s
local E=y*-s


local F=(B+D)
local G=(C+E)


local H=x+F*p
local I=y+G*p


local J=t+H*p
local K=u+I*p

q.x_123,q.x_456=J,K
q.v_123,q.v_456=H,I
end
end

local function update_spring_sources()
for p,q in o do
local r,s=p.x0_123,p.x0_456
local t,u=p.x_123,p.x_456
local v,w=p.x1_123,p.x1_456
local x,y=p.v_123,p.v_456

local z=vector.abs(get_min_vector_step(r-v))
local A=vector.abs(get_min_vector_step(s-w))

if

vector.max(vector.abs(t-v),z)==z
and vector.max(vector.abs(u-w),A)==A


and vector.max(vector.abs(x/10),z)==z
and vector.max(vector.abs(y/10),A)==A
then
o[p]=nil
q.cache=p.source_value
else
q.cache=m[typeof(p.source_value)](t,u)
end

h(q)
end
end

return function()
local p=0

return spring,function(q:number)
p+=q

while p>1/j do
p-=1/j
step_springs(1/j)
end

update_spring_sources()
end
end end function a.X():typeof(__modImpl())local b=a.cache.X if not b then b={c=__modImpl()}a.cache.X=b end return b.c end end do local function __modImpl()

local b=a.F()()
local c=a.N()

local function changed<T>(d:string,e:(T)->())
return b(function(g)
local h=g:GetPropertyChangedSignal(d):Connect(function()
e((g::any)[d])
end)

c(function()
h:Disconnect()
end)

e((g::any)[d])
end)
end

return changed end function a.Y():typeof(__modImpl())local b=a.cache.Y if not b then b={c=__modImpl()}a.cache.Y=b end return b.c end end do local function __modImpl()

local b={major=0,minor=4,patch=1}

local c=a.B()a.C()

local d=a.H()
local e=a.J()
local g=a.G()
local h=a.K()
local i=a.L()
local j=a.M()
local k=a.N()
local l=a.O()
local m=a.P()
local n=a.Q()
local o=a.R()
local p=a.T()
local q=a.U()
local r=a.V()
local s=a.W()
local t,u=a.X()()
local v=a.F()()
local w=a.Y()local
x, y=a.S()()
local z=a.z()






local function step(A:number)
if game then debug.profilebegin"VIDE STEP"end

if game then debug.profilebegin"VIDE SPRING"end
u(A)
if game then debug.profileend()end

if game then debug.profilebegin"VIDE SCHEDULER"end
y(A)
if game then debug.profileend()end

if game then debug.profileend()end
end

local A=game and game:GetService"RunService".Heartbeat:Connect(function(A:number)
task.defer(step,A)
end)

local B={
version=b,


root=c,

mount=d,
create=e,
source=h,
effect=i,
derive=j,
switch=p,
show=q,
indexes=r,
values=s,


cleanup=k,
untrack=l,
read=m,
batch=n,
context=o,


spring=t,


action=v,
changed=w,


strict=(nil::any)::boolean,
defaults=(nil::any)::boolean,
defer_nested_properties=(nil::any)::boolean,


apply=function(B:Instance)
return function(C:{[any]:any})
g(B,C)
return B
end
end,


step=function(B:number)
if A then
A:Disconnect()
A=nil
end
step(B)
end
}

setmetatable(B::any,{
__index=function(C,D:unknown):()
if z[D]==nil then
error(`{tostring(D)} is not a valid member of vide`,0)
else
return z[D]
end
end,

__newindex=function(C,D:unknown,E:unknown)
if z[D]==nil then
error(`{tostring(D)} is not a valid member of vide, 0`)
else
z[D]=E
end
end
})

return B end function a.Z():typeof(__modImpl())local b=a.cache.Z if not b then b={c=__modImpl()}a.cache.Z=b end return b.c end end do local function __modImpl()

local b=a.Z()






return b end function a._():typeof(__modImpl())local b=a.cache._ if not b then b={c=__modImpl()}a.cache._=b end return b.c end end do local function __modImpl()

local b=a._()

local c=b.read



local d=b.context(function()
return 1
end::()->number)


local function fade(e:(number|(()->number))?):()->number
local g=d()
return function()
local h=c(e)or 0
return 1-(1-h)*g()
end
end

return{
opacity=d,
fade=fade,
}end function a.aa():typeof(__modImpl())local b=a.cache.aa if not b then b={c=__modImpl()}a.cache.aa=b end return b.c end end do local function __modImpl()

local b=a.aa()
local c=a._()

local d=c.create
















return function(e:Background__DARKLUA_TYPE_a8)
return d"Frame"{
Size=e.size,
BackgroundColor3=e.color,
BackgroundTransparency=b.fade(e.transparency),
Position=e.position,
AnchorPoint=e.anchor,
AutomaticSize=e.auto,
LayoutOrder=e.order,
ZIndex=e.zindex,
Visible=e.visible,

AutoLocalize=false,

unpack(e),
}
end end function a.ab():typeof(__modImpl())local b=a.cache.ab if not b then b={c=__modImpl()}a.cache.ab=b end return b.c end end do local function __modImpl()

local b=a._()

local c=b.create















return function(d:Container__DARKLUA_TYPE_ba)
return c"Frame"{
Size=d.size,
Position=d.position,
AnchorPoint=d.anchor,
AutomaticSize=d.auto,
LayoutOrder=d.order,
ZIndex=d.zindex,
ClipsDescendants=d.clip,
Visible=d.visible,

AutoLocalize=false,
BackgroundTransparency=1,

unpack(d),
}
end end function a.ac():typeof(__modImpl())local b=a.cache.ac if not b then b={c=__modImpl()}a.cache.ac=b end return b.c end end do local function __modImpl()

local b=a._()

local c=b.create

return function(d:number|(()->number))
return c"UICorner"{
CornerRadius=function()
return UDim.new(0,b.read(d))
end,
}
end end function a.ad():typeof(__modImpl())local b=a.cache.ad if not b then b={c=__modImpl()}a.cache.ad=b end return b.c end end do local function __modImpl()

local b=a._()

local c=b.effect
local d=b.source
local e=b.read
local g=b.cleanup



local h=Vector2.new(1920,1080)
const i=0.5
local j=0.5

local k=d(1)
local l=d(Vector2.new(0,0))

local function modify_scale(m:number):number
return math.max(m,i)
end

local function convert(m:number,n:Mode__DARKLUA_TYPE_bb?):number
return if n=="even"
then math.round(m*k()*0.5)*2
elseif n=="scale"then m*k()
elseif n=="floor"then math.floor(m*k())
elseif n=="ceil"then math.ceil(m*k())
else math.round(m*k())
end

local function px_raw<T>(m:T|(()->T),n:(Mode__DARKLUA_TYPE_bb?)|(()->Mode__DARKLUA_TYPE_bb?)):T
local o,p=e(m),e(n)

if typeof(o)=="number"then
return convert(o,p)::any
elseif typeof(o)=="UDim"then
return UDim.new(o.Scale,convert(o.Offset,p))::any
elseif typeof(o)=="UDim2"then
return UDim2.new(
o.X.Scale,
convert(o.X.Offset,p),
o.Y.Scale,
convert(o.Y.Offset,p)
)::any
else
error"px: unsupported type"
end
end

local function px<T>(m:T|(()->T),n:(Mode__DARKLUA_TYPE_bb?)|(()->Mode__DARKLUA_TYPE_bb?)):()->T
return function()
return px_raw(m,n)
end
end

local function mount()
c(function()
local m=l()
local n=math.log(m.X/h.X,2)
local o=math.log(m.Y/h.Y,2)

k(modify_scale(2^math.lerp(n,o,j)))
end)


local m=d(workspace.CurrentCamera)
g(workspace:GetPropertyChangedSignal"CurrentCamera":Connect(function()
m(workspace.CurrentCamera)
end))

c(function()
local n=m()
if n==nil then
return
end

l(n.ViewportSize)
g(n:GetPropertyChangedSignal"ViewportSize":Connect(function()
l(n.ViewportSize)
end))
end)
end

return setmetatable({mount=mount,convert=convert,get=px_raw,viewport=l},{
__call=function<T>(m,n:T|(()->T),o:(Mode__DARKLUA_TYPE_bb?)|(()->Mode__DARKLUA_TYPE_bb?)):()->T
return px(n,o)
end,
})end function a.ae():typeof(__modImpl())local b=a.cache.ae if not b then b={c=__modImpl()}a.cache.ae=b end return b.c end end do local function __modImpl()a.x()



local function text_color(b:Theme__DARKLUA_TYPE_ac,c:TextStyle__DARKLUA_TYPE_ah)
return if c=="normal"
then b.text
elseif c=="error"then b.error
elseif c=="subtext"then b.subtext
elseif c=="bg"then b.background
elseif c=="highlight"then b.highlight
else b.text
end


local function border(b:Theme__DARKLUA_TYPE_ac)
return b.surface:Lerp(b.text,0.15)
end

local b={
mocha={
background=Color3.fromRGB(30,30,46),
surface=Color3.fromRGB(49,50,68),
text=Color3.fromRGB(205,214,244),
subtext=Color3.fromRGB(166,173,200),
highlight=Color3.fromRGB(137,180,250),
success=Color3.fromRGB(166,227,161),
error=Color3.fromRGB(243,139,168),
}::Theme__DARKLUA_TYPE_ac,
macchiato={
background=Color3.fromRGB(36,39,58),
surface=Color3.fromRGB(54,58,79),
text=Color3.fromRGB(202,211,245),
subtext=Color3.fromRGB(165,173,203),
highlight=Color3.fromRGB(138,173,244),
success=Color3.fromRGB(166,218,149),
error=Color3.fromRGB(237,135,150),
}::Theme__DARKLUA_TYPE_ac,
frappe={
background=Color3.fromRGB(48,52,70),
surface=Color3.fromRGB(65,69,89),
text=Color3.fromRGB(198,208,245),
subtext=Color3.fromRGB(165,173,206),
highlight=Color3.fromRGB(140,170,238),
success=Color3.fromRGB(166,209,137),
error=Color3.fromRGB(231,130,132),
}::Theme__DARKLUA_TYPE_ac,
latte={
background=Color3.fromRGB(230,233,239),
surface=Color3.fromRGB(220,224,232),
text=Color3.fromRGB(76,79,105),
subtext=Color3.fromRGB(92,95,119),
highlight=Color3.fromRGB(30,102,245),
success=Color3.fromRGB(64,160,43),
error=Color3.fromRGB(210,15,57),
}::Theme__DARKLUA_TYPE_ac,
roblox={
background=Color3.fromRGB(17,18,22),
surface=Color3.fromRGB(31,32,36),
text=Color3.fromRGB(255,255,255),
subtext=Color3.fromRGB(187,188,190),
highlight=Color3.fromRGB(51,95,255),
success=Color3.fromRGB(57,197,130),
error=Color3.fromRGB(240,68,51),
}::Theme__DARKLUA_TYPE_ac,
}

return{
text_color=text_color,
border=border,
themes=b,
}end function a.af():typeof(__modImpl())local b=a.cache.af if not b then b={c=__modImpl()}a.cache.af=b end return b.c end end do local function __modImpl()

local b=a.af()a.x()

local c=a._()

local d=c.source


local e=16

local g=d(e)

return{
opened=d(false),
focused=d(false),
logs=d({}::{Log__DARKLUA_TYPE_ag}),


activation_keys=d{Enum.KeyCode.F2},
hide_on_lost_focus=d(true),
theme=d(b.themes.mocha),
font=d(Font.fromId(16658246179)),
transparency=d(0.1),
format_date=d(function(h:Log__DARKLUA_TYPE_ag):string
local i=DateTime.fromUnixTimestamp(h.response.timestamp):FormatLocalTime("LT","en-us")
local j=i:split" "
return`<b>{j[1]}</b> {j[2]}`
end),
visible_suggestions=d(5),
max_suggestions=d(50),

header_title=d"Centurion",
header_icon=d"rbxassetid://115292290730914",
clear_button=d(false),

text_size=g,
subtext_size=d(13),


text_scale=function():number
return g()/e
end,

anchor=d(Vector2.new(0.5,0)),
position=d(UDim2.new(0.5,0,0,0)),
width=d(UDim.new(0,1000)),
display_order=d(1000),
}end function a.ag():typeof(__modImpl())local b=a.cache.ag if not b then b={c=__modImpl()}a.cache.ag=b end return b.c end end do local function __modImpl()

local b=a.aa()
local c=a.ae()
local d=a.ag()
local e=a.af()
local g=a._()

local h=g.create










return function(i:Divider__DARKLUA_TYPE_bd?)
return h"Frame"{
Size=c(UDim2.fromOffset(0,1)),
BackgroundColor3=function()
return e.border(d.theme())
end,
BackgroundTransparency=b.fade(),
BorderSizePixel=0,
LayoutOrder=i and i.order,
Visible=i and i.visible,
}
end end function a.ah():typeof(__modImpl())local b=a.cache.ah if not b then b={c=__modImpl()}a.cache.ah=b end return b.c end end do local function __modImpl()

local b=a.ae()
local c=a._()

local d=c.create
local e=c.effect
local g=c.source
local h=c.read

return function()
local i=g(UDim.new())

local j:UIListLayout=d"UIListLayout"{
SortOrder=Enum.SortOrder.LayoutOrder,
Padding=b(i),
}
local k={j}
local l={}

function l.row(m)
j.FillDirection=Enum.FillDirection.Vertical
return m
end

function l.column(m)
j.FillDirection=Enum.FillDirection.Horizontal
return m
end

function l.name(m)
j.SortOrder=Enum.SortOrder.Name
return m
end

function l.none(m,n:"horizontal"|"vertical"?)
if n~="vertical"then
j.HorizontalFlex=Enum.UIFlexAlignment.None
end
if n~="horizontal"then
j.VerticalFlex=Enum.UIFlexAlignment.None
end
return m
end

function l.even(m,n:"horizontal"|"vertical"?)
if n~="vertical"then
j.HorizontalFlex=Enum.UIFlexAlignment.SpaceEvenly
end
if n~="horizontal"then
j.VerticalFlex=Enum.UIFlexAlignment.SpaceEvenly
end
return m
end

function l.around(m,n:"horizontal"|"vertical"?)
if n~="vertical"then
j.HorizontalFlex=Enum.UIFlexAlignment.SpaceAround
end
if n~="horizontal"then
j.VerticalFlex=Enum.UIFlexAlignment.SpaceAround
end
return m
end

function l.between(m,n:"horizontal"|"vertical"?)
if n~="vertical"then
j.HorizontalFlex=Enum.UIFlexAlignment.SpaceBetween
end
if n~="horizontal"then
j.VerticalFlex=Enum.UIFlexAlignment.SpaceBetween
end
return m
end

function l.fill(m,n:"horizontal"|"vertical")
if n~="vertical"then
j.HorizontalFlex=Enum.UIFlexAlignment.Fill
end
if n~="horizontal"then
j.VerticalFlex=Enum.UIFlexAlignment.Fill
end
return m
end

function l.horizontal(m,n:"left"|"right"|"center")
j.HorizontalAlignment=if n=="left"
then Enum.HorizontalAlignment.Left
elseif n=="right"then Enum.HorizontalAlignment.Right
else Enum.HorizontalAlignment.Center
return m
end

function l.vertical(m,n:"top"|"bottom"|"center")
j.VerticalAlignment=if n=="top"
then Enum.VerticalAlignment.Top
elseif n=="bottom"then Enum.VerticalAlignment.Bottom
else Enum.VerticalAlignment.Center
return m
end

function l.gap(m,n:number|(()->number))
e(function()
i(UDim.new(0,h(n)))
end)
return m
end

return setmetatable(k,{__index=l})
end end function a.ai():typeof(__modImpl())local b=a.cache.ai if not b then b={c=__modImpl()}a.cache.ai=b end return b.c end end do local function __modImpl()

local b=game:GetService"UserInputService"

local c=a._()

local d=c.cleanup
local e=c.source



local function name(g:Enum.KeyCode):string
local h=b:GetStringForKeyCode(g)
if h==""then
h=g.Name
end
return(h:gsub("^Button",""))
end





local function images():(key:Enum.KeyCode)->string
local g=e(0)
local function changed()
g(g()+1)
end

d(b.GamepadConnected:Connect(changed))
d(b.GamepadDisconnected:Connect(changed))
d(b.LastInputTypeChanged:Connect(changed))

return function(h)
g()
return b:GetImageForKeyCode(h)
end
end

return{
name=name,
images=images,
}end function a.aj():typeof(__modImpl())local b=a.cache.aj if not b then b={c=__modImpl()}a.cache.aj=b end return b.c end end do local function __modImpl()

local b=a.aa()
local c=a._()

local d=c.create













return function(e:Image__DARKLUA_TYPE_bf)
return d"ImageLabel"{
Image=e.image,
Size=e.size,
ImageColor3=e.color,
ImageTransparency=b.fade(e.transparency),
LayoutOrder=e.order,
Visible=e.visible,
ScaleType=Enum.ScaleType.Fit,

AutoLocalize=false,
BackgroundTransparency=1,

unpack(e),
}
end end function a.ak():typeof(__modImpl())local b=a.cache.ak if not b then b={c=__modImpl()}a.cache.ak=b end return b.c end end do local function __modImpl()

local b=a.aa()
local c=a.ae()
local d=a.ag()
local e=a.af()a.x()

local g=a._()

local h=g.create
local i=g.read::(<T>(()->T)->T)&(<T>(T)->T)






















return function(j:Text__DARKLUA_TYPE_bh)
return h"TextLabel"{
Size=j.size,
AutomaticSize=j.auto,
LayoutOrder=j.order,

Text=j.text,
TextSize=j.text_size or c(d.text_size),
TextTransparency=b.fade(j.transparency),
TextColor3=function()
if j.color then
return i(j.color)
end
return e.text_color(d.theme(),j.text_style and i(j.text_style)or"normal")
end,
FontFace=function()
local k:Font=d.font()
local l=i(j.weight)or Enum.FontWeight.Regular
return Font.new(k.Family,l)
end,
TextWrapped=j.wrapped,
TextXAlignment=j.xalignment,
RichText=j.rich_text,
ZIndex=j.zindex,

AutoLocalize=false,
BackgroundTransparency=1,

unpack(j),
}
end end function a.al():typeof(__modImpl())local b=a.cache.al if not b then b={c=__modImpl()}a.cache.al=b end return b.c end end do local function __modImpl()

local b=a.aj()
local c=a.ac()
local d=a.ak()
local e=a.ae()
local g=a.ag()
local h=a.al()
local i=a._()

local j=i.show









return function(k:ButtonIcon__DARKLUA_TYPE_bj)
local l=b.images()

local function icon()
return l(k.key)
end

return c{
auto="XY",
order=k.order,

j(function()
return icon()~=""
end,function()
return d{
image=icon,


size=e(function()
local m=g.subtext_size()+2
return UDim2.fromOffset(m,m)
end),
color=function()
return g.theme().text
end,
}
end,function()

return h{
auto="XY",
text=b.name(k.key),
text_size=e(g.subtext_size),
weight=Enum.FontWeight.Bold,
}
end),
}
end end function a.am():typeof(__modImpl())local b=a.cache.am if not b then b={c=__modImpl()}a.cache.am=b end return b.c end end do local function __modImpl()

local b=a._()

local c=b.create
local d=b.read












local function padding(e:number|(()->number|Padding__DARKLUA_TYPE_bl))
if typeof(e)=="number"or typeof(e)=="function"then
return c"UIPadding"{
PaddingLeft=function()
return UDim.new(0,d(e))
end,
PaddingRight=function()
return UDim.new(0,d(e))
end,
PaddingTop=function()
return UDim.new(0,d(e))
end,
PaddingBottom=function()
return UDim.new(0,d(e))
end,
}
end

local g=e.padding or 0
local h=e.x or g
local i=e.y or g
local j=e.left or h
local k=e.right or h
local l=e.top or i
local m=e.bottom or i

return c"UIPadding"{
PaddingLeft=function()
return UDim.new(0,d(j))
end,
PaddingRight=function()
return UDim.new(0,d(k))
end,
PaddingTop=function()
return UDim.new(0,d(l))
end,
PaddingBottom=function()
return UDim.new(0,d(m))
end,
}
end

return padding end function a.an():typeof(__modImpl())local b=a.cache.an if not b then b={c=__modImpl()}a.cache.an=b end return b.c end end do local function __modImpl()

local b=game:GetService"UserInputService"

local c=a._()

local d=c.cleanup
local e=c.source

local function preferred_input():()->Enum.PreferredInput
local g=e(b.PreferredInput)
d(b:GetPropertyChangedSignal"PreferredInput":Connect(function()
g(b.PreferredInput)
end))
return g
end

return preferred_input end function a.ao():typeof(__modImpl())local b=a.cache.ao if not b then b={c=__modImpl()}a.cache.ao=b end return b.c end end do local function __modImpl()

local b=a.ab()
local c=a.am()
local d=a.ac()
local e=a.ad()
local g=a.ai()
local h=a.ak()
local i=a.an()
local j=a.ao()
local k=a.ae()
local l=a.ag()
local m=a.al()
local n=a.af()
local o=a._()

local p=o.create
local q=o.show
local r=o.source








local s:{[string]:string}={
Backquote="`",
Tilde="~",
Semicolon=";",
Quote="'",
Slash="/",
BackSlash="\\",
Comma=",",
Period=".",
Minus="-",
Equals="=",
LeftBracket="[",
RightBracket="]",
}

local function key_label(t:Enum.KeyCode):string
return s[t.Name]or t.Name
end

local function text_button(t:{order:number,label:string,on_activated:()->()})
local u=r(false)

return p"TextButton"{
AutomaticSize=Enum.AutomaticSize.XY,
AutoButtonColor=false,
BackgroundTransparency=1,
LayoutOrder=t.order,
Text="",

Activated=t.on_activated,
MouseEnter=function()
u(true)
end,
MouseLeave=function()
u(false)
end,

m{
auto="XY",
text=t.label,
text_size=k(l.subtext_size),
text_style=function()
return if u()then"highlight"else"subtext"
end,
weight=Enum.FontWeight.Bold,
},
}
end

local function header(t:Header__DARKLUA_TYPE_bm)
local u=j()

local function show_clear()
return l.clear_button()and#l.logs()>0
end

local function show_hint()
if u()==Enum.PreferredInput.Gamepad then
return true
end
return u()==Enum.PreferredInput.KeyboardAndMouse and#l.activation_keys()>0
end


local function show_close()
return u()==Enum.PreferredInput.Touch
end

return d{
size=k(UDim2.new(1,0,0,23)),
order=t.order,

i{x=k(8)},
g():column():vertical"center":between"horizontal",

d{
auto="XY",
order=1,

g():column():vertical"center":gap(5),

h{
image=l.header_icon,
size=k(function()
return UDim2.fromOffset(l.subtext_size(),l.subtext_size())
end),
color=function()
return l.theme().highlight
end,
visible=function()
return l.header_icon()~=""
end,
order=1,
},

m{
auto="XY",
order=2,
text=l.header_title,
text_size=k(l.subtext_size),
text_style="subtext",
weight=Enum.FontWeight.Bold,
},
},

d{
auto="XY",
order=2,

g():column():vertical"center":gap(8),


q(show_clear,function()
return text_button{order=1,label="Clear",on_activated=t.on_clear}
end),


q(function()
return show_clear()and(show_hint()or show_close())
end,function()
return b{
order=2,
size=k(function()
return UDim2.fromOffset(1,l.subtext_size())
end),
color=function()
return n.border(l.theme())
end,
}
end),

q(show_hint,function()
return d{
auto="XY",
order=3,

g():column():vertical"center":gap(4),


q(function()
return u()==Enum.PreferredInput.Gamepad
end,function()
return c{key=Enum.KeyCode.ButtonB,order=1}
end,function()
return b{
auto="XY",
order=1,
color=function()
return l.theme().surface
end,

e(k(4)),
i{x=k(4),y=k(1)},

m{
auto="XY",
text=function()
return#l.activation_keys()>0 and key_label(l.activation_keys()[1])or""
end,
text_size=k(l.subtext_size),
weight=Enum.FontWeight.Bold,
},
}
end),

m{
auto="XY",
order=2,
text="to close",
text_size=k(l.subtext_size),
text_style="subtext",
},
}
end),

q(show_close,function()
return text_button{order=4,label="Close",on_activated=t.on_close}
end),
},
}
end

return header end function a.ap():typeof(__modImpl())local b=a.cache.ap if not b then b={c=__modImpl()}a.cache.ap=b end return b.c end end do local function __modImpl()


local b=a.s()a.x()




local function is_valid(c:Player,d:string,e:Argument__DARKLUA_TYPE_I):boolean

local g,h=pcall(b.check_arg,c,e,d)
return g and h.success
end

local function classify(c:Player,d:string):{{span:vector,kind:Kind__DARKLUA_TYPE_bn}}
local e=b.resolve_command(d)
local g=e.tokens
local h=b.registry.commands

local i={}
local function add(j:Token__DARKLUA_TYPE_4,k:Kind__DARKLUA_TYPE_bn)
table.insert(i,{span=j.span,kind=k})
end

local j=e.name
local k=e.name_end

if not j then
for l,m in g do
add(m,"invalid")
end
return i
end

for l=1,k do
add(g[l],"command")
end

local l=h[j]
local m:{Argument__DARKLUA_TYPE_I}=if l.arguments then{l.arguments()}::{Argument__DARKLUA_TYPE_I}else{}

local n,o=b.assign_args(m,#g-k)
for p,q in m do
for r=n[p].first,n[p].last do
local s=g[k+r]
local t=d:sub(s.span.x,s.span.y)

if not is_valid(c,t,q)then
add(s,"invalid")
elseif t:match"^[\"']"then
add(s,"string")
else
add(s,"argument")
end
end
end



for p=k+o,#g do
add(g[p],"invalid")
end

if e.unclosed_quote and#i>0 then
i[#i].kind="invalid"
end

return i
end


local function highlight(c:Player,d:string,e:Theme__DARKLUA_TYPE_ac):{TextSegment__DARKLUA_TYPE_ai}
local g:{[Kind__DARKLUA_TYPE_bn]:Color3}={
command=e.highlight,
argument=e.text,
string=e.success,
invalid=e.error,
}

local h:{TextSegment__DARKLUA_TYPE_ai}={}


local function gap(i:number,j:number)
if d:sub(i,j):find"%S"then
table.insert(h,{first=i,last=j,color=e.text})
end
end

local i=1
for j,k in classify(c,d)do
gap(i,k.span.x-1)
table.insert(h,{first=k.span.x,last=k.span.y,color=g[k.kind]})
i=k.span.y+1
end
gap(i,#d)

return h
end

return highlight end function a.aq():typeof(__modImpl())local b=a.cache.aq if not b then b={c=__modImpl()}a.cache.aq=b end return b.c end end do local function __modImpl()

local b=game:GetService"GuiService"
local c=game:GetService"UserInputService"

local d=a.aa()
local e=a.ae()
local g=a.ag()
local h=a.af()a.x()

local i=a._()

local j=i.create
local k=i.changed
local l=i.source
local m=i.effect
local n=i.read::(<T>(()->T)->T)&(<T>(T)->T)



































return function(o:TextBoxProps__DARKLUA_TYPE_bp)
local p=l""

local q=false

local function submit()
if o.enter then
o.enter(p())
end
end

local r:TextBox
r=j"TextBox"{
Size=function()
return UDim2.fromOffset(n(o.width)or 0,n(o.height)or 0)
end,
AutomaticSize=Enum.AutomaticSize.XY,

Text=o.text,
PlaceholderText=o.placeholder,
TextSize=o.text_size or e(g.text_size),
TextTransparency=d.fade(o.transparency),
TextColor3=function()
if o.color then
return n(o.color)
end
return h.text_color(g.theme(),o.text_style and n(o.text_style)or"normal")
end,
TextXAlignment=o.xalignment,
TextEditable=o.editable,
TextWrapped=o.wrapped,
MultiLine=o.multiline,
FontFace=function()
local s:Font=g.font()
local t=n(o.weight)or Enum.FontWeight.Regular
return Font.new(s.Family,t)
end,
RichText=o.rich_text,
PlaceholderColor3=function()
return g.theme().subtext
end,

BackgroundColor3=o.background_color,
BackgroundTransparency=o.background_transparency or 1,
AutoLocalize=false,

if o.update_text then k("Text",o.update_text)else nil,
k("Text",p),

Focused=function()
if not o.update_focused then
return
end
o.update_focused(true,false)
end,

FocusLost=function(s)
if q then
return
end
if o.update_focused then
o.update_focused(false,s)
end
if not s then
return
end
submit()
end,



ReturnPressedFromOnScreenKeyboard=if b:IsTenFootInterface()
then function()
if o.submit_on_keyboard_return~=false then
submit()
else

r:ReleaseFocus(false)
end
end
else nil,

unpack(o),
}


local function detach()
q=true
r:ReleaseFocus(false)
task.wait()
q=false
end

local function capture()
if r:IsFocused()then


if
c.OnScreenKeyboardVisible
or c.PreferredInput~=Enum.PreferredInput.Touch
then
return
end

detach()
end

if n(o.focused)then
r:CaptureFocus()
end
end

if o.bind_open_keyboard then
o.bind_open_keyboard(function()
task.defer(function()
if r:IsFocused()then
detach()
end
r:CaptureFocus()
end)
end)
end

if o.focused~=nil then
m(function()
local s=n(o.focused)
if r:IsFocused()==s then
return
end
task.defer(function()
if s then
capture()
else
r:ReleaseFocus(false)
end
end)
end)
end

return r
end end function a.ar():typeof(__modImpl())local b=a.cache.ar if not b then b={c=__modImpl()}a.cache.ar=b end return b.c end end do local function __modImpl()

local b=a.ab()
local c=a.ac()
local d=a.ad()
local e=a.aa()
local g=a.ai()
local h=a.an()
local i=a.ae()
local j=a.ag()
local k=a.al()
local l=a.ar()a.x()

local m=a._()

local n=m.action
local o=m.create
local p=m.changed
local q=m.cleanup
local r=m.effect
local s=m.indexes
local t=m.read
local u=m.source
local v=m.spring












local w=19
local x=4

local function gutter():number
return 12*j.text_scale()
end

local function entry(y:()->Log__DARKLUA_TYPE_ag,z:number,A:(command:string)->())
local B=u(false)


local C=v(function()
return 0
end,0.3)


if z==1 then
r(function()
y()
C(1)
end)
end

local function success()
return y().response.success
end

return b{
auto="Y",
size=UDim2.fromScale(1,0),
order=function()
return#j.logs()-z+1
end,

color=function()
return j.theme().error
end,
transparency=function()
return if success()then 1 else 0.88+0.12*C()
end,

d(i(4)),
h{
left=i(function()
return 5+12*C()
end),
right=i(5),
y=i(4),
},
g():row():fill"horizontal":gap(1),


o"TextButton"{
AutomaticSize=Enum.AutomaticSize.Y,
Size=UDim2.fromScale(1,0),
AutoButtonColor=false,
BackgroundTransparency=1,
LayoutOrder=1,
Text="",


Selectable=false,

Activated=function()
A(y().command)
end,
MouseEnter=function()
B(true)
end,
MouseLeave=function()
B(false)
end,

g():column():vertical"center":between"horizontal",

c{
auto="XY",
order=1,

g():column():vertical"center",

k{
size=i(function()
return UDim2.fromOffset(gutter(),0)
end),
auto="Y",
order=1,
text=">",
text_style=function()
return if success()then"highlight"else"error"
end,
weight=Enum.FontWeight.Bold,
xalignment=Enum.TextXAlignment.Left,
transparency=C,
},

k{
auto="XY",
order=2,
text=function()
return y().command
end,
text_style=function()
return if B()then"highlight"else"normal"
end,
weight=Enum.FontWeight.Bold,
xalignment=Enum.TextXAlignment.Left,
transparency=C,
},
},

k{
auto="XY",
order=2,
text=function()
return j.format_date()(y())or""
end,
text_size=i(j.subtext_size),
text_style="subtext",
rich_text=true,
transparency=function()

return C()+(1-C())*(if B()then 0 else 0.4)
end,
},
},

c{
auto="Y",
size=UDim2.fromScale(1,0),
order=2,

h{left=i(gutter)},

l{
text=function()
return y().response.message or"N/A"
end,
text_style=function()
return if success()then"normal"else"error"
end,
rich_text=true,
editable=false,
xalignment=Enum.TextXAlignment.Left,
wrapped=true,
transparency=C,


{
AutomaticSize=Enum.AutomaticSize.Y,
Size=UDim2.fromScale(1,0),
ClearTextOnFocus=false,
},
},
},
}
end

local function history(y:History__DARKLUA_TYPE_bq)
local z=u(0)
local A=u(false)
local B=i(function()
return w*j.text_scale()*(t(y.max_lines)::number)
end)

return o"ScrollingFrame"{
AutomaticCanvasSize=Enum.AutomaticSize.Y,
BackgroundTransparency=1,
BorderSizePixel=0,
CanvasSize=UDim2.new(1,0,0,0),
ScrollingDirection=Enum.ScrollingDirection.Y,
LayoutOrder=y.order,
Size=v(function()
local C=z()
if C==0 then
return UDim2.new()
end
C=math.min(C,B())+i.convert(x)
if y.max_height then
C=math.min(C,math.max(y.max_height(),0))
end
return UDim2.fromOffset(0,C)
end,0.1),



ScrollBarThickness=function()
return if z()==0 then 0 else i.get(3)
end,
ScrollBarImageColor3=function()
return j.theme().subtext
end,
ScrollBarImageTransparency=e.fade(v(function()
return if A()then 0 else 0.6
end,0.2)),
VerticalScrollBarInset=Enum.ScrollBarInset.ScrollBar,

MouseEnter=function()
A(true)
end,
MouseLeave=function()
A(false)
end,

h{x=i(4),top=i(x)},

o"UIListLayout"{
HorizontalFlex=Enum.UIFlexAlignment.Fill,
SortOrder=Enum.SortOrder.LayoutOrder,
Padding=i(UDim.new(0,x)),

p("AbsoluteContentSize",function(C:Vector2)
task.defer(z,C.Y)
end),
},


n(function(C:ScrollingFrame)
local D=true

local function bottom()
return math.max(C.AbsoluteCanvasSize.Y-C.AbsoluteWindowSize.Y,0)
end

q(C:GetPropertyChangedSignal"CanvasPosition":Connect(function()
D=C.CanvasPosition.Y>=bottom()-2
end))

local function follow()
if D then
C.CanvasPosition=Vector2.new(0,bottom())
end
end

q(C:GetPropertyChangedSignal"AbsoluteCanvasSize":Connect(follow))


q(C:GetPropertyChangedSignal"AbsoluteWindowSize":Connect(follow))


r(function()
j.logs()
D=true
C.CanvasPosition=Vector2.new(0,bottom())
end)
end),

s(j.logs,function(C:()->Log__DARKLUA_TYPE_ag,D:number)
return entry(C,D,y.on_select)
end),

unpack(y),
}
end

return history end function a.as():typeof(__modImpl())local b=a.cache.as if not b then b={c=__modImpl()}a.cache.as=b end return b.c end end do local function __modImpl()

local b=a.ac()
local c=a.al()a.x()

local d=a._()

local e=d.changed
local g=d.cleanup
local h=d.create
local i=d.effect
local j=d.indexes
local k=d.source
local l=d.untrack











local m=9










return function(n:SegmentedText__DARKLUA_TYPE_br)


local o=k(Vector2.zero)

local function fill():UDim2
return UDim2.fromOffset(o().X,o().Y)
end



local p:{[number]:()->number}={}
local q=k(0)



local function tint():ColorSequence?
q()
local r=n.segments()
local s=o().X
if#r==0 or s<=0 then
return nil
end

local t=r[1].color
local u={ColorSequenceKeypoint.new(0,t)}
local v=0
for w=2,#r do
local x=r[w]
local y=p[w]
if x.color==t or y==nil then
continue
end

if v==m then
break
end


local z=y()/s
local A=z+0.1/s
if z<=u[#u].Time or A>=1 then
continue
end
table.insert(u,ColorSequenceKeypoint.new(z,t))
table.insert(u,ColorSequenceKeypoint.new(A,x.color))
t=x.color
v+=1
end
table.insert(u,ColorSequenceKeypoint.new(1,t))

return ColorSequence.new(u)
end

if n.bind_tint then
n.bind_tint(tint)
end

return b{
size=UDim2.fromScale(1,1),
zindex=n.zindex,

{Interactable=false},
e("AbsoluteSize",function(r:Vector2)
task.defer(o,r)
end),

j(n.segments,function(r:()->TextSegment__DARKLUA_TYPE_ai,s:number)

local t=k(0)




local function pad():number
local u=r().first
return if u>1 and n.text():sub(u-1,u-1):match"%s"then 2 else 0
end

local function left():number
return t()-pad()
end

p[s]=left
q(l(q)+1)
g(function()
if p[s]==left then
p[s]=nil
q(l(q)+1)
end
end)

local u:TextLabel





local function measure()
u.Text=n.text():sub(1,r().first-1)
t(u.TextBounds.X)
end

u=c{
size=fill,
text="",
transparency=1,

{AncestryChanged=measure},

e("TextBounds",function(v:Vector2)
t(v.X)
end),
}
i(measure)

return{
u,

c{
size=fill,
text=function()
return n.text():sub(1,r().last)
end,
color=function()
return r().color
end,
xalignment=Enum.TextXAlignment.Left,

h"UIGradient"{
Transparency=function()
local v=o().X
if v<=0 or left()<=0 then
return NumberSequence.new(0)
end

local w=left()/v
local x=w+0.1/v
if x>=1 then
return NumberSequence.new(1)
end
return NumberSequence.new{
NumberSequenceKeypoint.new(0,1),
NumberSequenceKeypoint.new(w,1),
NumberSequenceKeypoint.new(x,0),
NumberSequenceKeypoint.new(1,0),
}
end,
},
},
}
end),
}
end end function a.at():typeof(__modImpl())local b=a.cache.at if not b then b={c=__modImpl()}a.cache.at=b end return b.c end end do local function __modImpl()

local b=a.aa()
local c=a.ae()
local d=a._()

local e=d.create








return function(g:Stroke__DARKLUA_TYPE_bt)
return e"UIStroke"{
ApplyStrokeMode=Enum.ApplyStrokeMode.Border,
Color=g.color,
Thickness=c(g.thickness or 1),
Transparency=b.fade(g.transparency),
}
end end function a.au():typeof(__modImpl())local b=a.cache.au if not b then b={c=__modImpl()}a.cache.au=b end return b.c end end do local function __modImpl()



local function escape(b:string):string
return(b:gsub("&","&amp;"):gsub("<","&lt;"):gsub(">","&gt;"):gsub('"',"&quot;"):gsub("'","&apos;"))
end

local function color(b:string,c:Color3):string
return`<font color="#{c:ToHex()}">{b}</font>`
end

return{
escape=escape,
color=color,
}end function a.av():typeof(__modImpl())local b=a.cache.av if not b then b={c=__modImpl()}a.cache.av=b end return b.c end end do local function __modImpl()

local b=game:GetService"UserInputService"

local c=a.ab()
local d=a.am()
local e=a.s()
local g=a.ac()
local h=a.ad()
local i=a.ah()
local j=a.aa()
local k=a.ai()
local l=a.an()
local m=a.ao()
local n=a.ae()
local o=a.av()
local p=a.ag()
local q=a.au()
local r=a.al()
local s=a.af()a.x()

local t=a._()

local u=t.action
local v=t.changed
local w=t.cleanup
local x=t.create
local y=t.derive
local z=t.effect
local A=t.indexes
local B=t.show
local C=t.source
local D=t.spring
local E=t.untrack

















local function format_argument(F:Argument__DARKLUA_TYPE_I):string
local G=`{F.name}: {F.type}`

local H=F.num_args
if H=="rest"then
G..="..."
elseif typeof(H)=="number"and H>1 then
G..=` x{H}`
end

return if F.optional then`[{G}]`else`<{G}>`
end


local function pill(F:{text:()->string,color:()->Color3,order:number?})
return c{
auto="XY",
order=F.order,
color=F.color,

h(n(4)),
l{x=n(4),y=n(2)},

r{
auto="XY",
text=F.text,
text_size=n(p.subtext_size),
text_style="bg",
weight=Enum.FontWeight.Bold,
},
}
end


local function highlighted_name(F:AnalysisSuggestion__DARKLUA_TYPE_ad):string
local G=F.name
local H=p.theme().highlight

local I={}
local J=1
for K,L in F.matches do
table.insert(I,o.escape(G:sub(J,L.x-1)))
table.insert(I,`<b>{o.color(o.escape(G:sub(L.x,L.y)),H)}</b>`)
J=L.y+1
end
table.insert(I,o.escape(G:sub(J)))

return table.concat(I)
end

local function suggestion_row(
F:()->AnalysisSuggestion__DARKLUA_TYPE_ad,
G:number,
H:Suggestions__DARKLUA_TYPE_bu,
I:Source__DARKLUA_TYPE_a4<{[number]:number}>
)
local function selected()
return H.selected_suggestion()==G
end
local J=C(false)


local K=C(0)
local L=C(0)

z(function()
local M=K()+L()+n.convert(10)
if E(I)[G]~=M then
local N=table.clone(E(I))
N[G]=M
I(N)
end
end)
w(function()
local M=table.clone(E(I))
M[G]=nil
I(M)
end)

return x"TextButton"{
AutomaticSize=Enum.AutomaticSize.XY,
AutoButtonColor=false,
BackgroundColor3=function()
return p.theme().surface
end,
BackgroundTransparency=j.fade(D(function()
if selected()then
return p.transparency()
elseif J()then
return 1-(1-p.transparency())*0.5
end
return 1
end,0.1)),
LayoutOrder=G,
Text="",


Selectable=false,

MouseEnter=function()
J(true)
end,
MouseLeave=function()
J(false)
end,
Activated=function()
H.on_select(F())
end,

h(n(4)),
l{x=n(5),y=n(3)},
k():column():vertical"center":between"horizontal",

g{
auto="XY",
order=1,

k():column():vertical"center",
v("AbsoluteSize",function(M:Vector2)
task.defer(K,M.X)
end),


r{
size=n(function()
return UDim2.fromOffset(12*p.text_scale(),0)
end),
auto="Y",
order=1,
text=">",
text_style="highlight",
weight=Enum.FontWeight.Bold,
xalignment=Enum.TextXAlignment.Left,
transparency=D(function()
return if selected()then 0 else 1
end,0.1),
},

r{
auto="XY",
order=2,
text=function()
return highlighted_name(F())
end,
rich_text=true,
text_style=function()
return if selected()then"normal"else"subtext"
end,
xalignment=Enum.TextXAlignment.Left,
},
},

B(function()
return F().description~=nil
end,function()
w(function()
L(0)
end)

return r{
auto="XY",
order=2,
text=function()
return F().description or""
end,
text_size=n(p.subtext_size),
text_style="subtext",
xalignment=Enum.TextXAlignment.Right,

l{left=n(28)},
v("AbsoluteSize",function(M:Vector2)
task.defer(L,M.X)
end),
}
end),
}
end



local F=400



local G=36
local H=44


local I=28

local J=0.35

local K=10




local function suggestion_chip(
L:()->AnalysisSuggestion__DARKLUA_TYPE_ad,
M:number,
N:Suggestions__DARKLUA_TYPE_bu,

O:Source__DARKLUA_TYPE_a4<number?>
)
local function selected()
return(O()or N.selected_suggestion())==M
end




local P:InputObject?
local Q=Vector2.zero
local R:{RBXScriptConnection}={}
local S:thread?
local T=false
local U=false

local function is_press(V:InputObject):boolean
return V.UserInputType==Enum.UserInputType.Touch or V.UserInputType==Enum.UserInputType.MouseButton1
end



local function is_current(V:InputObject,W:boolean):boolean
local X=P
if X==nil then
return false
end
if X.UserInputType==Enum.UserInputType.MouseButton1 then
return V.UserInputType
==(if W then Enum.UserInputType.MouseMovement else Enum.UserInputType.MouseButton1)
end
return V==X
end


local function stop_press():boolean
if S then
task.cancel(S)
S=nil
end
for V,W in R do
W:Disconnect()
end
table.clear(R)

local V=P~=nil
P=nil
if E(O)==M then
O(nil)
end
return V
end

local function end_press()
if stop_press()and N.on_release then
N.on_release()
end
end

w(function()

if stop_press()and N.on_release then
task.defer(N.on_release)
end
end)



return x"TextButton"{
AutomaticSize=Enum.AutomaticSize.X,
Size=function()
return UDim2.fromOffset(0,math.max(G,n.convert(39)))
end,
AutoButtonColor=false,
BackgroundTransparency=1,
LayoutOrder=M,
Text="",
Selectable=false,

Activated=function()
if T or U then
return
end
N.on_select(L())
end,
InputBegan=function(V:InputObject)
if not is_press(V)then
return
end
end_press()
P=V
T=false
U=false
Q=Vector2.new(V.Position.X,V.Position.Y)
if N.on_press then
N.on_press()
end

S=task.delay(J,function()
S=nil
T=true
O(M)
end)



table.insert(
R,
b.InputChanged:Connect(function(W:InputObject)
if U or not is_current(W,true)then
return
end

local X=Vector2.new(W.Position.X,W.Position.Y)-Q
if X.Magnitude>K then
U=true
if S then
task.cancel(S)
S=nil
end
end
end)
)
table.insert(
R,
b.InputEnded:Connect(function(W:InputObject)
if is_current(W,false)then
end_press()
end
end)
)
end,
InputEnded=function(V:InputObject)
if is_current(V,false)then
end_press()
end
end,


l{x=n(3)},

x"UISizeConstraint"{
MinSize=Vector2.new(H,0),
},

x"UIListLayout"{
FillDirection=Enum.FillDirection.Horizontal,
HorizontalAlignment=Enum.HorizontalAlignment.Center,
VerticalAlignment=Enum.VerticalAlignment.Center,
},

c{
auto="X",
size=function()
return UDim2.fromOffset(0,math.max(I,n.convert(31)))
end,
color=function()
return p.theme().surface
end,

transparency=D(function()
if selected()then
return p.transparency()
end
return 1-(1-p.transparency())*0.5
end,0.1),

h(n(6)),
l{x=n(10)},

q{
color=function()
return p.theme().highlight
end,
transparency=D(function()
return if selected()then 0.3 else 1
end,0.1),
},
x"UIListLayout"{
FillDirection=Enum.FillDirection.Horizontal,
VerticalAlignment=Enum.VerticalAlignment.Center,
},

r{
auto="XY",
text=function()
return highlighted_name(L())
end,
rich_text=true,
text_style=function()
return if selected()then"normal"else"subtext"
end,
},
},
}
end


local function button_hint(L:{Enum.KeyCode},M:string,N:number)
local O={}
for P,Q in L do
O[P]=d{key=Q,order=P}
end

return g{
auto="XY",
order=N,

k():column():vertical"center":gap(4),

g{
auto="XY",
order=1,

k():column():vertical"center",

O,
},

r{
auto="XY",
order=2,
text=M,
text_size=n(p.subtext_size),
text_style="subtext",
},
}
end

local function suggestions(L:Suggestions__DARKLUA_TYPE_bu)
local M=y(function()
local M=L.analysis()
if M.argument==nil or M.command==nil then
return nil
end

local N=e.registry.commands[M.command]
if N==nil or N.arguments==nil then
return nil
end

local O:{Argument__DARKLUA_TYPE_I}={N.arguments()}
return{
command=M.command,
description=N.description,
args=O,
index=M.argument.index,
}
end)

local N=y(function()
local N=M()
return N and N.args[N.index]
end)

local O=y(function()
return not L.analysis().result.success
end)

local P=y(function()
return#L.analysis().suggestions>0
end)

local Q=m()
local R=y(function()
return Q()==Enum.PreferredInput.Touch
end)
local S=y(function()
return P()and not R()
end)
local T=y(function()
return P()and R()
end)


local U=C(nil::number?)


local V=y(function():AnalysisSuggestion__DARKLUA_TYPE_ad?
if not T()then
return nil
end
local V=L.analysis().suggestions[U()or L.selected_suggestion()]
return if V and V.description then V else nil
end)


local W=y(function()
return O()or N()~=nil
end)


local X=C(true)



local Y:GuiObject?
local Z:GuiObject?
local _=C(0)




local aa:GuiObject?
local ab:GuiObject?
local ac=C(0)
local ad=C(0)

local ae=C(0)

local function measure()
local af:number?
local ag:number?
if Y and Z then

af=Y.AbsoluteSize.Y-Z.AbsoluteSize.Y
end
if Y then

local ah=0
if aa and aa.Visible then
ah+=aa.AbsoluteSize.Y
end
if ab and ab.Visible then
ah+=ab.AbsoluteSize.Y
end
ag=Y.AbsoluteSize.Y-ah
end


task.defer(function()
if af~=nil then
_(af)
end
if ag~=nil then
ae(ag)
end
end)
end

local function description_room():number
if L.max_height==nil then
return math.huge
end
return L.max_height()-ae()
end
local af=y(function()
return ac()<=description_room()
end)
local ag=y(function()
local ag=description_room()
if af()then
ag-=ac()
end
return ad()<=ag
end)







local function fitted(
ah:number,
ai:Source__DARKLUA_TYPE_a4<number>,
aj:()->boolean,
ak:(GuiObject?)->(),
al:{unknown},
am:(()->boolean)?
)
local function filled():boolean
return am==nil or am()
end

w(function()
ak(nil)
ai(0)
end)

return g{
auto=function()
return if filled()then"Y"else"XY"
end,
size=function()
return if filled()then UDim2.fromScale(1,0)else UDim2.new()
end,
order=ah,
visible=aj,

u(function(an:GuiObject)
ak(an)
w(an:GetPropertyChangedSignal"AbsoluteSize":Connect(measure))
end),

v("AbsoluteSize",function(an:Vector2)
task.defer(ai,an.Y)
end),

al,
}
end

return c{


auto=function()
return if R()then"Y"else"XY"
end,
size=function()
return if R()then UDim2.fromScale(1,0)else UDim2.new()
end,
order=L.order,
color=function()
return p.theme().background
end,
transparency=p.transparency,

h(n(6)),
q{
color=function()
return s.border(p.theme())
end,
},
x"UISizeConstraint"{
MinSize=function()
return Vector2.new(n.convert(213),0)
end,
},
k():row():fill"horizontal",
u(function(ah:Frame)
Y=ah
w(ah:GetPropertyChangedSignal"AbsoluteSize":Connect(measure))
end),


B(O,function()
return g{
auto="XY",
order=1,

l{x=n(8),y=n(5)},
k():column():vertical"center":gap(8),

pill{
order=1,
text=function()
return"error"
end,
color=function()
return p.theme().error
end,
},

r{
auto="XY",
order=2,
text=function()
return L.analysis().result.error or""
end,
text_size=n(p.subtext_size),
text_style="error",
xalignment=Enum.TextXAlignment.Left,
},
}
end),


B(N,function()
return g{
auto="XY",
order=2,

l{x=n(8),y=n(5)},
k():row():gap(4),

g{
auto=function()
return if R()then"Y"else"XY"
end,
size=function()
return if R()then UDim2.fromScale(1,0)else UDim2.new()
end,
order=1,

k():row(),

r{

auto=function()
return if R()then"Y"else"XY"
end,
size=function()
return if R()then UDim2.fromScale(1,0)else UDim2.new()
end,
wrapped=R,
order=1,
text=function()
local ah=M()
if not ah then
return""
end

local ai=p.theme()
local aj={`<b>{o.escape(ah.command)}</b>`}
for ak,al in ah.args do
local am=o.escape(format_argument(al))
table.insert(
aj,
if ak==ah.index
then`<b>{o.color(am,ai.highlight)}</b>`
else o.color(am,ai.subtext)
)
end
return table.concat(aj," ")
end,
rich_text=true,
text_size=n(p.subtext_size),
xalignment=Enum.TextXAlignment.Left,
},



B(function()
local ah=M()
return ah~=nil and ah.description~=nil
end,function()
return fitted(2,ad,ag,function(ah)
ab=ah
end,{
r{



auto=function()
return if R()then"Y"else"XY"
end,
size=function()
return if R()then UDim2.fromScale(1,0)else UDim2.new()
end,
text=function()
local ah=M()
return ah and ah.description or""
end,
wrapped=true,
text_size=n(p.subtext_size),
text_style="subtext",
xalignment=Enum.TextXAlignment.Left,

x"UISizeConstraint"{
MaxSize=function()
local ah=if R()
then math.huge
else n.convert(F)
return Vector2.new(ah,math.huge)
end,
},
},
},R)
end),
},

g{
auto="XY",
order=2,

k():column():vertical"center":gap(8),

pill{
order=1,
text=function()
return N()and N().type or""
end,
color=function()
return p.theme().highlight
end,
},

r{
auto="XY",
order=2,
text=function()
return N()and N().name or""
end,
weight=Enum.FontWeight.Bold,
xalignment=Enum.TextXAlignment.Left,
},

B(function()
return N()and N().description~=nil
end,function()
return r{
auto="XY",
order=3,
text=function()
return N()and N().description or""
end,
text_size=n(p.subtext_size),
text_style="subtext",
xalignment=Enum.TextXAlignment.Left,
}
end),
},
}
end),

i{
order=3,
visible=function()
return W()and P()
end,
},

B(S,function()
local ah=C(0)
local ai=C(false)
local aj=C({}::{[number]:number})

local ak=C(0)






local al=y(function()
return#L.analysis().suggestions
end)
local am=y(function()
local am={}
for an,ao in L.analysis().suggestions do
am[an]=ao.name
end
return table.concat(am,"\0")
end)


local function row_height()
return ah()/math.max(al(),1)
end

local function visible_height()
local an=math.min(ah(),row_height()*p.visible_suggestions())
local ao=row_height()
if L.max_height==nil or ao==0 then
return an
end


local ap=L.max_height()-_()-n.convert(6)
return math.min(an,math.max(math.floor(ap/ao),1)*ao)
end

z(function()
X(ak()>=ah()-visible_height()-1)
end)



local an=y(function()
local an=row_height()
if an==0 then
return 0
end

local ao=aj()
local ap=math.floor(ak()/an)+1
local aq=math.ceil((ak()+visible_height()-0.5)/an)

local ar=0
for as=ap,aq do
ar=math.max(ar,ao[as]or 0)
end
return math.ceil(ar)
end)
local ao=D(an,0.1,0.8)


local ap=C(true)
z(function()
if E(ap)and an()>0 and ao()>=an()-0.5 then
ap(false)
end
end)


local function content_width()
if ap()then
return ao()
end
return math.max(an(),ao())
end

return x"ScrollingFrame"{
AutomaticCanvasSize=Enum.AutomaticSize.Y,
BackgroundTransparency=1,
BorderSizePixel=0,
CanvasSize=UDim2.new(),
ScrollingDirection=Enum.ScrollingDirection.Y,
LayoutOrder=4,
Size=function()
return UDim2.fromOffset(content_width()+n.convert(6),visible_height()+n.convert(6))
end,


ScrollBarThickness=n(3),
ScrollBarImageColor3=function()
return p.theme().subtext
end,
ScrollBarImageTransparency=j.fade(D(function()
return if ai()then 0 else 0.6
end,0.2)),
VerticalScrollBarInset=Enum.ScrollBarInset.None,

MouseEnter=function()
ai(true)
end,
MouseLeave=function()
ai(false)
end,

v("CanvasPosition",function(aq:Vector2)
ak(aq.Y)
end),
u(function(aq:ScrollingFrame)
Z=aq
w(aq:GetPropertyChangedSignal"AbsoluteSize":Connect(measure))
w(function()
Z=nil
end)
end),

l(n(3)),

x"UIListLayout"{
HorizontalFlex=Enum.UIFlexAlignment.Fill,
SortOrder=Enum.SortOrder.LayoutOrder,

v("AbsoluteContentSize",function(aq:Vector2)
task.defer(ah,aq.Y)
end),
},


u(function(aq:ScrollingFrame)
z(function()

am()

local ar=row_height()
if ar==0 then
return
end



local as=(L.selected_suggestion()-1)*ar
local at=visible_height()
local au=aq.CanvasPosition.Y

if as<au then
au=as
elseif as+ar>au+at then
au=as+ar-at
end

aq.CanvasPosition=Vector2.new(0,au)
end)
end),

A(function()
return L.analysis().suggestions
end,function(aq:()->AnalysisSuggestion__DARKLUA_TYPE_ad,ar)
return suggestion_row(aq,ar,L,aj)
end),
}
end),

B(T,function()
local ah=C(0)


local ai=y(function()
local ai={}
for aj,ak in L.analysis().suggestions do
ai[aj]=ak.name
end
return table.concat(ai,"\0")
end)

return x"ScrollingFrame"{
AutomaticCanvasSize=Enum.AutomaticSize.X,
BackgroundTransparency=1,
BorderSizePixel=0,
CanvasSize=UDim2.new(),
ScrollingDirection=Enum.ScrollingDirection.X,
ScrollBarThickness=0,
LayoutOrder=4,
Size=function()
return UDim2.new(1,0,0,ah()+n.convert(8))
end,

l(n(4)),

x"UIListLayout"{
FillDirection=Enum.FillDirection.Horizontal,
SortOrder=Enum.SortOrder.LayoutOrder,
VerticalAlignment=Enum.VerticalAlignment.Center,

Padding=n(UDim.new(0,2)),

v("AbsoluteContentSize",function(aj:Vector2)
task.defer(ah,aj.Y)
end),
},

u(function(aj:ScrollingFrame)
z(function()
ai()
aj.CanvasPosition=Vector2.zero
end)
end),

A(function()
return L.analysis().suggestions
end,function(aj:()->AnalysisSuggestion__DARKLUA_TYPE_ad,ak)
return suggestion_chip(aj,ak,L,U)
end),


B(function()
return(L.analysis().hidden_suggestions or 0)>0
end,function()
return r{
auto="XY",

order=2147483647,
text=function()
return`+{L.analysis().hidden_suggestions} more`
end,
text_size=n(p.subtext_size),
text_style="subtext",

l{x=n(8)},
}
end),
}
end),

B(V,function()
return fitted(7,ac,af,function(ah)
aa=ah
end,{
l{x=n(8),top=n(1),bottom=n(6)},

r{
auto="Y",
size=UDim2.fromScale(1,0),
text=function()
local ah=V()
if not ah then
return""
end
local ai=o.color(`<b>{o.escape(ah.name)}</b>`,p.theme().text)
return`{ai}  {o.escape(ah.description or"")}`
end,
rich_text=true,
wrapped=true,
text_size=n(p.subtext_size),
text_style="subtext",
xalignment=Enum.TextXAlignment.Left,
},
})
end),

i{
order=5,
visible=S,
},



B(S,function()
return g{
auto="XY",
order=6,

l{x=n(8),y=n(4)},
k():column():vertical"center":between"horizontal",



B(function()
return Q()==Enum.PreferredInput.Gamepad
end,function()
return g{
auto="XY",
order=1,

k():column():vertical"center":gap(12),

button_hint({Enum.KeyCode.ButtonA},"complete",1),
button_hint({Enum.KeyCode.DPadUp,Enum.KeyCode.DPadDown},"select",2),
button_hint({Enum.KeyCode.ButtonX},"edit",3),
button_hint({Enum.KeyCode.ButtonY},"run",4),
button_hint({Enum.KeyCode.ButtonB},"close",5),
}
end,function()
return r{
auto="XY",
order=1,
text=function()
local ah=o.color("%s",p.theme().text)
local ai={
`<b>{ah:format"Tab"}</b> complete`,
`<b>{ah:format"↑↓"}</b> select`,
`<b>{ah:format"Enter"}</b> run`,
}
return table.concat(ai,"    ")
end,
rich_text=true,
text_size=n(p.subtext_size),
text_style="subtext",
xalignment=Enum.TextXAlignment.Left,
}
end),



B(function()
return(L.analysis().hidden_suggestions or 0)>0
end,function()
return r{
auto="XY",
order=2,
text=function()
return`+{L.analysis().hidden_suggestions} more`
end,
text_size=n(p.subtext_size),
text_style="subtext",
xalignment=Enum.TextXAlignment.Right,

transparency=D(function()
return if X()then 0 else 1
end,0.1),

l{left=n(16)},
}
end),
}
end),

unpack(L),
}
end

return suggestions end function a.aw():typeof(__modImpl())local aa=a.cache.aw if not aa then aa={c=__modImpl()}a.cache.aw=aa end return aa.c end end do local function __modImpl()

local aa=game:GetService"ContextActionService"
local ab=game:GetService"GuiService"
local ac=game:GetService"Players"
local ad=game:GetService"RunService"
local ae=game:GetService"TextChatService"
local af=game:GetService"UserInputService"

local ag=a.y()
local ah=a.ab()
local ai=a.s()
local aj=a.ac()
local ak=a.ad()
local al=a.ah()
local am=a.aa()
local an=a.ai()
local ao=a.ap()
local ap=a.aq()
local aq=a.as()
local ar=a.an()
local as=a.ao()
local at=a.ae()
local au=a.at()
local b=a.ag()
local c=a.au()
local d=a.aw()
local e=a.al()
local g=a.ar()
local h=a.af()a.x()

local i=a._()

local j=i.action
local k=i.cleanup
local l=i.changed
local m=i.create
local n=i.derive
local o=i.effect
local p=i.source
local q=i.spring
local r=i.untrack

local s={
result={
success=true,
value=nil,
},
suggestions={},
}::AnalysisResult__DARKLUA_TYPE_af
local t=10
local u=100
local v=100
local w={"|","/","-","\\"}

local function app()
local x=p""
local y=p(0)
local z=p(s)


local A=p(s)


local B=p(0)
local C=p""
local D=p(false)
local E=p(1)

local F=p(1)

local G:()->()=function()end
local H=p(false)




local I=as()
local J=n(function()
return I()==Enum.PreferredInput.Touch
end)


local K=ab:IsTenFootInterface()
local L=n(function()
return K or I()==Enum.PreferredInput.Gamepad
end)


local function read_keyboard_top():number?
if af.OnScreenKeyboardSize.Y<=0 then
return nil
end

return af.OnScreenKeyboardPosition.Y-ab:GetGuiInset().Y
end
local M=p(read_keyboard_top())






local function update_keyboard_top()
local N,O=read_keyboard_top(),r(M)
M(if N and O then math.min(N,O)else N)
end
k(af:GetPropertyChangedSignal"OnScreenKeyboardPosition":Connect(update_keyboard_top))
k(af:GetPropertyChangedSignal"OnScreenKeyboardSize":Connect(update_keyboard_top))







local N=p(nil::number?)


local O=false
local P=0


local Q:number?
local R=-math.huge
local S=false

local function update_held_keyboard()
local T=r(M)
if af.OnScreenKeyboardVisible and T then
Q=T
S=true
elseif S then
S=false
R=os.clock()
end

if r(N)==nil then
return
end
if not af.OnScreenKeyboardVisible then
O=true
elseif O and read_keyboard_top()then
N(nil)
end
end
k(af:GetPropertyChangedSignal"OnScreenKeyboardPosition":Connect(update_held_keyboard))
k(af:GetPropertyChangedSignal"OnScreenKeyboardSize":Connect(update_held_keyboard))

local T=p(af.OnScreenKeyboardVisible)
k(af:GetPropertyChangedSignal"OnScreenKeyboardVisible":Connect(function()
T(af.OnScreenKeyboardVisible)

M(read_keyboard_top())
update_held_keyboard()
end))

local function hold_keyboard_room()

P+=1
if r(N)~=nil then
return
end

local U=r(M)
local V=af.OnScreenKeyboardVisible and U~=nil
local W=if V then U elseif os.clock()-R<0.5 then Q else nil
if not W then
return
end
O=not V
N(W)
end




local function release_keyboard_room()
P+=1
local U=P
task.delay(1,function()
if P==U then
N(nil)
end
end)
end


o(function()
if not b.opened()then
P+=1
N(nil)
end
end)

local U=false
local V=0
local W={}

local X=0

local Y=""


local Z=0

local _:GuiObject?


local av,aw=q(function()
return 0
end,0.12,0.25)
local ax=p(false)
local ay=0

local function signal_failure()
ay+=1
local az=ay

aw{impulse=300}
ax(true)
task.delay(0.4,function()
if ay==az then
ax(false)
end
end)
end

local function catch_hover()
return j(function(az:Frame)
k(az.MouseEnter:Connect(function()
H(true)
end))
k(az.MouseLeave:Connect(function()
H(false)
end))
end)
end

local function log(az:string,aA:Response__DARKLUA_TYPE_W)
local aB=b.logs()
table.insert(aB,1,{
command=az,
response=aA,
})
while#aB>u do
table.remove(aB)
end
b.logs(aB)

if not aA.success then
signal_failure()
end
end



local function needs_space(az:AnalysisSuggestion__DARKLUA_TYPE_ad):boolean
if az.kind=="command"then
local aA=ai.registry.commands[az.name]
if aA and aA.arguments and select("#",aA.arguments())>0 then
return true
end


local aB=az.name.." "
for aC in ai.registry.commands do
if aC:sub(1,#aB)==aB then
return true
end
end
return false
end

local aA=z().argument

local aB=aA and ai.registry.commands[z().command]
if aA~=nil and aB and aB.arguments then
local aC={aB.arguments()}
if aA.index==#aC or aA.kind=="list"then
return false
end
end
return true
end

local function autofill(az:string,aA:AnalysisSuggestion__DARKLUA_TYPE_ad,aB:boolean)
local aC,aD=aA.span,aA.replace
local aE=aC.x-1
local aF=string.sub(az,1,aE)
local aG=string.sub(az,aC.y+1,-1)

local aH=if needs_space(aA)and not aG:match"^%s"then" "else""

if aB then


if not L()then
task.defer(y,aE+#aD+#aH+1)
end
F(1)
end

return aF..aD..aH..aG
end




local function refocus()
V=os.clock()+0.5
b.focused(true)
end

local az=n(function()
local az={}
for aA,aB in ipairs(b.activation_keys())do
az[aB]=true
end
return az
end)

local function step_history(aA:boolean)
local aB=math.clamp(X+(aA and 1 or-1),0,#W)
if aB==X then
return
end

if X==0 then
Y=x()
end
X=aB

local aC=if aB==0 then Y else W[aB]
x(aC)


if not L()then
y(#aC+1)
end
end

local function handle_navigation(aA:boolean)
local aB=z().suggestions



if
X>0
or#aB==0
or af:IsKeyDown(Enum.KeyCode.LeftShift)
or(F()==1 and aA)
then
step_history(aA)
return
end

F(math.clamp(F()+(aA and-1 or 1),1,#aB))
end






local function typing_elsewhere():boolean
local aA=af:GetFocusedTextBox()
if aA~=nil then
return not(_~=nil and aA:IsDescendantOf(_))
end

local aB=ae:FindFirstChildOfClass"ChatInputBarConfiguration"
return aB~=nil and aB.IsFocused
end

o(function()
if x()==""then
return
end
A(z())
end)


o(function()
local aA=#z().suggestions
if r(F)>aA then
F(math.max(aA,1))
end
end)

k(af.InputBegan:Connect(function(aA)
if aA.UserInputState~=Enum.UserInputState.Begin then
return
end

if
b.hide_on_lost_focus()
and not H()
and(
aA.UserInputType==Enum.UserInputType.MouseButton1
or aA.UserInputType==Enum.UserInputType.Touch
)
then
b.opened(false)
return
end


if typing_elsewhere()then
return
end



if b.opened()and b.focused()then
if aA.KeyCode==Enum.KeyCode.Up then
handle_navigation(true)
elseif aA.KeyCode==Enum.KeyCode.Down then
handle_navigation(false)
end
end

if not az()[aA.KeyCode]then
return
end

if af:GetStringForKeyCode(aA.KeyCode)~=""then
Z=os.clock()+0.1
end
local aB=not b.opened()
b.opened(aB)
b.focused(aB)
end))




local aA=0

local aB=""
local function reanalyse(aC:string,aD:number)
aA+=1
local aE=aA
task.spawn(function()
local aF=ag(ac.LocalPlayer,aC,aD,r(b.max_suggestions))
if aE==aA then
aB=aC
z(aF)
end
end)
end

local function reset_analysis()
aA+=1
aB=""
z(s)
end




local function current_suggestions():{AnalysisSuggestion__DARKLUA_TYPE_ad}
local aC=z()
if aB~=x()then
return{}
end
return aC.suggestions
end



o(function()
if not b.opened()then
return
end

local aC=r(x)
if#aC>0 then
reanalyse(aC,#aC+1)
end
end)

o(function()
if B()==0 then
D(false)
return
end

local aC=task.delay(0.1,D,true)
k(function()
task.cancel(aC)
end)
end)

o(function()
if not D()then
return
end

k(ad.Heartbeat:Connect(function()
E(math.floor(os.clock()*10)%#w+1)
end))
end)

local aC=false

local aD:{pos:number,text:string}?
o(function()
x()
y()

if aC then
return
end

aC=true
task.defer(function()
aC=false








local aE=x()
local aF=#aE+1
if not L()then
local aG=y()
if aG~=-1 then
aF=aG
aD={pos=aG,text=aE}
elseif aD and aD.text==aE then
aF=aD.pos
end
end

reanalyse(aE,aF)
end)
end)

local function submit(aE:string)
local aF=aE:gsub("^%s*(.-)%s*$","%1")



local aG=ai.resolve_command(aF)
x""
reset_analysis()

if#aE:gsub("%s","")==0 then
b.opened(false)
return
end


if not L()then
if J()then
hold_keyboard_room()
end
task.delay(0.1,function()
b.focused(true)
release_keyboard_room()
end)
end

X=0

local aH=table.find(W,aF)
if aH~=nil then
table.remove(W,aH)
end
table.insert(W,1,aF)
while#W>v do
table.remove(W)
end



if aG.unclosed_quote then
local aI=aG.tokens
log(aF,{
success=false,
message=`Unclosed quote at position {aI[#aI].span.x}`,
timestamp=os.time(),
})
return
end

local aI=aG.name
if not aI then
log(aF,{
success=false,
message="Unknown command",
timestamp=os.time(),
})
return
end

C(aI)
B(B()+1)


local aJ,aK=pcall(ai.execute_command,ac.LocalPlayer,aI,aG.args,aF)
B(B()-1)

if not aJ then
warn(`Failed to execute '{aF}': {aK}`)
log(aF,{
success=false,
message="Failed to execute command",
timestamp=os.time(),
})
return
end

if aK.response then
if aK.response.message~=""then
log(aF,aK.response)
end
else
log(aF,{
success=true,
message="Command executed",
timestamp=os.time(),
})
end
end





if K then
k(af.InputBegan:Connect(function(aE)
if
b.opened()
and(aE.KeyCode==Enum.KeyCode.Return or aE.KeyCode==Enum.KeyCode.KeypadEnter)
and not az()[aE.KeyCode]


and af:GetFocusedTextBox()==nil
and not typing_elsewhere()



and x():match"%S"~=nil
then
submit(x())
end
end))
end




o(function()


if not b.opened()or not L()or(b.focused()and T())then
return
end

aa:BindActionAtPriority(
"centurion_gamepad",
function(aE,aF,aG)
if aF~=Enum.UserInputState.Begin then
return Enum.ContextActionResult.Sink
end

if aG.KeyCode==Enum.KeyCode.DPadUp then
handle_navigation(true)
elseif aG.KeyCode==Enum.KeyCode.DPadDown then
handle_navigation(false)
elseif aG.KeyCode==Enum.KeyCode.ButtonA then
local aH=current_suggestions()[F()]
if aH then
x(autofill(x(),aH,true))
end
elseif aG.KeyCode==Enum.KeyCode.ButtonX then
G()
elseif aG.KeyCode==Enum.KeyCode.ButtonY then
submit(x())
elseif aG.KeyCode==Enum.KeyCode.ButtonB then
b.opened(false)
end

return Enum.ContextActionResult.Sink
end,
false,
Enum.ContextActionPriority.High.Value,
Enum.KeyCode.DPadUp,
Enum.KeyCode.DPadDown,
Enum.KeyCode.ButtonA,
Enum.KeyCode.ButtonX,
Enum.KeyCode.ButtonY,
Enum.KeyCode.ButtonB
)

k(function()
aa:UnbindAction"centurion_gamepad"
end)
end)



local aE=q(function()
return if b.opened()then 1 else 0
end,0.15)


local aF=n(function()
local aF=z()
return not aF.result.success or aF.argument~=nil or#aF.suggestions>0
end)
local aG=q(function()
return if aF()then 1 else 0
end,0.12)



local aH=p(math.huge)
local aI=p(0)

local aJ=p(0)
local aK=p(0)
local aL:{[string]:GuiObject}={}

local function measure()
local aM,aN,aO=aL.console,aL.history,aL.popover
if aM and aN then
aI(aM.AbsolutePosition.Y)

aJ(aM.AbsoluteSize.Y-aN.AbsoluteSize.Y)
end
if aO then
aK(aO.AbsoluteSize.Y)
end
end

local function measured(aM:string)
return j(function(aN:GuiObject)
aL[aM]=aN
k(aN:GetPropertyChangedSignal"AbsoluteSize":Connect(measure))
k(aN:GetPropertyChangedSignal"AbsolutePosition":Connect(measure))
end)
end


local function free_space()
local aM=aH()


local aN=M()
if J()and T()and aN then
aM=math.min(aM,aN)
end

local aO=N()
if J()and aO then
aM=math.min(aM,aO)
end
return aM-at.convert(8)-aI()-aJ()
end


local aM=j(function(aM:GuiObject)
local aN:RBXScriptConnection?

local function update_parent()
if aN then
aN:Disconnect()
aN=nil
end

local aO=aM.Parent
if aO and aO:IsA"GuiBase2d"then
local function update()
aH(aO.AbsolutePosition.Y+aO.AbsoluteSize.Y)
end
aN=aO:GetPropertyChangedSignal"AbsoluteSize":Connect(update)
update()
end
end

k(aM:GetPropertyChangedSignal"Parent":Connect(update_parent))
k(function()
if aN then
aN:Disconnect()
end
end)
update_parent()
end)


local function input_field()

local function prompt_gutter():number
return 15*b.text_scale()
end


local aN:()->ColorSequence?=function()
return nil
end

return ah{
auto="XY",
size=UDim2.fromScale(1,0),
color=function()
return b.theme().surface
end,
transparency=b.transparency,

ak(at(4)),
ar{
y=at(5),
left=at(function()
return 10+prompt_gutter()+av()
end),
right=at(function()
return 10-av()
end),
},
c{
color=q(function()
local aO=b.theme()
if ax()or not z().result.success then
return aO.error
elseif D()or b.focused()then
return aO.highlight
end
return h.border(aO)
end,0.15),
},

e{
text=function()
return if D()then w[E()]else">"
end,
text_style=function()
return(D()or z().result.success)and"highlight"or"error"
end,
weight=Enum.FontWeight.Bold,
auto="XY",

{
AnchorPoint=Vector2.new(0,0.5),
Position=at(function()
return UDim2.new(0,-prompt_gutter(),0.5,0)
end),
},
},


e{
size=UDim2.fromScale(1,1),
text=function()
local aO=current_suggestions()
if J()or#aO==0 then
return""
end

local aP=aO[F()]
if aP==nil then
return""
end

local aQ=x()
local function preview(aR:AnalysisSuggestion__DARKLUA_TYPE_ad):string?
local aS=autofill(aQ,aR,false)

if aS:sub(1,#aQ):lower()~=aQ:lower()then
return nil
end


return aQ..aS:sub(#aQ+1)
end

local aR=preview(aP)
if aR==nil then



local aS=aP.replace
local aT=aS:sub(1,1)
if(aT=='"'or aT=="'")and#aS>=2 and aS:sub(-1)==aT then
local aU=table.clone(aP)
aU.replace=aS:sub(2,-2)
aR=preview(aU)
end
end
return aR or""
end,
text_style="subtext",
transparency=0.3,
xalignment=Enum.TextXAlignment.Left,
zindex=-1,
},


au{
text=x,
segments=function()
return if J()then{}else ap(ac.LocalPlayer,x(),b.theme())
end,
zindex=2,
bind_tint=function(aO)
aN=aO
end,
},

g{
placeholder=function()
return if D()then`Running {C()}...`else"Type a command"
end,
xalignment=Enum.TextXAlignment.Left,

transparency=function()
return if x()==""or J()then 0 else 0.5
end,

color=function()
return if aN()then Color3.new(1,1,1)else h.text_color(b.theme(),"normal")
end,

text=x,
update_text=function(aO)
local aP=aO
local aQ=U or y()
local aR=string.sub(aO,aQ-1,aQ-1)

local aS=current_suggestions()
local aT=string.sub(aO,1,aQ-2)..string.sub(aO,aQ)
if os.clock()<Z and aT==x()then

Z=0
aO=aT
if not L()then
task.defer(y,aQ-1)
end
elseif aR=="\t"then
if aS[1]then
local aU=aS[F()]or aS[1]
aO=autofill(x(),aU,true)
else

aO=aT
if not L()then
task.defer(y,aQ-1)
end
end
end

if aO~=x()then
X=0
end
if aO~=aP then




x(aP)
end
x(aO)
end,

focused=b.focused,
update_focused=function(aO,aP)
if aO or aP then



V=0
elseif os.clock()<V then

V=0
task.defer(b.focused,true)
end
b.focused(aO)
end,

enter=submit,


submit_on_keyboard_return=false,
bind_open_keyboard=function(aO)
G=aO
end,

{
AutomaticSize=Enum.AutomaticSize.None,
Size=UDim2.fromScale(1,1),
CursorPosition=y,




m"UIGradient"{
Enabled=function()
return aN()~=nil
end,
Color=function()
return aN()or ColorSequence.new(Color3.new(1,1,1))
end,
},

l("CursorPosition",function(aO)
if U then
U=aO
return
end

U=aO
task.defer(function()
y(U)
U=false
end)
end),
},
},
}
end

return am.opacity(aE,function()
return aj{
auto="Y",
anchor=b.anchor,
position=function()
local aN=at.convert((aE()-1)*8)
return at.get(b.position)+UDim2.fromOffset(0,aN)
end,
size=function()
local aN=b.width()
local aO=at.viewport().X

local aP=aO*(1-aN.Scale)-at.convert(16)*2
return UDim2.new(aN.Scale,math.min(at.convert(aN.Offset),aP),0,0)
end,

ar(at(8)),
an():row():gap(1),
aM,
j(function(aN:GuiObject)
_=aN
end),

{
Visible=function()
return b.opened()or aE()>0.01
end,
},


ah{
auto="Y",
size=UDim2.fromScale(1,0),
order=1,
color=function()
return b.theme().background
end,
transparency=b.transparency,

ak(at(8)),
c{
color=function()
return h.border(b.theme())
end,
},
an():row():fill"horizontal",
catch_hover(),
measured"console",

ao{
order=1,
on_clear=function()
b.logs{}
refocus()
end,
on_close=function()
b.opened(false)
b.focused(false)
end,
},
al{order=2},

aq{
order=3,
max_lines=t,

max_height=function()
return free_space()-(if aF()then aK()else 0)
end,
on_select=function(aN)
X=0
x(aN)
refocus()

task.defer(y,#aN+1)
end,

measured"history",
},

aj{
auto="Y",
size=UDim2.fromScale(1,0),
order=4,

ar(at(5)),

input_field(),
},
},


am.opacity(function()
return aE()*aG()
end,function()
return aj{

auto=function()
return if J()then"Y"else"XY"
end,
size=function()
return if J()then UDim2.fromScale(1,0)else UDim2.new()
end,
order=2,

ar{
left=at(5),
right=at(function()
return if J()then 5 else 0
end),
top=at(function()
return 4*aG()
end),
},

{
Visible=function()
return aG()>0.01
end,
},
measured"popover",

d{
analysis=A,
selected_suggestion=F,
max_height=function()
return free_space()-at.convert(4)
end,
on_select=function(aN:AnalysisSuggestion__DARKLUA_TYPE_ad)

if table.find(current_suggestions(),aN)==nil then
return
end
x(autofill(x(),aN,true))
if not L()then
refocus()
end
end,


on_press=hold_keyboard_room,
on_release=function()
refocus()
release_keyboard_room()
end,

catch_hover(),
},
}
end),
}
end)
end

return app end function a.ax():typeof(__modImpl())local aa=a.cache.ax if not aa then aa={c=__modImpl()}a.cache.ax=aa end return aa.c end end do local function __modImpl()

local aa=game:GetService"Players"

local ab=a.ax()
local ac=a.ae()
local ad=a.ag()
local ae=a.af()a.x()

local af=a._()


local ag:(()->())?

local function Mount(ah:{Enum.KeyCode}?)
if mounted then
return
end
mounted=true

if ah then
ad.activation_keys(ah)
end

local ai=aa.LocalPlayer:WaitForChild"PlayerGui"

local aj:{Instance}={ai}
if typeof(gethui)=="function"then
local ak,al=pcall(gethui)
if ak and al then
table.insert(aj,1,al::Instance)
end
end
local ak,al=pcall(function()
return game:GetService"CoreGui"
end)
if ak and al then
table.insert(aj,if aj[1]==ai then 1 else 2,al::Instance)
end

for am,an in aj do
local ao=an:FindFirstChild"Centurion"
if ao then
ao:Destroy()
end
end

local am=false
for an,ao in aj do
local ap=pcall(function()
ag=af.mount(function()
ac.mount()
return af.create"ScreenGui"{
Name="Centurion",
ResetOnSpawn=false,
ZIndexBehavior=Enum.ZIndexBehavior.Sibling,
DisplayOrder=ad.display_order,

ab(),
}
end,ao)
end)
if ap then
am=true
break
end
end

if not am then
mounted=false
error"Centurion: failed to mount the UI in any container (gethui/CoreGui/PlayerGui)."
end
end

local function Unmount()
if ag then
ag()
ag=nil
end
mounted=false
ad.opened(false)
ad.focused(false)
end

local function SetOpt<T>(ah:()->T,ai:T?)
if ai==nil then
return
end
ah(ai)
end

local function Configure(ah:OptionsPartial__DARKLUA_TYPE_ab)
SetOpt(ad.hide_on_lost_focus,ah.hide_on_lost_focus)
SetOpt(ad.activation_keys,ah.activation_keys)
SetOpt(ad.theme,ah.theme)
SetOpt(ad.font,ah.font)
SetOpt(ad.transparency,ah.transparency)

SetOpt(ad.text_size,ah.text_size)
SetOpt(ad.subtext_size,ah.subtext_size)

SetOpt(ad.anchor,ah.anchor)
SetOpt(ad.position,ah.position)
SetOpt(ad.width,ah.width)
SetOpt(ad.display_order,ah.display_order)

SetOpt(ad.visible_suggestions,ah.visible_suggestions)
SetOpt(ad.max_suggestions,ah.max_suggestions)
SetOpt(ad.format_date,ah.format_date)

SetOpt(ad.header_title,ah.header_title)
SetOpt(ad.header_icon,ah.header_icon)
SetOpt(ad.clear_button,ah.clear_button)
end

local function Clear()
ad.logs{}
end

local function Notify(ah:string,ai:boolean?,aj:string?)
local ak=table.clone(ad.logs())
table.insert(ak,{
command=aj or"Chat command",
response={
success=ai==true,
message=ah,
timestamp=os.time(),
},
})
ad.logs(ak)
end

local function Open()
ad.opened(true)
ad.focused(true)
end

local function Close()
ad.opened(false)
ad.focused(false)
end

local function Toggle()
if ad.opened()then
Close()
else
Open()
end
end

local function IsOpen():boolean
return ad.opened()
end

return{
Mount=Mount,
Unmount=Unmount,
Configure=Configure,
Clear=Clear,
Notify=Notify,
Open=Open,
Close=Close,
Toggle=Toggle,
IsOpen=IsOpen,
Themes=ae.themes,
}end function a.ay():typeof(__modImpl())local aa=a.cache.ay if not aa then aa={c=__modImpl()}a.cache.ay=aa end return aa.c end end end

local aa=a.s()
local ab=a.ay()

local ac={centurion=aa,CenturionUI=ab}

local function Destroy()
ab.Unmount()

local ad={}
local ae={}
for af,ag in aa.registry.commands do
if not ad[ag]then
ad[ag]=true
table.insert(ae,af)
end
end
for af,ag in ae do
aa.unregister_command(ag)
end

if typeof(getgenv)=="function"and getgenv().__centurion_client==ac then
getgenv().__centurion_client=nil
end
end
ac.Destroy=Destroy

if typeof(getgenv)=="function"then
local ad=getgenv().__centurion_client
if ad and ad.Destroy and ad~=ac then
ad.Destroy()
end
end

ab.Mount()
ab.Configure{clear_button=true}

if typeof(getgenv)=="function"then
getgenv().__centurion_client=ac
end
return ac
    end)()
end)
if not BundleOk then
    warn("[host] Centurion bundle failed to load: " .. tostring(BundleErr))
end

local Centurion = CenturionLibrary and CenturionLibrary.centurion
local CenturionUI = CenturionLibrary and CenturionLibrary.CenturionUI

if CenturionUI then
    pcall(function()
        CenturionUI.Open()
    end)
end

if not Centurion or not CenturionUI then
    warn("[host] Centurion UI failed to start")
    if sharedState then
        sharedState.__hostRelayRunning = nil
    end
    return
end

local function flushPendingResults()
end

local function notify(level, text)
    local clean = string.gsub(tostring(text or ""), "[<>]", "")
    if level == "error" then
        CenturionUI.Notify(clean, false, "Error")
    elseif level == "warn" then
        CenturionUI.Notify(clean, false, "Warning")
    elseif level == "ok" then
        CenturionUI.Notify(clean, true, "Relay")
    else
        CenturionUI.Notify(clean, true, "Info")
    end
end

local function displayRoster(bots)
    if type(bots) ~= "table" or #bots == 0 then
        notify("warn", "No bots have connected yet.")
        return
    end
    for _, bot in ipairs(bots) do
        local label = tostring(bot.username or "Unknown")
        if bot.displayName and bot.displayName ~= "" and bot.displayName ~= bot.username then
            label = label .. " (" .. tostring(bot.displayName) .. ")"
        end
        local status = "online"
        if bot.online ~= true then
            status = "offline"
        end
        notify("info", "Bot: " .. label .. " - " .. status)
    end
end

local function stopHost(reason)
    if stopped then
        return
    end
    stopped = true
    setAutoRestartDisabled()
    print("[host] " .. tostring(reason or "Disconnected from relay. Re-run the host script to reconnect."))
    notify("error", tostring(reason or "Disconnected from relay. Re-run the host script to reconnect."))
    if sharedState then
        sharedState.__hostRelayRunning = nil
    end
    if wsSocket ~= nil then
        local socket = wsSocket
        wsSocket = nil
        closeWebSocket(socket)
    end
end

local function sendCommandRaw(raw)
    local payload = withIdentity({type = "command", raw = raw})
    if wsSocket ~= nil and sendWebSocket(wsSocket, payload) then
        return true
    end
    local response = postJSON("/command", payload)
    if response and response.ok == false then
        if response.code == "unauthorized" then
            stopHost(response.reason or "unauthorized")
        end
        return false, tostring(response.reason or "Command failed to send")
    end
    if not response then
        return false, "Could not reach the relay server. Is the Render service awake?"
    end
    if type(response.roster) == "table" then
        displayRoster(response.roster)
    end
    if type(response.help) == "string" and response.help ~= "" then
        notify("info", response.help)
    end
    if type(response.errors) == "table" and #response.errors > 0 then
        local messages = {}
        for _, message in ipairs(response.errors) do
            table.insert(messages, tostring(message))
        end
        return false, table.concat(messages, "; ")
    end
    return true
end

local function fetchRosterText()
    local response = postJSON("/command", withIdentity({type = "command", raw = "list"}))
    if not response then
        return nil, "Could not reach the relay server. Is the Render service awake?"
    end
    if response.ok == false then
        return nil, tostring(response.reason or "Command failed to send")
    end
    local bots = response.roster
    if type(bots) ~= "table" or #bots == 0 then
        return "No bots have connected yet."
    end
    local lines = {}
    for _, bot in ipairs(bots) do
        local label = tostring(bot.username or "Unknown")
        if bot.displayName and bot.displayName ~= "" and bot.displayName ~= bot.username then
            label = label .. " (" .. tostring(bot.displayName) .. ")"
        end
        local status = "online"
        if bot.online ~= true then
            status = "offline"
        end
        table.insert(lines, "Bot: " .. label .. " - " .. status)
    end
    return table.concat(lines, "\n")
end

local function defineRelayCommand(verb, description, aliases)
    local names = { verb }
    if aliases then
        for _, alias in ipairs(aliases) do
            table.insert(names, alias)
        end
    end
    Centurion.register_command(if #names == 1 then verb else names, {
        description = description,
        arguments = function()
            return Centurion.optional(Centurion.rest(Centurion.args.string("args", "Bots and arguments")))
        end,
        callback = function(Ctx, Args)
            local raw = trimString(Ctx.input or "")
            if raw == "" then
                Ctx.error("Type a command. Type 'help' for command syntax.")
                return
            end
            local tokens = {}
            for _, token in Centurion.parse_text(raw).tokens do
                table.insert(tokens, token.text)
            end
            local canonical = string.lower(tostring(tokens[1] or verb))
            for _, alias in ipairs(aliases or {}) do
                if canonical == string.lower(tostring(alias)) then
                    canonical = verb
                end
            end
            if not validateRelaySyntax(canonical, tokens) then
                Ctx.error("Invalid syntax. Usage: " .. (COMMAND_SYNTAX[canonical] or (verb .. " <bots...>")))
                return
            end
            if canonical == "list" then
                local RosterText, RosterErr = fetchRosterText()
                if RosterText == nil then
                    Ctx.error(RosterErr or "Failed to fetch bot list.")
                    return
                end
                return RosterText
            end

            local Sent, Err = sendCommandRaw(raw)
            if not Sent then
                Ctx.error(Err or "Failed to send command to relay.")
                return
            end
            return "OK"
        end,
    })
end


defineRelayCommand("follow", "bots follow a player: follow [player] <bots...> (player omitted = you, bots omitted = all, uses noclip)")
defineRelayCommand("guard", "bots circle a player: guard [player] <bots...> (player omitted = you, bots omitted = all, uses noclip)")
defineRelayCommand("fling", "bots fling a player: fling <player> <bots...> (bots omitted = all, uses noclip)")
defineRelayCommand("bring", "bots teleport to you: bring [to <player>] <bots...> (bots omitted = all)", {"fetch"})
defineRelayCommand("tpbots", "bots teleport to a player: tpbots [player] <bots...> (player omitted = you, bots omitted = all)")

Centurion.register_command("bots", {
    description = "show connected bots",
    callback = function(Ctx)
        local RosterText, RosterErr = fetchRosterText()
        if RosterText == nil then
            Ctx.error(RosterErr or "Failed to fetch bot list.")
            return
        end
        return RosterText
    end,
})

local cloneref = cloneref or function<Typename>(Inst : Typename) return Inst :: Typename end

local Players = cloneref(game:GetService("Players")) :: Players
local RunService = cloneref(game:GetService("RunService")) :: RunService
local UserInputService = cloneref(game:GetService("UserInputService")) :: UserInputService
local Stats = cloneref(game:GetService("Stats")) :: Stats
local HttpService = cloneref(game:GetService("HttpService")) :: HttpService
local TeleportService = cloneref(game:GetService("TeleportService")) :: TeleportService
local Lighting = cloneref(game:GetService("Lighting")) :: Lighting
local StarterGui = cloneref(game:GetService("StarterGui")) :: StarterGui
local TweenService = cloneref(game:GetService("TweenService")) :: TweenService
local CoreGui = cloneref(game:GetService("CoreGui")) :: CoreGui
local TextChatService = cloneref(game:GetService("TextChatService")) :: TextChatService
local GuiService = cloneref(game:GetService("GuiService")) :: GuiService

local LocalPlayer = Players.LocalPlayer :: Player


local State = {

    Noclip = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?,
        Modified = {} :: { [BasePart]: boolean },
        DisabledConnections = {} :: { any }
    },

    Follow = {
        Target = nil :: Player?,
        Connection = nil :: RBXScriptConnection?,
        RemovingConnection = nil :: RBXScriptConnection?
    },

    View = {
        Target = nil :: Player?,
        Connection = nil :: RBXScriptConnection?,
        OwnConnection = nil :: RBXScriptConnection?,
        RemovingConnection = nil :: RBXScriptConnection?
    },

    Glue = {
        Target = nil :: Player?,
        Connection = nil :: RBXScriptConnection?,
        RemovingConnection = nil :: RBXScriptConnection?,
        Root = nil :: BasePart?,
        Character = nil :: Model?,
        Humanoid = nil :: Humanoid?,
        PreviousPlatformStand = false,
        SimulationRadius = nil :: number?,
        TargetCharacter = nil :: Model?,
        TargetRoot = nil :: BasePart?,
        AppliedPart = nil :: BasePart?,
        OriginalPart = nil :: BasePart?,
        OriginalRef = nil :: any
    },

    Fly = {
        Enabled = false,
        Speed = 50,
        NoclipForced = false,
        Humanoid = nil :: Humanoid?,
        YLevel = nil :: number?,
        Connection = nil :: RBXScriptConnection?,
        PlatformStandSaved = false,
        PreviousPlatformStand = false
    },

    WalkFling = {
        Enabled = false,
        Strength = 100,
        Thread = nil :: thread?
    },

    Speed = {
        Enabled = false,
        Value = 1,
        Connection = nil :: RBXScriptConnection?
    },

    Fling = {
        Target = nil :: Player?,
        Strength = nil :: number?,
        Thread = nil :: thread?,
        Root = nil :: BasePart?,
        Humanoid = nil :: Humanoid?,
        PreviousPlatformStand = false,
        AppliedPart = nil :: BasePart?,
        OriginalPart = nil :: BasePart?,
        ReturnCFrame = nil :: CFrame?,
        StartedAt = 0
    },

    OwnershipDebug = {
        Enabled = false,
        WasOwned = false,
        Connection = nil :: RBXScriptConnection?
    },

    ESP = {
        Enabled = false,
        Name = true,
        Health = true,
        Distance = true,
        TeamColor = true,
        Tracer = false,
        TracerTeamColor = true,
        Arrows = false,
        ArrowsTeamColor = true,
        Connection = nil :: RBXScriptConnection?,
        Objects = {} :: { [Player]: any }
    },

    AlignmentKeys = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?,
        Emotes = nil :: boolean?
    },

    InfJump = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?
    },

    Backflip = {
        Enabled = false,
        IsFlipping = false,
        Connection = nil :: RBXScriptConnection?,
        FlipConnection = nil :: RBXScriptConnection?,
        Gyro = nil :: BodyGyro?
    },

    AutoRejoin = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?,
        Rejoining = false
    },

    Float = {
        Enabled = false,
        Speed = 10,
        Connection = nil :: RBXScriptConnection?,
        YLevel = nil :: number?
    },

    AntiFling = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?,
        PreConnection = nil :: RBXScriptConnection?,
        LastSafe = nil :: CFrame?,
        LastSafeRotation = nil :: CFrame?,
        NoclipForced = false
    },

    Freecam = {
        Enabled = false,
        Speed = 50
    },

    FullBright = {
        Enabled = false
    },

    SunRays = {
        Enabled = false
    },

    Bloom = {
        Enabled = false
    },

    Depth = {
        Enabled = false
    },

    LightingColor = {
        Enabled = false
    },

    Blur = {
        Enabled = false
    },

    LightingTime = {
        Enabled = false,
        Value = nil :: number?,
        Connection = nil :: RBXScriptConnection?
    },

    SavedTPs = {} :: { [string]: { number } },
    SavedTPsAll = {} :: { [string]: { [string]: { number } } },
    SavedTPsPlace = "",
    Skids = {} :: { [string]: any },
    SkidWatch = nil :: RBXScriptConnection?,

    Prefix = ".",
    ChatConnections = {} :: { RBXScriptConnection },
    ChatDebug = false,

    LastChat = {
        Text = nil :: string?,
        At = 0
    },

    Defaults = {
        HipHeight = nil :: number?,
        WalkSpeed = nil :: number?,
        CameraSubject = nil :: Instance?,
        CameraType = nil :: Enum.CameraType?,
        FieldOfView = nil :: number?,
        CameraMaxZoomDistance = nil :: number?,
        CameraMode = nil :: Enum.CameraMode?,
        CameraMinZoomDistance = nil :: number?,
        Gravity = nil :: number?,
        Brightness = nil :: number?,
        FogEnd = nil :: number?,
        Ambient = nil :: Color3?,
        OutdoorAmbient = nil :: Color3?,
        GlobalShadows = nil :: boolean?,
        SunRaysIntensity = nil :: number?,
        SunRaysSpread = nil :: number?,
        SunRaysEnabled = nil :: boolean?,
        BloomIntensity = nil :: number?,
        BloomSize = nil :: number?,
        BloomThreshold = nil :: number?,
        BloomEnabled = nil :: boolean?,
        DepthFarIntensity = nil :: number?,
        DepthFocusDistance = nil :: number?,
        DepthInFocusRadius = nil :: number?,
        DepthNearIntensity = nil :: number?,
        DepthEnabled = nil :: boolean?,
        ColorSaturation = nil :: number?,
        ColorBrightness = nil :: number?,
        ColorTint = nil :: Color3?,
        ColorEnabled = nil :: boolean?,
        BlurSize = nil :: number?,
        BlurEnabled = nil :: boolean?,
        ClockTime = nil :: number?
    },

    HipHeight = {
        Value = nil :: number?
    },

    WalkSpeed = {
        Value = nil :: number?
    },

    RespawnConnection = nil :: RBXScriptConnection?

}

local PlayerArg = Centurion.args.fuzzy_player("player", "Player name, display name, or prefix")

if Centurion.set_skid_filter then
	Centurion.set_skid_filter(function(Player)
		return State.Skids[tostring(Player.UserId)] ~= nil
	end)
end

local OriginalResolveCommand = Centurion.resolve_command
local OriginalExecuteCommand = Centurion.execute_command
local OriginalExecuteText = Centurion.execute_text

local function StripPrefix(Text: string): string
	local Prefix = State.Prefix
	if Text:sub(1, #Prefix) == Prefix then
		return Text:sub(#Prefix + 1)
	end
	return Text
end

Centurion.resolve_command = function(Text: string)
	local Stripped = StripPrefix(Text)
	local Resolution = OriginalResolveCommand(Stripped)
	if Stripped ~= Text then
		local Offset = #Text - #Stripped
		for _, Token in Resolution.tokens do
			Token.span = vector.create(Token.span.x + Offset, Token.span.y + Offset, Token.span.z)
		end
	end
	return Resolution
end

Centurion.execute_command = function(Executor: Player, Name: string, Args: { string }?, Input: string?)
	if Name:sub(1, #State.Prefix) == State.Prefix then
		Name = Name:sub(#State.Prefix + 1)
	end
	return OriginalExecuteCommand(Executor, Name, Args, Input)
end

Centurion.execute_text = function(Text: string)
	return OriginalExecuteText(StripPrefix(Text))
end

State.RespawnConnection = LocalPlayer.CharacterAdded:Connect(function(Character)
	local Humanoid = Character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not Humanoid then
		return
	end
	if State.HipHeight.Value ~= nil then
		Humanoid.HipHeight = State.HipHeight.Value
	end
	if State.WalkSpeed.Value ~= nil then
		Humanoid.WalkSpeed = State.WalkSpeed.Value
	end
end)

local function Notify(Title: string, Text: string, Kind: string?)
	local Theme = CenturionUI.Themes.mocha
	local Accent = Theme.highlight
	if Kind == "error" then
		Accent = Theme.error
	elseif Kind == "success" then
		Accent = Theme.success
	end

	local PlayerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local Containers: { Instance } = { PlayerGui }
	if typeof(gethui) == "function" then
		local Ok, Hui = pcall(gethui)
		if Ok and Hui then
			table.insert(Containers, 1, Hui :: Instance)
		end
	end
	table.insert(Containers, if Containers[1] == PlayerGui then 1 else 2, CoreGui)

	local Gui: ScreenGui? = nil
	for _, Container in Containers do
		local Existing = Container:FindFirstChild("CenturionNotifications")
		if Existing then
			Gui = Existing :: ScreenGui
			break
		end
	end
	if not Gui then
		Gui = Instance.new("ScreenGui")
		Gui.Name = "CenturionNotifications"
		Gui.ResetOnSpawn = false
		Gui.DisplayOrder = 1001
		for _, Container in Containers do
			if pcall(function()
				Gui.Parent = Container
			end) then
				break
			end
		end

		local Container = Instance.new("Frame")
		Container.Name = "Container"
		Container.AnchorPoint = Vector2.new(1, 0)
		Container.Position = UDim2.new(1, -16, 0, 16)
		Container.Size = UDim2.fromScale(0, 0)
		Container.AutomaticSize = Enum.AutomaticSize.XY
		Container.BackgroundTransparency = 1
		Container.Parent = Gui

		local ContainerLayout = Instance.new("UIListLayout")
		ContainerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		ContainerLayout.Padding = UDim.new(0, 8)
		ContainerLayout.SortOrder = Enum.SortOrder.LayoutOrder
		ContainerLayout.Parent = Container
	end

	local Container = Gui:WaitForChild("Container") :: Frame

	local Toasts = 0
	for _, Child in Container:GetChildren() do
		if Child:IsA("TextButton") then
			Toasts += 1
		end
	end
	if Toasts >= 5 then
		for _, Child in Container:GetChildren() do
			if Child:IsA("TextButton") then
				Child:Destroy()
				break
			end
		end
	end

	local Toast = Instance.new("TextButton")
	Toast.Name = "Toast"
	Toast.AutoButtonColor = false
	Toast.Text = ""
	Toast.Size = UDim2.fromOffset(320, 0)
	Toast.AutomaticSize = Enum.AutomaticSize.Y
	Toast.BackgroundColor3 = Theme.surface
	Toast.BackgroundTransparency = 1
	Toast.LayoutOrder = math.floor(os.clock() * 1000)
	Toast.Parent = Container

	local Corner = Instance.new("UICorner")
	Corner.CornerRadius = UDim.new(0, 8)
	Corner.Parent = Toast

	local Stroke = Instance.new("UIStroke")
	Stroke.Color = Accent
	Stroke.Thickness = 2
	Stroke.Transparency = 1
	Stroke.Parent = Toast

	local Padding = Instance.new("UIPadding")
	Padding.PaddingLeft = UDim.new(0, 12)
	Padding.PaddingRight = UDim.new(0, 12)
	Padding.PaddingTop = UDim.new(0, 10)
	Padding.PaddingBottom = UDim.new(0, 10)
	Padding.Parent = Toast

	local Layout = Instance.new("UIListLayout")
	Layout.Padding = UDim.new(0, 4)
	Layout.SortOrder = Enum.SortOrder.LayoutOrder
	Layout.Parent = Toast

	local TitleLabel = Instance.new("TextLabel")
	TitleLabel.Name = "Title"
	TitleLabel.BackgroundTransparency = 1
	TitleLabel.TextTransparency = 1
	TitleLabel.Size = UDim2.new(1, 0, 0, 0)
	TitleLabel.AutomaticSize = Enum.AutomaticSize.Y
	TitleLabel.FontFace = Font.fromName("Gotham", Enum.FontWeight.Bold)
	TitleLabel.TextSize = 16
	TitleLabel.TextColor3 = Theme.text
	TitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	TitleLabel.TextWrapped = true
	TitleLabel.Text = Title
	TitleLabel.LayoutOrder = 1
	TitleLabel.Parent = Toast

	local TextLabel = Instance.new("TextLabel")
	TextLabel.Name = "Text"
	TextLabel.BackgroundTransparency = 1
	TextLabel.TextTransparency = 1
	TextLabel.Size = UDim2.new(1, 0, 0, 0)
	TextLabel.AutomaticSize = Enum.AutomaticSize.Y
	TextLabel.FontFace = Font.fromName("Gotham", Enum.FontWeight.Regular)
	TextLabel.TextSize = 14
	TextLabel.TextColor3 = Theme.subtext
	TextLabel.TextXAlignment = Enum.TextXAlignment.Left
	TextLabel.TextWrapped = true
	TextLabel.Text = Text
	TextLabel.LayoutOrder = 2
	TextLabel.Parent = Toast

	local Dismissed = false
	local function Dismiss()
		if Dismissed or not Toast.Parent then
			return
		end
		Dismissed = true
		local FadeInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local Fade = TweenService:Create(Toast, FadeInfo, {
			BackgroundTransparency = 1,
		})
		TweenService:Create(TitleLabel, FadeInfo, {
			TextTransparency = 1,
		}):Play()
		TweenService:Create(TextLabel, FadeInfo, {
			TextTransparency = 1,
		}):Play()
		TweenService:Create(Stroke, FadeInfo, {
			Transparency = 1,
		}):Play()
		Fade:Play()
		Fade.Completed:Wait()
		Toast:Destroy()
	end

	Toast.Activated:Connect(Dismiss)
	task.delay(6, Dismiss)

	local FadeInInfo = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(Toast, FadeInInfo, {
		BackgroundTransparency = 0.05,
	}):Play()
	TweenService:Create(TitleLabel, FadeInInfo, {
		TextTransparency = 0,
	}):Play()
	TweenService:Create(TextLabel, FadeInInfo, {
		TextTransparency = 0,
	}):Play()
	TweenService:Create(Stroke, FadeInInfo, {
		Transparency = 0.4,
	}):Play()
end

local function SaveSettings()
	if typeof(writefile) ~= "function" then
		return
	end
	if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
		makefolder("Centurion")
	end
	local SettingsData = {
		Prefix = State.Prefix,
		ESP = {
			Enabled = State.ESP.Enabled,
			Name = State.ESP.Name,
			Health = State.ESP.Health,
			Distance = State.ESP.Distance,
			TeamColor = State.ESP.TeamColor,
			Tracer = State.ESP.Tracer,
			TracerTeamColor = State.ESP.TracerTeamColor,
			Arrows = State.ESP.Arrows,
			ArrowsTeamColor = State.ESP.ArrowsTeamColor,
		},
		FlySpeed = State.Fly.Speed,
		SpeedValue = State.Speed.Value,
		FloatSpeed = State.Float.Speed,
		FreecamSpeed = State.Freecam.Speed,
		WalkFlingStrength = State.WalkFling.Strength,
		FullBright = State.FullBright.Enabled,
		SunRays = State.SunRays.Enabled,
		Bloom = State.Bloom.Enabled,
		Depth = State.Depth.Enabled,
		LightingColor = State.LightingColor.Enabled,
		Blur = State.Blur.Enabled,
		LightingTime = State.LightingTime.Enabled,
		ClockTimeValue = State.LightingTime.Value,
		AutoRejoin = State.AutoRejoin.Enabled,
		AntiFling = State.AntiFling.Enabled,
		Defaults = {
			HipHeight = State.Defaults.HipHeight,
			WalkSpeed = State.Defaults.WalkSpeed,
			CameraType = if State.Defaults.CameraType then State.Defaults.CameraType.Name else nil,
			FieldOfView = State.Defaults.FieldOfView,
			CameraMaxZoomDistance = State.Defaults.CameraMaxZoomDistance,
			CameraMinZoomDistance = State.Defaults.CameraMinZoomDistance,
			Gravity = State.Defaults.Gravity,
			CameraMode = if State.Defaults.CameraMode then State.Defaults.CameraMode.Name else nil,
			Brightness = State.Defaults.Brightness,
			FogEnd = State.Defaults.FogEnd,
			GlobalShadows = State.Defaults.GlobalShadows,
			Ambient = if State.Defaults.Ambient then { State.Defaults.Ambient.R, State.Defaults.Ambient.G, State.Defaults.Ambient.B } else nil,
			OutdoorAmbient = if State.Defaults.OutdoorAmbient then { State.Defaults.OutdoorAmbient.R, State.Defaults.OutdoorAmbient.G, State.Defaults.OutdoorAmbient.B } else nil,
			SunRaysIntensity = State.Defaults.SunRaysIntensity,
			SunRaysSpread = State.Defaults.SunRaysSpread,
			SunRaysEnabled = State.Defaults.SunRaysEnabled,
			BloomIntensity = State.Defaults.BloomIntensity,
			BloomSize = State.Defaults.BloomSize,
			BloomThreshold = State.Defaults.BloomThreshold,
			BloomEnabled = State.Defaults.BloomEnabled,
			DepthFarIntensity = State.Defaults.DepthFarIntensity,
			DepthFocusDistance = State.Defaults.DepthFocusDistance,
			DepthInFocusRadius = State.Defaults.DepthInFocusRadius,
			DepthNearIntensity = State.Defaults.DepthNearIntensity,
			DepthEnabled = State.Defaults.DepthEnabled,
			ColorSaturation = State.Defaults.ColorSaturation,
			ColorBrightness = State.Defaults.ColorBrightness,
			ColorTint = if State.Defaults.ColorTint then { State.Defaults.ColorTint.R, State.Defaults.ColorTint.G, State.Defaults.ColorTint.B } else nil,
			ColorEnabled = State.Defaults.ColorEnabled,
			BlurSize = State.Defaults.BlurSize,
			BlurEnabled = State.Defaults.BlurEnabled,
			ClockTime = State.Defaults.ClockTime,
		},
	}
	pcall(writefile, "Centurion/Settings.json", HttpService:JSONEncode(SettingsData))
end


local ContextActionService = cloneref(game:GetService("ContextActionService")) :: ContextActionService
local Settings = UserSettings()
local GameSettings = Settings.GameSettings


local Camera = workspace.CurrentCamera
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	local NewCamera = workspace.CurrentCamera
	if NewCamera then
		Camera = NewCamera
	end
end)



------------------------------------------------------------------------



------------------------------------------------------------------------

local Spring = {} do
	Spring.__index = Spring

	function Spring.new(Freq, Pos)
		local self = setmetatable({}, Spring)
		self.f = Freq
		self.p = Pos
		self.v = Pos*0
		return self
	end

	function Spring:Update(Dt, Goal)
		local F = self.f*2*math.pi
		local P0 = self.p
		local V0 = self.v

		local Offset = Goal - P0
		local Decay = math.exp(-F*Dt)

		local P1 = Goal + (V0*Dt - Offset*(F*Dt + 1))*Decay
		local V1 = (F*Dt*(Offset*F - V0) + V0)*Decay

		self.p = P1
		self.v = V1

		return P1
	end

	function Spring:Reset(Pos)
		self.p = Pos
		self.v = Pos*0
	end
end

------------------------------------------------------------------------

local CameraPos = Vector3.new()
local CameraRot = Vector2.new()
local CameraFov = 0

local VelSpring = Spring.new(1.5, Vector3.new())
local PanSpring = Spring.new(8.0, Vector2.new())
local FovSpring = Spring.new(4.0, 0)

------------------------------------------------------------------------

local Input = {} do
	local ThumbstickCurve do

		local function FCurve(X)
			return (math.exp(2.0*X) - 1)/(math.exp(2.0) - 1)
		end

		local function FDeadzone(X)
			return FCurve((X - 0.15)/(1 - 0.15))
		end

		function ThumbstickCurve(X)
			return math.sign(X)*math.clamp(FDeadzone(math.abs(X)), 0, 1)
		end
	end

	local Gamepad = {
		ButtonX = 0,
		ButtonY = 0,
		DPadDown = 0,
		DPadUp = 0,
		ButtonL2 = 0,
		ButtonR2 = 0,
		Thumbstick1 = Vector2.new(),
		Thumbstick2 = Vector2.new(),
	}

	local Keyboard = {
		W = 0,
		A = 0,
		S = 0,
		D = 0,
		E = 0,
		Q = 0,
		U = 0,
		H = 0,
		J = 0,
		K = 0,
		I = 0,
		Y = 0,
		Up = 0,
		Down = 0,
		LeftShift = 0,
		RightShift = 0,
	}

	local Mouse = {
		Delta = Vector2.new(),
		MouseWheel = 0,
	}


	local NavSpeed = 1

	function Input.Vel(Dt)
		NavSpeed = math.clamp(NavSpeed + Dt*(Keyboard.Up - Keyboard.Down)*0.75, 0.01, 4)

		local KGamepad = Vector3.new(
			ThumbstickCurve(Gamepad.Thumbstick1.X),
			ThumbstickCurve(Gamepad.ButtonR2) - ThumbstickCurve(Gamepad.ButtonL2),
			ThumbstickCurve(-Gamepad.Thumbstick1.Y)
		)*Vector3.new(1, 1, 1)

		local KKeyboard = Vector3.new(
			Keyboard.D - Keyboard.A + Keyboard.K - Keyboard.H,
			Keyboard.E - Keyboard.Q + Keyboard.I - Keyboard.Y,
			Keyboard.S - Keyboard.W + Keyboard.J - Keyboard.U
		)*Vector3.new(1, 1, 1)

		local Shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)

		return (KGamepad + KKeyboard)*(NavSpeed*(Shift and 0.25 or 1))
	end

	function Input.Pan(Dt)
		local KGamepad = Vector2.new(
			ThumbstickCurve(Gamepad.Thumbstick2.Y),
			ThumbstickCurve(-Gamepad.Thumbstick2.X)
		)*(Vector2.new(1, 1)*(math.pi/8))
		local KMouse = Mouse.Delta*(Vector2.new(1, 1)*(math.pi/64))
		if Dt > 0 then
			KMouse = (Mouse.Delta/Dt)*((Vector2.new(1, 1)*(math.pi/64))/60)
		end
		Mouse.Delta = Vector2.new()
		return KGamepad + KMouse
	end

	function Input.Fov(Dt)
		local KGamepad = (Gamepad.ButtonX - Gamepad.ButtonY)*0.25
		local KMouse = Mouse.MouseWheel*1.0
		if Dt > 0 then
			KMouse = (Mouse.MouseWheel/Dt)*(1.0/60)
		end
		Mouse.MouseWheel = 0
		return KGamepad + KMouse
	end

	do
		local function Keypress(Action, State, Input)
			Keyboard[Input.KeyCode.Name] = State == Enum.UserInputState.Begin and 1 or 0
			return Enum.ContextActionResult.Sink
		end

		local function GpButton(Action, State, Input)
			Gamepad[Input.KeyCode.Name] = State == Enum.UserInputState.Begin and 1 or 0
			return Enum.ContextActionResult.Sink
		end

		local function MousePan(Action, State, Input)
			local Delta = Input.Delta
			Mouse.Delta += Vector2.new(-Delta.y, -Delta.x)
			return Enum.ContextActionResult.Sink
		end

		local function Thumb(Action, State, Input)
			Gamepad[Input.KeyCode.Name] = Input.Position
			return Enum.ContextActionResult.Sink
		end

		local function Trigger(Action, State, Input)
			Gamepad[Input.KeyCode.Name] = Input.Position.z
			return Enum.ContextActionResult.Sink
		end

		local function MouseWheel(Action, State, Input)
			Mouse[Input.UserInputType.Name] += -Input.Position.z
			return Enum.ContextActionResult.Sink
		end

		local function Zero(T)
			for K, V in pairs(T) do
				T[K] = V*0
			end
		end

		function Input.StartCapture()
			ContextActionService:BindActionAtPriority("FreecamKeyboard", Keypress, false, Enum.ContextActionPriority.High.Value,
				Enum.KeyCode.W, Enum.KeyCode.U,
				Enum.KeyCode.A, Enum.KeyCode.H,
				Enum.KeyCode.S, Enum.KeyCode.J,
				Enum.KeyCode.D, Enum.KeyCode.K,
				Enum.KeyCode.E, Enum.KeyCode.I,
				Enum.KeyCode.Q, Enum.KeyCode.Y,
				Enum.KeyCode.Up, Enum.KeyCode.Down
			)
			ContextActionService:BindActionAtPriority("FreecamMousePan",          MousePan,   false, Enum.ContextActionPriority.High.Value, Enum.UserInputType.MouseMovement)
			ContextActionService:BindActionAtPriority("FreecamMouseWheel",        MouseWheel, false, Enum.ContextActionPriority.High.Value, Enum.UserInputType.MouseWheel)
			ContextActionService:BindActionAtPriority("FreecamGamepadButton",     GpButton,   false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonX, Enum.KeyCode.ButtonY)
			ContextActionService:BindActionAtPriority("FreecamGamepadTrigger",    Trigger,    false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonR2, Enum.KeyCode.ButtonL2)
			ContextActionService:BindActionAtPriority("FreecamGamepadThumbstick", Thumb,      false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Thumbstick1, Enum.KeyCode.Thumbstick2)
		end

		function Input.StopCapture()
			NavSpeed = 1
			Zero(Gamepad)
			Zero(Keyboard)
			Zero(Mouse)
			ContextActionService:UnbindAction("FreecamKeyboard")
			ContextActionService:UnbindAction("FreecamMousePan")
			ContextActionService:UnbindAction("FreecamMouseWheel")
			ContextActionService:UnbindAction("FreecamGamepadButton")
			ContextActionService:UnbindAction("FreecamGamepadTrigger")
			ContextActionService:UnbindAction("FreecamGamepadThumbstick")
		end
	end
end

------------------------------------------------------------------------

local function StepFreecam(Dt)
	local Vel = VelSpring:Update(Dt, Input.Vel(Dt))
	local Pan = PanSpring:Update(Dt, Input.Pan(Dt))
	local Fov = FovSpring:Update(Dt, Input.Fov(Dt))

	local ZoomFactor = math.sqrt(math.tan(math.rad(70/2))/math.tan(math.rad(CameraFov/2)))

	CameraFov = math.clamp(CameraFov + Fov*300*(Dt/ZoomFactor), 1, 120)
	CameraRot = CameraRot + Pan*Vector2.new(0.75, 1)*8*(Dt/ZoomFactor)
	CameraRot = Vector2.new(math.clamp(CameraRot.x, -math.rad(90), math.rad(90)), CameraRot.y%(2*math.pi))

	local CameraCFrame = CFrame.new(CameraPos)*CFrame.fromOrientation(CameraRot.x, CameraRot.y, 0)*CFrame.new(Vel*(State.Freecam.Speed * 1.28)*Dt)
	CameraPos = CameraCFrame.p

	Camera.CFrame = CameraCFrame
	Camera.Focus = CameraCFrame 
	Camera.FieldOfView = CameraFov
end

local function CheckMouseLockAvailability()
	local DevAllowsMouseLock = Players.LocalPlayer.DevEnableMouseLock
	local DevMovementModeIsScriptable = Players.LocalPlayer.DevComputerMovementMode == Enum.DevComputerMovementMode.Scriptable
	local UserHasMouseLockModeEnabled = GameSettings.ControlMode == Enum.ControlMode.MouseLockSwitch
	local UserHasClickToMoveEnabled =  GameSettings.ComputerMovementMode == Enum.ComputerMovementMode.ClickToMove
	local MouseLockAvailable = DevAllowsMouseLock and UserHasMouseLockModeEnabled and not UserHasClickToMoveEnabled and not DevMovementModeIsScriptable

	return MouseLockAvailable
end

------------------------------------------------------------------------

local PlayerState = {} do
	local MouseBehavior
	local MouseIconEnabled
	local CameraType
	local CameraFocus
	local CameraCFrame
	local CameraFieldOfView
	local ScreenGuis = {}
	local CoreGuis = {
		Backpack = true,
		Chat = true,
		Health = true,
		PlayerList = true,
	}
	local SetCores = {
		BadgesNotificationsActive = true,
		PointsNotificationsActive = true,
	}

	-- Save state and set up for freecam
	function PlayerState.Push()
		for Name in pairs(CoreGuis) do
			CoreGuis[Name] = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType[Name])
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType[Name], false)
		end
		for Name in pairs(SetCores) do
			SetCores[Name] = StarterGui:GetCore(Name)
			StarterGui:SetCore(Name, false)
		end

		CameraFieldOfView = Camera.FieldOfView
		Camera.FieldOfView = 70

		CameraType = Camera.CameraType
		Camera.CameraType = Enum.CameraType.Custom

		CameraCFrame = Camera.CFrame
		CameraFocus = Camera.Focus

		MouseIconEnabled = UserInputService.MouseIconEnabled
		UserInputService.MouseIconEnabled = false

		local FFlagSuccess, FFlagResult = pcall(function()
			return UserSettings():IsUserFeatureEnabled("UserExitFreecamBreaksWithShiftlock")
		end)
		if FFlagSuccess and FFlagResult and CheckMouseLockAvailability() then
			MouseBehavior = Enum.MouseBehavior.Default
		else
			MouseBehavior = UserInputService.MouseBehavior
		end
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end

	-- Restore state
	function PlayerState.Pop()
		for Name, IsEnabled in pairs(CoreGuis) do
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType[Name], IsEnabled)
		end
		for Name, IsEnabled in pairs(SetCores) do
			StarterGui:SetCore(Name, IsEnabled)
		end

		Camera.FieldOfView = CameraFieldOfView
		CameraFieldOfView = nil

		Camera.CameraType = CameraType
		CameraType = nil

		Camera.CFrame = CameraCFrame
		CameraCFrame = nil

		Camera.Focus = CameraFocus
		CameraFocus = nil

		UserInputService.MouseIconEnabled = MouseIconEnabled
		MouseIconEnabled = nil

		UserInputService.MouseBehavior = MouseBehavior
		MouseBehavior = nil
	end
end

local function StartFreecam()
	local CameraCFrame = Camera.CFrame
	CameraRot = Vector2.new(CameraCFrame:toEulerAnglesYXZ())
	CameraPos = CameraCFrame.Position
	CameraFov = Camera.FieldOfView

	VelSpring:Reset(Vector3.new())
	PanSpring:Reset(Vector2.new())
	FovSpring:Reset(0)

	PlayerState.Push()
	RunService:BindToRenderStep("Freecam", Enum.RenderPriority.Camera.Value, StepFreecam)
	Input.StartCapture()
end

local function StopFreecam()
	Input.StopCapture()
	RunService:UnbindFromRenderStep("Freecam")
	PlayerState.Pop()
end

------------------------------------------------------------------------



local function ConnectESP()
	if State.ESP.Connection then
		return
	end
	State.ESP.Connection = RunService.RenderStepped:Connect(function()
		local Camera = workspace.CurrentCamera
		if not Camera then
			return
		end
		local Viewport = Camera.ViewportSize

		if not (State.ESP.Enabled or State.ESP.Tracer or State.ESP.Arrows) then
			for _, Objects in State.ESP.Objects do
				for _, Drawing in Objects do
					if Drawing then
						Drawing.Visible = false
					end
				end
			end
			return
		end

		local Seen = {}
		for _, Player in Players:GetPlayers() do
			if Player ~= LocalPlayer then
				Seen[Player] = true

				local Objects = State.ESP.Objects[Player]
				if not Objects then
					local function Make(Kind: string): any
						local Ok, DrawingObject = pcall(Drawing.new, Kind)
						return if Ok then DrawingObject else nil
					end
					Objects = {
						Box = Make("Square"),
						Name = Make("Text"),
						Info = Make("Text"),
						Tracer = Make("Line"),
						Arrow = Make("Triangle"),
					}
					for _, Drawing in Objects do
						if Drawing then
							Drawing.Transparency = 1
						end
					end
					State.ESP.Objects[Player] = Objects
				end

				local Character = Player.Character
				local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				local Alive = Humanoid ~= nil and Humanoid.Health > 0 and Humanoid:GetState() ~= Enum.HumanoidStateType.Dead
				local Distance = if Root then (Camera.CFrame.Position - Root.Position).Magnitude else 0

				local RootPosition = Vector3.zero
				local OnScreen = false
				if Root then
					RootPosition = Camera:WorldToViewportPoint(Root.Position)
					local InFront = (Root.Position - Camera.CFrame.Position):Dot(Camera.CFrame.LookVector) > 0
					OnScreen = InFront
						and RootPosition.X >= 0
						and RootPosition.X <= Viewport.X
						and RootPosition.Y >= 0
						and RootPosition.Y <= Viewport.Y
				end

				local TeamColor: Color3? = Player.TeamColor.Color
				local MainColor = if State.ESP.TeamColor and TeamColor then TeamColor else Color3.fromRGB(255, 255, 255)
				local TracerColor = if State.ESP.TracerTeamColor and TeamColor then TeamColor else Color3.fromRGB(255, 255, 255)
				local ArrowColor = if State.ESP.ArrowsTeamColor and TeamColor then TeamColor else Color3.fromRGB(255, 255, 255)

				local BoxHeight = 0
				local BoxWidth = 0
				local BoxX = 0
				local BoxY = 0
				if Root and OnScreen and Character then
					local BoundsCFrame, BoundsSize = Character:GetBoundingBox()
					local MinX, MinY = math.huge, math.huge
					local MaxX, MaxY = -math.huge, -math.huge
					for _, Sx in { -1, 1 } do
						for _, Sy in { -1, 1 } do
							for _, Sz in { -1, 1 } do
								local Corner = BoundsCFrame * Vector3.new(BoundsSize.X / 2 * Sx, BoundsSize.Y / 2 * Sy, BoundsSize.Z / 2 * Sz)
								local Projected = Camera:WorldToViewportPoint(Corner)
								MinX = math.min(MinX, Projected.X)
								MaxX = math.max(MaxX, Projected.X)
								MinY = math.min(MinY, Projected.Y)
								MaxY = math.max(MaxY, Projected.Y)
							end
						end
					end
					BoxX = MinX
					BoxY = MinY
					BoxWidth = MaxX - MinX
					BoxHeight = MaxY - MinY
				end

				if Objects.Box and Root and OnScreen then
					Objects.Box.Position = Vector2.new(BoxX, BoxY)
					Objects.Box.Size = Vector2.new(BoxWidth, BoxHeight)
					Objects.Box.Color = MainColor
					Objects.Box.Filled = false
					Objects.Box.Thickness = 1
				end
				if Objects.Box then
					Objects.Box.Visible = State.ESP.Enabled and Alive and Root ~= nil and OnScreen
				end

				if Objects.Name and Root and OnScreen then
					Objects.Name.Text = Player.DisplayName
					Objects.Name.Position = Vector2.new(RootPosition.X, if State.ESP.Distance or State.ESP.Health then BoxY - 43 else BoxY - 22)
					Objects.Name.Size = 16
					Objects.Name.Color = MainColor
					Objects.Name.Center = true
					Objects.Name.Outline = true
				end
				if Objects.Name then
					Objects.Name.Visible = State.ESP.Enabled and State.ESP.Name and Alive and Root ~= nil and OnScreen
				end

				local ShowInfo = State.ESP.Enabled and Alive and Root ~= nil and OnScreen and (State.ESP.Distance or State.ESP.Health)
				if Objects.Info and ShowInfo then
					local InfoText = ""
					if State.ESP.Distance then
						InfoText = InfoText .. `[{math.floor(Distance)}] `
					end
					if State.ESP.Health and Humanoid then
						InfoText = InfoText .. `[{math.floor(Humanoid.Health)}/{math.floor(Humanoid.MaxHealth)}] [{math.floor(Humanoid.Health / math.max(Humanoid.MaxHealth, 1) * 100)}%]`
					end
					Objects.Info.Text = InfoText
					Objects.Info.Position = Vector2.new(RootPosition.X, BoxY - 21)
					Objects.Info.Size = 14
					Objects.Info.Color = Color3.fromRGB(255, 255, 255)
					Objects.Info.Center = true
					Objects.Info.Outline = true
				end
				if Objects.Info then
					Objects.Info.Visible = ShowInfo
				end

				if Objects.Tracer and Root and OnScreen then
					Objects.Tracer.From = Vector2.new(Viewport.X / 2, Viewport.Y)
					Objects.Tracer.To = Vector2.new(RootPosition.X, BoxY + BoxHeight)
					Objects.Tracer.Color = TracerColor
					Objects.Tracer.Thickness = 1
					Objects.Tracer.Transparency = math.clamp(1 - Distance / 200, 0.25, 0.75)
				end
				if Objects.Tracer then
					Objects.Tracer.Visible = State.ESP.Tracer and Alive and Root ~= nil and OnScreen
				end

				if Objects.Arrow and Root and not OnScreen then
					local ToTarget = Root.Position - Camera.CFrame.Position
					local RelX = ToTarget:Dot(Camera.CFrame.RightVector)
					local RelY = ToTarget:Dot(Camera.CFrame.UpVector)
					local RelZ = ToTarget:Dot(Camera.CFrame.LookVector)
					if RelZ < 0 then
						RelX = -RelX
						RelY = -RelY
					end
					local Angle = math.atan2(RelY, RelX)
					local Direction = Vector2.new(math.cos(Angle), -math.sin(Angle))
					local Center = Vector2.new(Viewport.X / 2, Viewport.Y / 2)
						+ Vector2.new(Direction.X * 110, Direction.Y * 110)
					local Perpendicular = Vector2.new(-Direction.Y, Direction.X)
					Objects.Arrow.PointA = Center + Direction * 9
					Objects.Arrow.PointB = Center - Direction * 7 + Perpendicular * 7
					Objects.Arrow.PointC = Center - Direction * 7 - Perpendicular * 7
					Objects.Arrow.Color = ArrowColor
					Objects.Arrow.Filled = true
					Objects.Arrow.Thickness = 1
				end
				if Objects.Arrow then
					Objects.Arrow.Visible = State.ESP.Arrows and Alive and Root ~= nil and not OnScreen
				end
			end
		end

		for Player, Objects in State.ESP.Objects do
			if not Seen[Player] then
				for _, Drawing in Objects do
					if Drawing then
						Drawing:Remove()
					end
				end
				State.ESP.Objects[Player] = nil
			end
		end
	end)
end

if typeof(Drawing) == "table" and typeof(Drawing.new) == "function" then
	ConnectESP()
end

if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
	makefolder("Centurion")
end

State.SavedTPsPlace = tostring(game.PlaceId)

if typeof(readfile) == "function" and typeof(isfile) == "function" and isfile("Centurion/SavedTPs.json") then
	local Ok, Data = pcall(function()
		return HttpService:JSONDecode(readfile("Centurion/SavedTPs.json"))
	end)
	if Ok and typeof(Data) == "table" then
		local PlaceData = Data[State.SavedTPsPlace]
		local IsNested = false
		if typeof(PlaceData) == "table" then
			local _, First = next(PlaceData)
			IsNested = First == nil or typeof(First) == "table"
		end
		if IsNested then
			State.SavedTPsAll = Data :: { [string]: { [string]: { number } } }
			State.SavedTPs = PlaceData :: { [string]: { number } }
		else
			State.SavedTPs = Data :: { [string]: { number } }
			State.SavedTPsAll[State.SavedTPsPlace] = State.SavedTPs
		end
	end
end

if typeof(readfile) == "function" and typeof(isfile) == "function" and isfile("Centurion/Skids.json") then
	local Ok, Data = pcall(function()
		return HttpService:JSONDecode(readfile("Centurion/Skids.json"))
	end)
	if Ok and typeof(Data) == "table" then
		State.Skids = Data :: { [string]: any }
	end
end

local function CopyToClipboard(Text: string): boolean
	if typeof(setclipboard) == "function" then
		setclipboard(Text)
		return true
	elseif typeof(toclipboard) == "function" then
		toclipboard(Text)
		return true
	end
	return false
end

local function SetSunRays(Enabled: boolean)
	local Effect = Lighting:FindFirstChildOfClass("SunRaysEffect") :: SunRaysEffect?
	if not Effect then
		if not Enabled then
			State.SunRays.Enabled = false
			return
		end
		Effect = Instance.new("SunRaysEffect")
		Effect.Parent = Lighting
	end

	if State.Defaults.SunRaysIntensity == nil then
		State.Defaults.SunRaysIntensity = Effect.Intensity
		State.Defaults.SunRaysSpread = Effect.Spread
		State.Defaults.SunRaysEnabled = Effect.Enabled
	end

	if Enabled then
		Effect.Intensity = 0.3
		Effect.Spread = 1
		Effect.Enabled = true
	else
		Effect.Intensity = State.Defaults.SunRaysIntensity :: number
		Effect.Spread = State.Defaults.SunRaysSpread :: number
		Effect.Enabled = State.Defaults.SunRaysEnabled :: boolean
	end

	State.SunRays.Enabled = Enabled
end

local function SetBloom(Enabled: boolean)
	local Effect = Lighting:FindFirstChildOfClass("BloomEffect") :: BloomEffect?
	if not Effect then
		if not Enabled then
			State.Bloom.Enabled = false
			return
		end
		Effect = Instance.new("BloomEffect")
		Effect.Parent = Lighting
	end

	if State.Defaults.BloomIntensity == nil then
		State.Defaults.BloomIntensity = Effect.Intensity
		State.Defaults.BloomSize = Effect.Size
		State.Defaults.BloomThreshold = Effect.Threshold
		State.Defaults.BloomEnabled = Effect.Enabled
	end

	if Enabled then
		Effect.Intensity = 0.7
		Effect.Size = 32
		Effect.Threshold = 0.85
		Effect.Enabled = true
	else
		Effect.Intensity = State.Defaults.BloomIntensity :: number
		Effect.Size = State.Defaults.BloomSize :: number
		Effect.Threshold = State.Defaults.BloomThreshold :: number
		Effect.Enabled = State.Defaults.BloomEnabled :: boolean
	end

	State.Bloom.Enabled = Enabled
end

local function SetDepth(Enabled: boolean)
	local Effect = Lighting:FindFirstChildOfClass("DepthOfFieldEffect") :: DepthOfFieldEffect?
	if not Effect then
		if not Enabled then
			State.Depth.Enabled = false
			return
		end
		Effect = Instance.new("DepthOfFieldEffect")
		Effect.Parent = Lighting
	end

	if State.Defaults.DepthFarIntensity == nil then
		State.Defaults.DepthFarIntensity = Effect.FarIntensity
		State.Defaults.DepthFocusDistance = Effect.FocusDistance
		State.Defaults.DepthInFocusRadius = Effect.InFocusRadius
		State.Defaults.DepthNearIntensity = Effect.NearIntensity
		State.Defaults.DepthEnabled = Effect.Enabled
	end

	if Enabled then
		Effect.FarIntensity = 0.05
		Effect.FocusDistance = 1
		Effect.InFocusRadius = 20
		Effect.NearIntensity = 0
		Effect.Enabled = true
	else
		Effect.FarIntensity = State.Defaults.DepthFarIntensity :: number
		Effect.FocusDistance = State.Defaults.DepthFocusDistance :: number
		Effect.InFocusRadius = State.Defaults.DepthInFocusRadius :: number
		Effect.NearIntensity = State.Defaults.DepthNearIntensity :: number
		Effect.Enabled = State.Defaults.DepthEnabled :: boolean
	end

	State.Depth.Enabled = Enabled
end

local function SetLightingColor(Enabled: boolean)
	local Effect = Lighting:FindFirstChildOfClass("ColorCorrectionEffect") :: ColorCorrectionEffect?
	if not Effect then
		if not Enabled then
			State.LightingColor.Enabled = false
			return
		end
		Effect = Instance.new("ColorCorrectionEffect")
		Effect.Parent = Lighting
	end

	if State.Defaults.ColorSaturation == nil then
		State.Defaults.ColorSaturation = Effect.Saturation
		State.Defaults.ColorBrightness = Effect.Brightness
		State.Defaults.ColorTint = Effect.TintColor
		State.Defaults.ColorEnabled = Effect.Enabled
	end

	if Enabled then
		Effect.Saturation = 0.5
		Effect.Brightness = 0.1
		Effect.TintColor = Color3.fromRGB(200, 200, 200)
		Effect.Enabled = true
	else
		Effect.Saturation = State.Defaults.ColorSaturation :: number
		Effect.Brightness = State.Defaults.ColorBrightness :: number
		Effect.TintColor = State.Defaults.ColorTint :: Color3
		Effect.Enabled = State.Defaults.ColorEnabled :: boolean
	end

	State.LightingColor.Enabled = Enabled
end

local function SetBlur(Enabled: boolean)
	local Effect = Lighting:FindFirstChildOfClass("BlurEffect") :: BlurEffect?
	if not Effect then
		if not Enabled then
			State.Blur.Enabled = false
			return
		end
		Effect = Instance.new("BlurEffect")
		Effect.Parent = Lighting
	end

	if State.Defaults.BlurSize == nil then
		State.Defaults.BlurSize = Effect.Size
		State.Defaults.BlurEnabled = Effect.Enabled
	end

	if Enabled then
		Effect.Size = 3
		Effect.Enabled = true
	else
		Effect.Size = State.Defaults.BlurSize :: number
		Effect.Enabled = State.Defaults.BlurEnabled :: boolean
	end

	State.Blur.Enabled = Enabled
end

local function SetLightingTime(Enabled: boolean)
	if Enabled then
		if State.Defaults.ClockTime == nil then
			State.Defaults.ClockTime = Lighting.ClockTime
		end

		if State.LightingTime.Value ~= nil then
			Lighting.ClockTime = State.LightingTime.Value
		end

		if not State.LightingTime.Connection then
			State.LightingTime.Connection = RunService.Heartbeat:Connect(function()
				if State.LightingTime.Value ~= nil then
					Lighting.ClockTime = State.LightingTime.Value
				end
			end)
		end
	else
		if State.LightingTime.Connection then
			State.LightingTime.Connection:Disconnect()
			State.LightingTime.Connection = nil
		end

		if State.Defaults.ClockTime ~= nil then
			Lighting.ClockTime = State.Defaults.ClockTime
		end
	end

	State.LightingTime.Enabled = Enabled
end

local function DisableNoclipConnections()
	if typeof(getconnections) ~= "function" or typeof(checkcaller) ~= "function" then
		return
	end

	for _, Connection in getconnections(RunService.Stepped) do
		if Connection.Function and not checkcaller(Connection.Function) then
			Connection:Disable()
			table.insert(State.Noclip.DisabledConnections, Connection)
		end
	end
end

local function RestoreNoclipConnections()
	for _, Connection in State.Noclip.DisabledConnections do
		Connection:Enable()
	end
	table.clear(State.Noclip.DisabledConnections)
end

local function EnableNoclip()
	if State.Noclip.Enabled then
		return
	end

	State.Noclip.Enabled = true
	DisableNoclipConnections()

	local LastNoclipCharacter: Model? = nil
	State.Noclip.Connection = RunService.Stepped:Connect(function()
		local Character = LocalPlayer.Character
		if not Character then
			return
		end
		if Character ~= LastNoclipCharacter then
			LastNoclipCharacter = Character
			table.clear(State.Noclip.Modified)
			DisableNoclipConnections()
		end
		for _, Part in Character:GetDescendants() do
			if Part:IsA("BasePart") or Part:IsA("Part") or Part:IsA("MeshPart") then
				State.Noclip.Modified[Part] = true
				Part.CanCollide = false
				Part.CanQuery = false
				Part.CanTouch = false
			end
		end
	end)
end

local function DisableNoclip()
	if not State.Noclip.Enabled then
		return
	end

	State.Noclip.Enabled = false
	if State.Noclip.Connection then
		State.Noclip.Connection:Disconnect()
		State.Noclip.Connection = nil
	end
	RestoreNoclipConnections()

	for Part in State.Noclip.Modified do
		Part.CanCollide = true
		Part.CanQuery = true
		Part.CanTouch = true
	end
	table.clear(State.Noclip.Modified)
end


local function SetAntiFling(Enabled: boolean)
	if Enabled then
		if not State.Noclip.Enabled then
			State.AntiFling.NoclipForced = true
			EnableNoclip()
		elseif State.Fly.NoclipForced then
			State.AntiFling.NoclipForced = true
		end

		State.AntiFling.PreConnection = RunService.PreSimulation:Connect(function()
			local Character = LocalPlayer.Character
			local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not Root then
				return
			end
			if State.AntiFling.NoclipForced and not State.Noclip.Enabled then
				EnableNoclip()
			end

			local Vel = Root.AssemblyLinearVelocity
			if Vel.X <= 100 and Vel.X >= -100 and Vel.Y <= 150 and Vel.Y >= -100 and Vel.Z <= 100 and Vel.Z >= -100 then
				State.AntiFling.LastSafe = Root.CFrame
				State.AntiFling.LastSafeRotation = Root.CFrame - Root.CFrame.Position
			end
		end)

		State.AntiFling.Connection = RunService.PostSimulation:Connect(function()
			local Character = LocalPlayer.Character
			local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if not Root then
				return
			end
			local Vel = Root.AssemblyLinearVelocity
			local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
			if Humanoid and not State.Fly.Enabled and Humanoid:GetState() == Enum.HumanoidStateType.Physics then
				Humanoid.PlatformStand = false
				Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
			if Vel.X > 150 or Vel.X < -150 or Vel.Y > 150 or Vel.Y < -150 or Vel.Z > 150 or Vel.Z < -150 then
				Root.AssemblyLinearVelocity = Vector3.zero
				Root.AssemblyAngularVelocity = Vector3.zero
				if State.AntiFling.LastSafe ~= nil then
					Root.CFrame = State.AntiFling.LastSafe
				end
				if State.AntiFling.LastSafeRotation ~= nil then
					Root.CFrame = CFrame.new(Root.CFrame.Position) * State.AntiFling.LastSafeRotation
				end
			end
		end)
	else
		if State.AntiFling.NoclipForced then
			State.AntiFling.NoclipForced = false
			DisableNoclip()
		end

		if State.AntiFling.PreConnection then
			State.AntiFling.PreConnection:Disconnect()
			State.AntiFling.PreConnection = nil
		end
		if State.AntiFling.Connection then
			State.AntiFling.Connection:Disconnect()
			State.AntiFling.Connection = nil
		end
		State.AntiFling.LastSafe = nil
		State.AntiFling.LastSafeRotation = nil
	end

	State.AntiFling.Enabled = Enabled
end

local function QueueOnTeleport()
	if typeof(queue_on_teleport) == "function" then
		pcall(function()
			queue_on_teleport(game:HttpGet("https://raw.githubusercontent.com/com-display-name/script/refs/heads/main/main.lua"))
		end)
	end
end

local function AttemptAutoRejoin()
	if State.AutoRejoin.Rejoining then
		return
	end
	State.AutoRejoin.Rejoining = true
	QueueOnTeleport()
	task.spawn(function()
		for _ = 1, 10 do
			if not State.AutoRejoin.Enabled then
				State.AutoRejoin.Rejoining = false
				return
			end
			pcall(function()
				TeleportService:Teleport(game.PlaceId, LocalPlayer)
			end)
			task.wait(2)
		end
		State.AutoRejoin.Rejoining = false
	end)
end

local function EnableAutoRejoin()
	State.AutoRejoin.Enabled = true

	if not State.AutoRejoin.Connection then
		State.AutoRejoin.Connection = RunService.Heartbeat:Connect(function()
			if not State.AutoRejoin.Enabled then
				return
			end

			local PromptGui = CoreGui:FindFirstChild("RobloxPromptGui")
			local PromptOverlay = PromptGui and PromptGui:FindFirstChild("promptOverlay")
			if not PromptOverlay then
				return
			end

			for _, Child in PromptOverlay:GetChildren() do
				if Child:IsA("GuiObject") and Child.Visible then
					if Child.Name == "ErrorPrompt" and GuiService:GetErrorCode() == Enum.ConnectionError.DisconnectLuaKick then
						AttemptAutoRejoin()
						return
					end

					for _, Descendant in Child:GetDescendants() do
						if (Descendant:IsA("TextLabel") or Descendant:IsA("TextButton")) and Descendant.Visible then
							if (Descendant.Text .. " " .. Descendant.ContentText):lower():find("kicked", 1, true) then
								AttemptAutoRejoin()
								return
							end
						end
					end
				end
			end
		end)
	end
end

local function DisableAutoRejoin()
	State.AutoRejoin.Enabled = false
	if State.AutoRejoin.Connection then
		State.AutoRejoin.Connection:Disconnect()
		State.AutoRejoin.Connection = nil
	end
end

if typeof(readfile) == "function" and typeof(isfile) == "function" and isfile("Centurion/Settings.json") then
	local Ok, Data = pcall(function()
		return HttpService:JSONDecode(readfile("Centurion/Settings.json"))
	end)
	if Ok and typeof(Data) == "table" then
		if typeof(Data.Prefix) == "string" and #Data.Prefix == 1 then
			State.Prefix = Data.Prefix
		end
		if typeof(Data.ESP) == "table" then
			if typeof(Data.ESP.Enabled) == "boolean" then
				State.ESP.Enabled = Data.ESP.Enabled
			end
			if typeof(Data.ESP.Name) == "boolean" then
				State.ESP.Name = Data.ESP.Name
			end
			if typeof(Data.ESP.Health) == "boolean" then
				State.ESP.Health = Data.ESP.Health
			end
			if typeof(Data.ESP.Distance) == "boolean" then
				State.ESP.Distance = Data.ESP.Distance
			end
			if typeof(Data.ESP.TeamColor) == "boolean" then
				State.ESP.TeamColor = Data.ESP.TeamColor
			end
			if typeof(Data.ESP.Tracer) == "boolean" then
				State.ESP.Tracer = Data.ESP.Tracer
			end
			if typeof(Data.ESP.TracerTeamColor) == "boolean" then
				State.ESP.TracerTeamColor = Data.ESP.TracerTeamColor
			end
			if typeof(Data.ESP.Arrows) == "boolean" then
				State.ESP.Arrows = Data.ESP.Arrows
			end
			if typeof(Data.ESP.ArrowsTeamColor) == "boolean" then
				State.ESP.ArrowsTeamColor = Data.ESP.ArrowsTeamColor
			end
		end
		if typeof(Data.FlySpeed) == "number" then
			State.Fly.Speed = Data.FlySpeed
		end
		if typeof(Data.SpeedValue) == "number" and Data.SpeedValue > 0 then
			State.Speed.Value = Data.SpeedValue
		end
		if typeof(Data.FloatSpeed) == "number" and Data.FloatSpeed > 0 then
			State.Float.Speed = Data.FloatSpeed
		end
		if typeof(Data.FreecamSpeed) == "number" then
			State.Freecam.Speed = Data.FreecamSpeed
		end
		if typeof(Data.WalkFlingStrength) == "number" then
			State.WalkFling.Strength = math.min(Data.WalkFlingStrength, 1000)
		end
		if typeof(Data.Defaults) == "table" then
			local SavedDefaults = Data.Defaults
			if typeof(SavedDefaults.HipHeight) == "number" then
				State.Defaults.HipHeight = SavedDefaults.HipHeight
			end
			if typeof(SavedDefaults.WalkSpeed) == "number" then
				State.Defaults.WalkSpeed = SavedDefaults.WalkSpeed
			end
			if typeof(SavedDefaults.CameraType) == "string" then
				local TypeOk, CameraType = pcall(function()
					return Enum.CameraType[SavedDefaults.CameraType]
				end)
				if TypeOk then
					State.Defaults.CameraType = CameraType
				end
			end
			if typeof(SavedDefaults.FieldOfView) == "number" then
				State.Defaults.FieldOfView = SavedDefaults.FieldOfView
			end
			if typeof(SavedDefaults.CameraMaxZoomDistance) == "number" then
				State.Defaults.CameraMaxZoomDistance = SavedDefaults.CameraMaxZoomDistance
			end
			if typeof(SavedDefaults.CameraMinZoomDistance) == "number" then
				State.Defaults.CameraMinZoomDistance = SavedDefaults.CameraMinZoomDistance
			end
			if typeof(SavedDefaults.Gravity) == "number" then
				State.Defaults.Gravity = SavedDefaults.Gravity
			end
			if typeof(SavedDefaults.ClockTime) == "number" then
				State.Defaults.ClockTime = SavedDefaults.ClockTime
			end
			if typeof(SavedDefaults.CameraMode) == "string" then
				local TypeOk, CameraMode = pcall(function()
					return Enum.CameraMode[SavedDefaults.CameraMode]
				end)
				if TypeOk then
					State.Defaults.CameraMode = CameraMode
				end
			end
			if typeof(SavedDefaults.Brightness) == "number" then
				State.Defaults.Brightness = SavedDefaults.Brightness
			end
			if typeof(SavedDefaults.FogEnd) == "number" then
				State.Defaults.FogEnd = SavedDefaults.FogEnd
			end
			if typeof(SavedDefaults.GlobalShadows) == "boolean" then
				State.Defaults.GlobalShadows = SavedDefaults.GlobalShadows
			end
			if typeof(SavedDefaults.Ambient) == "table" then
				State.Defaults.Ambient = Color3.fromRGB(SavedDefaults.Ambient[1] * 255, SavedDefaults.Ambient[2] * 255, SavedDefaults.Ambient[3] * 255)
			end
			if typeof(SavedDefaults.OutdoorAmbient) == "table" then
				State.Defaults.OutdoorAmbient = Color3.fromRGB(SavedDefaults.OutdoorAmbient[1] * 255, SavedDefaults.OutdoorAmbient[2] * 255, SavedDefaults.OutdoorAmbient[3] * 255)
			end
			if typeof(SavedDefaults.SunRaysIntensity) == "number" then
				State.Defaults.SunRaysIntensity = SavedDefaults.SunRaysIntensity
			end
			if typeof(SavedDefaults.SunRaysSpread) == "number" then
				State.Defaults.SunRaysSpread = SavedDefaults.SunRaysSpread
			end
			if typeof(SavedDefaults.SunRaysEnabled) == "boolean" then
				State.Defaults.SunRaysEnabled = SavedDefaults.SunRaysEnabled
			end
			if typeof(SavedDefaults.BloomIntensity) == "number" then
				State.Defaults.BloomIntensity = SavedDefaults.BloomIntensity
			end
			if typeof(SavedDefaults.BloomSize) == "number" then
				State.Defaults.BloomSize = SavedDefaults.BloomSize
			end
			if typeof(SavedDefaults.BloomThreshold) == "number" then
				State.Defaults.BloomThreshold = SavedDefaults.BloomThreshold
			end
			if typeof(SavedDefaults.BloomEnabled) == "boolean" then
				State.Defaults.BloomEnabled = SavedDefaults.BloomEnabled
			end
			if typeof(SavedDefaults.DepthFarIntensity) == "number" then
				State.Defaults.DepthFarIntensity = SavedDefaults.DepthFarIntensity
			end
			if typeof(SavedDefaults.DepthFocusDistance) == "number" then
				State.Defaults.DepthFocusDistance = SavedDefaults.DepthFocusDistance
			end
			if typeof(SavedDefaults.DepthInFocusRadius) == "number" then
				State.Defaults.DepthInFocusRadius = SavedDefaults.DepthInFocusRadius
			end
			if typeof(SavedDefaults.DepthNearIntensity) == "number" then
				State.Defaults.DepthNearIntensity = SavedDefaults.DepthNearIntensity
			end
			if typeof(SavedDefaults.DepthEnabled) == "boolean" then
				State.Defaults.DepthEnabled = SavedDefaults.DepthEnabled
			end
			if typeof(SavedDefaults.ColorSaturation) == "number" then
				State.Defaults.ColorSaturation = SavedDefaults.ColorSaturation
			end
			if typeof(SavedDefaults.ColorBrightness) == "number" then
				State.Defaults.ColorBrightness = SavedDefaults.ColorBrightness
			end
			if typeof(SavedDefaults.ColorTint) == "table" then
				State.Defaults.ColorTint = Color3.fromRGB(SavedDefaults.ColorTint[1] * 255, SavedDefaults.ColorTint[2] * 255, SavedDefaults.ColorTint[3] * 255)
			end
			if typeof(SavedDefaults.ColorEnabled) == "boolean" then
				State.Defaults.ColorEnabled = SavedDefaults.ColorEnabled
			end
			if typeof(SavedDefaults.BlurSize) == "number" then
				State.Defaults.BlurSize = SavedDefaults.BlurSize
			end
			if typeof(SavedDefaults.BlurEnabled) == "boolean" then
				State.Defaults.BlurEnabled = SavedDefaults.BlurEnabled
			end
		end
		if Data.FullBright == true then
			if State.Defaults.Brightness == nil then
				State.Defaults.Brightness = Lighting.Brightness
				State.Defaults.FogEnd = Lighting.FogEnd
				State.Defaults.Ambient = Lighting.Ambient
				State.Defaults.OutdoorAmbient = Lighting.OutdoorAmbient
				State.Defaults.GlobalShadows = Lighting.GlobalShadows
			end
			State.FullBright.Enabled = true
			Lighting.Brightness = 2
			Lighting.FogEnd = 100000
			Lighting.Ambient = Color3.fromRGB(255, 255, 255)
			Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
			Lighting.GlobalShadows = false
		end
		if Data.SunRays == true then
			SetSunRays(true)
		end
		if Data.Bloom == true then
			SetBloom(true)
		end
		if Data.Depth == true then
			SetDepth(true)
		end
		if Data.LightingColor == true then
			SetLightingColor(true)
		end
		if Data.Blur == true then
			SetBlur(true)
		end
		if typeof(Data.ClockTimeValue) == "number" then
			State.LightingTime.Value = Data.ClockTimeValue
		end
		if Data.LightingTime == true then
			SetLightingTime(true)
		end
		if Data.AntiFling == true then
			SetAntiFling(true)
		end
		if Data.AutoRejoin == true then
			EnableAutoRejoin()
		end
	end
end

for _, Player in Players:GetPlayers() do
	local Skid = State.Skids[tostring(Player.UserId)]
	if Skid then
		if CenturionUI.Notify then
			CenturionUI.Notify(`Skid in server: {Player.Name} ({Player.UserId}) — {Skid.Reason}`, false, "Skid alert")
		end
		Notify("Skid detected", `{Player.Name} ({Player.UserId}): {Skid.Reason}`, "error")
	end
end

State.SkidWatch = Players.PlayerAdded:Connect(function(Player)
	local Skid = State.Skids[tostring(Player.UserId)]
	if Skid then
		if CenturionUI.Notify then
			CenturionUI.Notify(`Skid joined: {Player.Name} ({Player.UserId}) — {Skid.Reason}`, false, "Skid alert")
		end
		Notify("Skid detected", `{Player.Name} ({Player.UserId}): {Skid.Reason}`, "error")
	end
end)


local function HandleChat(Player: Instance?, Message: string, Source: string?)
	if Player ~= LocalPlayer then
		return
	end

	if State.ChatDebug then
		Notify("Chat debug", `{Source or "?"}: {Message}`)
	end

	local Prefix = State.Prefix
	if Message:sub(1, #Prefix) ~= Prefix then
		return
	end

	local Command = Message:sub(#Prefix + 1)
	if Command:match("^%s*$") then
		return
	end

	local Now = os.clock()
	if State.LastChat.Text == Message and Now - State.LastChat.At < 1 then
		return
	end
	State.LastChat.Text = Message
	State.LastChat.At = Now

	local Ok, Result = pcall(Centurion.execute_text, Command)

	if not Ok then
		Notify("Chat command failed", "Failed to execute command", "error")
	elseif Result.response then
		if Result.response.message ~= "" then
			Notify("Chat command", Result.response.message, if Result.response.success then "success" else "error")
		end
	else
		Notify("Chat command", "Command executed", "success")
	end

	if CenturionUI.Notify then
		if not Ok then
			CenturionUI.Notify("Failed to execute command", false, "Chat command")
		elseif Result.response then
			if Result.response.message ~= "" then
				CenturionUI.Notify(Result.response.message, Result.response.success, "Chat command")
			end
		else
			CenturionUI.Notify("Command executed", true, "Chat command")
		end
	end
end

table.insert(State.ChatConnections, TextChatService.SendingMessage:Connect(function(Message)
	HandleChat(LocalPlayer, Message.Text, "SendingMessage")
end))

local function RegisterCommand(Name, Definition)
	local Callback = Definition.callback
	Definition.callback = function(Ctx, ...)
		local Packed = table.pack(...)
		for i = 1, Packed.n do
			local Arg = Packed[i]
			if typeof(Arg) == "number" and Arg ~= Arg then
				Ctx.error("NaN is not a valid value.")
				return
			end
		end

		local Ok, Result = pcall(Callback, Ctx, table.unpack(Packed, 1, Packed.n))
		if not Ok then
			Ctx.error(tostring(Result))
			return
		end
		return Result
	end
	Centurion.register_command(Name, Definition)
end

local function DestroyAll()
	SaveSettings()
	pcall(function()
		if State.RespawnConnection then
			State.RespawnConnection:Disconnect()
			State.RespawnConnection = nil
		end
	end)

	pcall(function()
		if State.Noclip.Enabled then
			State.Noclip.Enabled = false
			if State.Noclip.Connection then
				State.Noclip.Connection:Disconnect()
				State.Noclip.Connection = nil
			end
			for _, Connection in State.Noclip.DisabledConnections do
				Connection:Enable()
			end
			table.clear(State.Noclip.DisabledConnections)
			for Part in State.Noclip.Modified do
				Part.CanCollide = true
				Part.CanQuery = true
				Part.CanTouch = true
			end
			table.clear(State.Noclip.Modified)
		end
	end)

	pcall(function()
		if State.Follow.Connection then
			State.Follow.Connection:Disconnect()
			State.Follow.Connection = nil
			State.Follow.Target = nil
		end
		if State.Follow.RemovingConnection then
			State.Follow.RemovingConnection:Disconnect()
			State.Follow.RemovingConnection = nil
		end
	end)

	pcall(function()
		if State.View.Target then
			State.View.Target = nil
			if State.View.Connection then
				State.View.Connection:Disconnect()
				State.View.Connection = nil
			end
			if State.View.OwnConnection then
				State.View.OwnConnection:Disconnect()
				State.View.OwnConnection = nil
			end
			if State.View.RemovingConnection then
				State.View.RemovingConnection:Disconnect()
				State.View.RemovingConnection = nil
			end
			local Camera = workspace.CurrentCamera
			if Camera then
				local SavedSubject = State.Defaults.CameraSubject
				if SavedSubject and SavedSubject.Parent then
					Camera.CameraSubject = SavedSubject
				else
					local Character = LocalPlayer.Character
					local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
					if Humanoid then
						Camera.CameraSubject = Humanoid
					end
				end
				Camera.CameraType = State.Defaults.CameraType or Enum.CameraType.Custom
			end
		end
	end)

	pcall(function()
		if State.Glue.Target then
			State.Glue.Target = nil
			if State.Glue.Connection then
				State.Glue.Connection:Disconnect()
				State.Glue.Connection = nil
			end
			if State.Glue.RemovingConnection then
				State.Glue.RemovingConnection:Disconnect()
				State.Glue.RemovingConnection = nil
			end
			if State.Glue.Root and State.Glue.Root.Parent then
				State.Glue.Root.AssemblyLinearVelocity = Vector3.zero
				State.Glue.Root.AssemblyAngularVelocity = Vector3.zero
			end
			if State.Glue.Root and State.Glue.OriginalPart and typeof(sethiddenproperty) == "function" then
				pcall(sethiddenproperty, State.Glue.Root, "PhysicsRepRootPart", State.Glue.OriginalPart)
			end
			if State.Glue.Root and typeof(sethiddenproperty) == "function" then
				if State.Glue.OriginalRef ~= nil then
					pcall(sethiddenproperty, State.Glue.Root, "PhysicsRepRootRef", State.Glue.OriginalRef)
				elseif State.Glue.OriginalPart and typeof(InstanceHandle and InstanceHandle.new) == "function" then
					pcall(sethiddenproperty, State.Glue.Root, "PhysicsRepRootRef", InstanceHandle.new(State.Glue.OriginalPart))
				end
			end
			if State.Glue.Root and State.Glue.Root.Parent then
				State.Glue.Root.CFrame = State.Glue.Root.CFrame
				State.Glue.Root.AssemblyLinearVelocity = Vector3.zero
				State.Glue.Root.AssemblyAngularVelocity = Vector3.zero
			end
			if State.Glue.Humanoid and State.Glue.Humanoid.Parent then
				State.Glue.Humanoid.PlatformStand = State.Glue.PreviousPlatformStand
			end
			if State.Glue.SimulationRadius ~= nil then
				pcall(function()
					LocalPlayer.SimulationRadius = State.Glue.SimulationRadius :: number
				end)
			end
			State.Glue.Root = nil
			State.Glue.Character = nil
			State.Glue.Humanoid = nil
			State.Glue.PreviousPlatformStand = false
			State.Glue.SimulationRadius = nil
			State.Glue.TargetCharacter = nil
			State.Glue.TargetRoot = nil
			State.Glue.AppliedPart = nil
			State.Glue.OriginalPart = nil
			State.Glue.OriginalRef = nil
		end
	end)

	pcall(function()
		if State.Fly.Enabled then
			State.Fly.Enabled = false
			State.Fly.NoclipForced = false
			State.Fly.YLevel = nil
			if State.Fly.Connection then
				State.Fly.Connection:Disconnect()
				State.Fly.Connection = nil
			end
			if State.Fly.PlatformStandSaved then
				local Character = LocalPlayer.Character
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				if Humanoid then
					local PreviousPlatformStand = State.Fly.PreviousPlatformStand
					pcall(function()
						Humanoid.PlatformStand = PreviousPlatformStand
					end)
				end
				State.Fly.PlatformStandSaved = false
				State.Fly.Humanoid = nil
			end
		end
	end)

	pcall(function()
		if State.WalkFling.Enabled then
			State.WalkFling.Enabled = false
			State.WalkFling.Thread = nil
		end
	end)

	pcall(function()
		for _, Connection in State.ChatConnections do
			Connection:Disconnect()
		end
		table.clear(State.ChatConnections)
	end)

	pcall(function()
		if State.SkidWatch then
			State.SkidWatch:Disconnect()
			State.SkidWatch = nil
		end
	end)

	pcall(function()
		if State.FullBright.Enabled then
			State.FullBright.Enabled = false
			if State.Defaults.Brightness ~= nil then
				Lighting.Brightness = State.Defaults.Brightness
				Lighting.FogEnd = State.Defaults.FogEnd :: number
				Lighting.Ambient = State.Defaults.Ambient :: Color3
				Lighting.OutdoorAmbient = State.Defaults.OutdoorAmbient :: Color3
				Lighting.GlobalShadows = State.Defaults.GlobalShadows :: boolean
			end
		end
	end)

	pcall(function()
		if State.SunRays.Enabled then
			SetSunRays(false)
		end
	end)

	pcall(function()
		if State.Bloom.Enabled then
			SetBloom(false)
		end
	end)

	pcall(function()
		if State.Depth.Enabled then
			SetDepth(false)
		end
	end)

	pcall(function()
		if State.LightingColor.Enabled then
			SetLightingColor(false)
		end
	end)

	pcall(function()
		if State.Blur.Enabled then
			SetBlur(false)
		end
	end)

	pcall(function()
		if State.LightingTime.Enabled then
			SetLightingTime(false)
		end
	end)

	pcall(function()
		local NotifyContainers: { Instance } = {}
		if typeof(gethui) == "function" then
			local Ok, Hui = pcall(gethui)
			if Ok and Hui then
				table.insert(NotifyContainers, Hui :: Instance)
			end
		end
		table.insert(NotifyContainers, CoreGui)
		local DestroyPlayerGui = LocalPlayer:FindFirstChild("PlayerGui")
		if DestroyPlayerGui then
			table.insert(NotifyContainers, DestroyPlayerGui)
		end
		for _, Container in NotifyContainers do
			local NotifyGui = Container:FindFirstChild("CenturionNotifications")
			if NotifyGui then
				NotifyGui:Destroy()
			end
		end
	end)

	pcall(function()
		if State.InfJump.Enabled then
			State.InfJump.Enabled = false
			if State.InfJump.Connection then
				State.InfJump.Connection:Disconnect()
				State.InfJump.Connection = nil
			end
		end
	end)

	pcall(function()
		if State.Backflip.Connection then
			State.Backflip.Connection:Disconnect()
			State.Backflip.Connection = nil
		end
		if State.Backflip.FlipConnection then
			State.Backflip.FlipConnection:Disconnect()
			State.Backflip.FlipConnection = nil
		end
		if State.Backflip.Gyro then
			State.Backflip.Gyro:Destroy()
			State.Backflip.Gyro = nil
		end
		if State.Backflip.IsFlipping then
			State.Backflip.IsFlipping = false
			local Character = LocalPlayer.Character
			local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
			if Humanoid then
				Humanoid.AutoRotate = true
				Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, true)
			end
		end
		State.Backflip.Enabled = false
	end)

	pcall(function()
		State.AutoRejoin.Enabled = false
		State.AutoRejoin.Rejoining = false
		if State.AutoRejoin.Connection then
			State.AutoRejoin.Connection:Disconnect()
			State.AutoRejoin.Connection = nil
		end
	end)

	pcall(function()
		if State.ESP.Connection then
			State.ESP.Connection:Disconnect()
			State.ESP.Connection = nil
		end
		for _, Objects in State.ESP.Objects do
			for _, Drawing in Objects do
				if Drawing then
					Drawing:Remove()
				end
			end
		end
		table.clear(State.ESP.Objects)
	end)

	pcall(function()
		if State.AlignmentKeys.Enabled then
			State.AlignmentKeys.Enabled = false
			if State.AlignmentKeys.Connection then
				State.AlignmentKeys.Connection:Disconnect()
				State.AlignmentKeys.Connection = nil
			end
			if State.AlignmentKeys.Emotes ~= nil then
				pcall(function()
					StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, State.AlignmentKeys.Emotes :: boolean)
				end)
				State.AlignmentKeys.Emotes = nil
			end
		end
	end)

	pcall(function()
		if State.Defaults.FieldOfView ~= nil then
			local Camera = workspace.CurrentCamera
			if Camera then
				Camera.FieldOfView = State.Defaults.FieldOfView
			end
		end
	end)

	pcall(function()
		if State.Defaults.CameraMaxZoomDistance ~= nil then
			LocalPlayer.CameraMaxZoomDistance = State.Defaults.CameraMaxZoomDistance
		end
		if State.Defaults.CameraMinZoomDistance ~= nil then
			LocalPlayer.CameraMinZoomDistance = State.Defaults.CameraMinZoomDistance
		end
		if State.Defaults.CameraMode ~= nil then
			LocalPlayer.CameraMode = State.Defaults.CameraMode :: Enum.CameraMode
		end
		if State.Defaults.Gravity ~= nil then
			workspace.Gravity = State.Defaults.Gravity
		end
	end)

	pcall(function()
		if State.Freecam.Enabled then
			State.Freecam.Enabled = false
			StopFreecam()
		end
	end)

	pcall(function()
		if State.Fling.Target then
			State.Fling.Target = nil
			State.Fling.Thread = nil
			local FlingHumanoid = State.Fling.Humanoid
			if FlingHumanoid and FlingHumanoid.Parent then
				local PreviousPlatformStand = State.Fling.PreviousPlatformStand
				pcall(function()
					FlingHumanoid.PlatformStand = PreviousPlatformStand
				end)
			end
			if State.Fling.Root and State.Fling.OriginalPart and typeof(sethiddenproperty) == "function" then
				pcall(sethiddenproperty, State.Fling.Root, "PhysicsRepRootPart", State.Fling.OriginalPart)
			end
			State.Fling.Root = nil
			State.Fling.Humanoid = nil
			State.Fling.AppliedPart = nil
			State.Fling.OriginalPart = nil
			State.Fling.ReturnCFrame = nil
		end

		if State.OwnershipDebug.Enabled then
			State.OwnershipDebug.Enabled = false
			State.OwnershipDebug.WasOwned = false
			if State.OwnershipDebug.Connection then
				State.OwnershipDebug.Connection:Disconnect()
				State.OwnershipDebug.Connection = nil
			end
		end

		if State.Float.Enabled then
			State.Float.Enabled = false
			if State.Float.Connection then
				State.Float.Connection:Disconnect()
				State.Float.Connection = nil
			end
		end

		if State.AntiFling.Enabled then
			State.AntiFling.Enabled = false
			if State.AntiFling.Connection then
			if State.AntiFling.PreConnection then
				State.AntiFling.PreConnection:Disconnect()
				State.AntiFling.PreConnection = nil
			end
				State.AntiFling.Connection:Disconnect()
				State.AntiFling.Connection = nil
				State.AntiFling.LastSafe = nil
				State.AntiFling.LastSafeRotation = nil
				State.AntiFling.NoclipForced = false
			end
		end

		if State.Speed.Enabled then
			State.Speed.Enabled = false
			if State.Speed.Connection then
				State.Speed.Connection:Disconnect()
				State.Speed.Connection = nil
			end
		end

		if CenturionUI.Unmount then
			CenturionUI.Unmount()
		else
			local GuiContainers: { Instance } = {}
			if typeof(gethui) == "function" then
				local Ok, Hui = pcall(gethui)
				if Ok and Hui then
					table.insert(GuiContainers, Hui :: Instance)
				end
			end
			table.insert(GuiContainers, CoreGui)
			table.insert(GuiContainers, Players.LocalPlayer.PlayerGui)
			for _, Container in GuiContainers do
				local Gui = Container:FindFirstChild("Centurion")
				if Gui then
					Gui:Destroy()
				end
			end
		end
	end)

	pcall(function()
		local GuiContainers: { Instance } = {}
		if typeof(gethui) == "function" then
			local Ok, Hui = pcall(gethui)
			if Ok and Hui then
				table.insert(GuiContainers, Hui :: Instance)
			end
		end
		table.insert(GuiContainers, CoreGui)
		table.insert(GuiContainers, Players.LocalPlayer.PlayerGui)
		for _, Container in GuiContainers do
			local Gui = Container:FindFirstChild("Centurion")
			if Gui then
				Gui:Destroy()
			end
		end
	end)

	pcall(function()
		local Seen = {}
		local Names = {}
		for Name, Cmd in Centurion.registry.commands do
			if not Seen[Cmd] then
				Seen[Cmd] = true
				table.insert(Names, Name)
			end
		end
		for _, Name in Names do
			Centurion.unregister_command(Name)
		end
	end)

	pcall(function()
		if typeof(getgenv) == "function" then
			getgenv().__centurion_client = nil
		end
	end)

	pcall(function()
		if typeof(getgenv) == "function" then
			getgenv().__centurion_loader_destroy = nil
		end
	end)
end

RegisterCommand("dex", {
	description = "Dex",
	callback = function(Ctx)
		local Chunk, Err = loadstring(game:HttpGet("https://github.com/AZYsGithub/DexPlusPlus/releases/download/stable-3.0/out.lua"))
		if not Chunk then
			Ctx.error(tostring(Err))
			return
		end
		task.spawn(Chunk)
		return "Dex loading..."
	end,
})

RegisterCommand("cobalt", {
	description = "Cobalt",
	callback = function(Ctx)
		local Chunk, Err = loadstring(game:HttpGet("https://gitlab.com/upio/cobalt/-/releases/permalink/latest/downloads/Cobalt.luau"))
		if not Chunk then
			Ctx.error(tostring(Err))
			return
		end
		Chunk()
		return "Cobalt loading..."
	end,
})

RegisterCommand("iy", {
	description = "Infinite Yield",
	callback = function(Ctx)
		local Chunk, Err = loadstring(game:HttpGet("https://raw.githubusercontent.com/EdgeIY/infiniteyield/master/source"))
		if not Chunk then
			Ctx.error(tostring(Err))
			return
		end
		Chunk()
		return "Infinite Yield loading..."
	end,
})

RegisterCommand("noclip", {
	description = "Noclip",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.Noclip.Enabled else Value

		if Target ~= State.Noclip.Enabled then
			if not Target then
				if State.AntiFling.Enabled then
					Ctx.error("Noclip is forced on by AntiFling.")
					return
				elseif State.Fly.Enabled then
					Ctx.error("Noclip is forced on by Fly.")
					return
				end
			end

			if Target then
				EnableNoclip()
			else
				DisableNoclip()
			end
		end

		return `Noclip {(State.Noclip.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("view", {
	description = "Spectate",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player"))
	end,
	callback = function(Ctx, Target)
		local Camera = workspace.CurrentCamera
		if not Camera then
			Ctx.error("No camera found.")
			return
		end

		if Target == nil then
			State.View.Target = nil
			if State.View.Connection then
				State.View.Connection:Disconnect()
				State.View.Connection = nil
			end
			if State.View.RemovingConnection then
				State.View.RemovingConnection:Disconnect()
				State.View.RemovingConnection = nil
			end
			local SavedSubject = State.Defaults.CameraSubject
			if SavedSubject and SavedSubject.Parent then
				Camera.CameraSubject = SavedSubject
			else
				local Character = LocalPlayer.Character
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				if Humanoid then
					Camera.CameraSubject = Humanoid
				end
			end
			local RestoredType = State.Defaults.CameraType
			Camera.CameraType = if RestoredType == nil or RestoredType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else RestoredType
			return "View off"
		end

		if State.View.Connection then
			State.View.Connection:Disconnect()
			State.View.Connection = nil
		end
		if State.View.OwnConnection then
			State.View.OwnConnection:Disconnect()
			State.View.OwnConnection = nil
		end
		if State.View.RemovingConnection then
			State.View.RemovingConnection:Disconnect()
			State.View.RemovingConnection = nil
		end
		if State.Defaults.CameraSubject == nil then
			State.Defaults.CameraSubject = Camera.CameraSubject
			SaveSettings()
			State.Defaults.CameraType = Camera.CameraType
		end
		State.View.Target = Target

		local TargetCharacter = Target.Character
		local TargetHumanoid = TargetCharacter and TargetCharacter:FindFirstChildOfClass("Humanoid")
		if TargetHumanoid then
			Camera.CameraSubject = TargetHumanoid
		end

		State.View.Connection = Target.CharacterAdded:Connect(function(NewCharacter)
			local Camera = workspace.CurrentCamera
			if not Camera then
				return
			end
			local NewHumanoid = NewCharacter:WaitForChild("Humanoid", 5)
			if NewHumanoid then
				Camera.CameraSubject = NewHumanoid
			end
		end)

		State.View.OwnConnection = LocalPlayer.CharacterAdded:Connect(function(NewCharacter)
			task.defer(function()
				local Camera = workspace.CurrentCamera
				if not Camera then
					return
				end
				if State.View.Target == nil then
					local NewHumanoid = NewCharacter:WaitForChild("Humanoid", 5)
					local SavedSubject = State.Defaults.CameraSubject
					if SavedSubject and SavedSubject.Parent then
						Camera.CameraSubject = SavedSubject
					elseif NewHumanoid then
						Camera.CameraSubject = NewHumanoid
					end
					local RestoredType = State.Defaults.CameraType
					Camera.CameraType = if RestoredType == nil or RestoredType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else RestoredType
					if State.View.OwnConnection then
						State.View.OwnConnection:Disconnect()
						State.View.OwnConnection = nil
					end
					return
				end

				local OwnHumanoid = NewCharacter:WaitForChild("Humanoid", 10)
				if not OwnHumanoid then
					return
				end

				if State.View.Target ~= Target then
					return
				end
				local CurrentTargetCharacter = Target.Character
				local CurrentTargetHumanoid = CurrentTargetCharacter and CurrentTargetCharacter:FindFirstChildOfClass("Humanoid")
				if CurrentTargetHumanoid then
					Camera.CameraSubject = CurrentTargetHumanoid
				end
			end)
		end)

		State.View.RemovingConnection = Players.PlayerRemoving:Connect(function(Player)
			if Player ~= Target then
				return
			end
			local Camera = workspace.CurrentCamera
			if not Camera then
				return
			end

			State.View.Target = nil
			if State.View.Connection then
				State.View.Connection:Disconnect()
				State.View.Connection = nil
			end
			if State.View.RemovingConnection then
				State.View.RemovingConnection:Disconnect()
				State.View.RemovingConnection = nil
			end
			local SavedSubject = State.Defaults.CameraSubject
			if SavedSubject and SavedSubject.Parent then
				Camera.CameraSubject = SavedSubject
			else
				local Character = LocalPlayer.Character
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				if Humanoid then
					Camera.CameraSubject = Humanoid
				end
			end
			local RestoredType = State.Defaults.CameraType
			Camera.CameraType = if RestoredType == nil or RestoredType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else RestoredType
		end)

		return `Viewing {Target.Name}`
	end,
})

RegisterCommand("hipheight", {
	description = "HipHeight",
	arguments = function()
		return Centurion.optional(Centurion.args.string("value", "A number, or off"))
	end,
	callback = function(Ctx, Value)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found.")
			return
		end

		if State.Defaults.HipHeight == nil then
			State.Defaults.HipHeight = Humanoid.HipHeight
			SaveSettings()
		end

		if Value == nil or Value:lower() == "off" then
			State.HipHeight.Value = nil
			Humanoid.HipHeight = State.Defaults.HipHeight
			return `HipHeight restored to {State.Defaults.HipHeight}`
		end

		local Amount = tonumber(Value)
		if Amount == nil or Amount ~= Amount or Amount == math.huge or Amount == -math.huge then
			Ctx.error("HipHeight must be a number or off.")
			return
		end

		State.HipHeight.Value = Amount
		Humanoid.HipHeight = Amount
		return `HipHeight set to {Amount}`
	end,
})

RegisterCommand("walkspeed", {
	description = "WalkSpeed",
	arguments = function()
		return Centurion.optional(Centurion.args.number("speed", "Walk speed to set"))
	end,
	callback = function(Ctx, Speed)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found.")
			return
		end

		if State.Defaults.WalkSpeed == nil then
			State.Defaults.WalkSpeed = Humanoid.WalkSpeed
			SaveSettings()
		end

		local Amount = Speed or State.Defaults.WalkSpeed
		State.WalkSpeed.Value = Speed
		Humanoid.WalkSpeed = Amount
		if Speed then
			return `WalkSpeed set to {Amount}`
		end
		return `WalkSpeed restored to {Amount}`
	end,
})

RegisterCommand("glue", {
	description = "Glue",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player"))
	end,
	callback = function(Ctx, Target)
		if Target == nil then
			State.Glue.Target = nil
			if State.Glue.Connection then
				State.Glue.Connection:Disconnect()
				State.Glue.Connection = nil
			end
			
			if State.Glue.RemovingConnection then
				State.Glue.RemovingConnection:Disconnect()
				State.Glue.RemovingConnection = nil
			end
			if State.Glue.Root and State.Glue.Root.Parent then
				State.Glue.Root.AssemblyLinearVelocity = Vector3.zero
				State.Glue.Root.AssemblyAngularVelocity = Vector3.zero
			end
			if State.Glue.Root and State.Glue.OriginalPart and typeof(sethiddenproperty) == "function" then
				sethiddenproperty(State.Glue.Root, "PhysicsRepRootPart", State.Glue.OriginalPart)
			end
			if State.Glue.Root and typeof(sethiddenproperty) == "function" then
				if State.Glue.OriginalRef ~= nil then
					pcall(sethiddenproperty, State.Glue.Root, "PhysicsRepRootRef", State.Glue.OriginalRef)
				elseif State.Glue.OriginalPart and typeof(InstanceHandle and InstanceHandle.new) == "function" then
					pcall(sethiddenproperty, State.Glue.Root, "PhysicsRepRootRef", InstanceHandle.new(State.Glue.OriginalPart))
				end
			end
			if State.Glue.Root and State.Glue.Root.Parent then
				State.Glue.Root.CFrame = State.Glue.Root.CFrame
				State.Glue.Root.AssemblyLinearVelocity = Vector3.zero
				State.Glue.Root.AssemblyAngularVelocity = Vector3.zero
			end
			if State.Glue.Humanoid and State.Glue.Humanoid.Parent then
				State.Glue.Humanoid.PlatformStand = State.Glue.PreviousPlatformStand
			end
			if State.Glue.SimulationRadius ~= nil then
				pcall(function()
					LocalPlayer.SimulationRadius = State.Glue.SimulationRadius :: number
				end)
			end
			State.Glue.Root = nil
			State.Glue.Character = nil
			State.Glue.Humanoid = nil
			State.Glue.PreviousPlatformStand = false
			State.Glue.SimulationRadius = nil
			State.Glue.TargetCharacter = nil
			State.Glue.TargetRoot = nil
			State.Glue.AppliedPart = nil
			State.Glue.OriginalPart = nil
			State.Glue.OriginalRef = nil
			return "Glue off"
		end

		if State.Glue.Connection then
			State.Glue.Connection:Disconnect()
			State.Glue.Connection = nil
		end
		if State.Glue.RemovingConnection then
			State.Glue.RemovingConnection:Disconnect()
			State.Glue.RemovingConnection = nil
		end

		State.Glue.Target = Target
		State.Glue.AppliedPart = nil

		local SetHidden = sethiddenproperty
		local GlueHandle: any = nil
		local GlueHandlePart: BasePart? = nil
		State.Glue.Connection = RunService.PreSimulation:Connect(function()
			local Character = LocalPlayer.Character
			if Character ~= State.Glue.Character then
				State.Glue.Character = Character
				State.Glue.Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				State.Glue.Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				if State.Glue.Humanoid then
					State.Glue.PreviousPlatformStand = State.Glue.Humanoid.PlatformStand
				end
				State.Glue.AppliedPart = nil
				if State.Glue.SimulationRadius == nil then
					State.Glue.SimulationRadius = LocalPlayer.SimulationRadius
				end
				pcall(function()
					LocalPlayer.SimulationRadius = math.huge
				end)
				if State.Glue.Root and typeof(gethiddenproperty) == "function" then
					local Ok, Original = pcall(gethiddenproperty, State.Glue.Root, "PhysicsRepRootPart")
					if Ok and typeof(Original) == "Instance" then
						State.Glue.OriginalPart = Original :: BasePart
					end
					local OkRef, OriginalRef = pcall(gethiddenproperty, State.Glue.Root, "PhysicsRepRootRef")
					if OkRef then
						State.Glue.OriginalRef = OriginalRef
					end
				end
			end

			local TargetCharacter = Target.Character
			if TargetCharacter ~= State.Glue.TargetCharacter then
				State.Glue.TargetCharacter = TargetCharacter
				State.Glue.TargetRoot = TargetCharacter and TargetCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?
			end

			local Root = State.Glue.Root
			local TargetPart = State.Glue.TargetRoot
			if not Root or not TargetPart or not Root.Parent or not TargetPart.Parent then
				return
			end

			if State.Glue.Humanoid and State.Glue.Humanoid.Parent and not State.Glue.Humanoid.PlatformStand then
				State.Glue.Humanoid.PlatformStand = true
			end

			local GlueOffset = TargetPart.CFrame.LookVector * 2
			Root.CFrame = CFrame.new(TargetPart.Position - GlueOffset) * (TargetPart.CFrame - TargetPart.CFrame.Position)
			Root.AssemblyLinearVelocity = Vector3.zero
			Root.AssemblyAngularVelocity = Vector3.zero

			local RepNeedsApply = State.Glue.AppliedPart ~= TargetPart
			if not RepNeedsApply and typeof(gethiddenproperty) == "function" then
				local OkPart, CurrentPart = pcall(gethiddenproperty, Root, "PhysicsRepRootPart")
				local OkRef, CurrentRef = pcall(gethiddenproperty, Root, "PhysicsRepRootRef")
				if (OkPart and CurrentPart ~= TargetPart) or (OkRef and CurrentRef == nil and GlueHandle ~= nil) then
					RepNeedsApply = true
				end
			end

			if RepNeedsApply and typeof(SetHidden) == "function" then
				if State.Glue.OriginalPart then
					pcall(SetHidden, Root, "PhysicsRepRootPart", State.Glue.OriginalPart)
				end
				if State.Glue.OriginalRef ~= nil then
					pcall(SetHidden, Root, "PhysicsRepRootRef", State.Glue.OriginalRef)
				end

				if typeof(InstanceHandle and InstanceHandle.new) == "function" then
					if GlueHandlePart ~= TargetPart or GlueHandle == nil then
						local Ok, Handle = pcall(InstanceHandle.new, TargetPart)
						GlueHandle = if Ok then Handle else nil
						GlueHandlePart = if Ok and Handle ~= nil then TargetPart else nil
					end
					if GlueHandle ~= nil then
						pcall(SetHidden, Root, "PhysicsRepRootRef", GlueHandle)
					end
				end
				if pcall(SetHidden, Root, "PhysicsRepRootPart", TargetPart) then
					State.Glue.AppliedPart = TargetPart
				end

				Root.CFrame = CFrame.new(TargetPart.Position - GlueOffset) * (TargetPart.CFrame - TargetPart.CFrame.Position)
				Root.AssemblyLinearVelocity = Vector3.zero
				Root.AssemblyAngularVelocity = Vector3.zero
			end
		end)

		State.Glue.RemovingConnection = Players.PlayerRemoving:Connect(function(Player)
			if Player ~= Target then
				return
			end

			State.Glue.Target = nil
			if State.Glue.Connection then
				State.Glue.Connection:Disconnect()
				State.Glue.Connection = nil
			end
			if State.Glue.RemovingConnection then
				State.Glue.RemovingConnection:Disconnect()
				State.Glue.RemovingConnection = nil
			end
			if State.Glue.Root and State.Glue.Root.Parent then
				State.Glue.Root.AssemblyLinearVelocity = Vector3.zero
				State.Glue.Root.AssemblyAngularVelocity = Vector3.zero
			end
			if State.Glue.Root and State.Glue.OriginalPart and typeof(sethiddenproperty) == "function" then
				sethiddenproperty(State.Glue.Root, "PhysicsRepRootPart", State.Glue.OriginalPart)
			end
			if State.Glue.Root and typeof(sethiddenproperty) == "function" then
				if State.Glue.OriginalRef ~= nil then
					pcall(sethiddenproperty, State.Glue.Root, "PhysicsRepRootRef", State.Glue.OriginalRef)
				elseif State.Glue.OriginalPart and typeof(InstanceHandle and InstanceHandle.new) == "function" then
					pcall(sethiddenproperty, State.Glue.Root, "PhysicsRepRootRef", InstanceHandle.new(State.Glue.OriginalPart))
				end
			end
			if State.Glue.Root and State.Glue.Root.Parent then
				State.Glue.Root.CFrame = State.Glue.Root.CFrame
				State.Glue.Root.AssemblyLinearVelocity = Vector3.zero
				State.Glue.Root.AssemblyAngularVelocity = Vector3.zero
			end
			if State.Glue.Humanoid and State.Glue.Humanoid.Parent then
				State.Glue.Humanoid.PlatformStand = State.Glue.PreviousPlatformStand
			end
			if State.Glue.SimulationRadius ~= nil then
				pcall(function()
					LocalPlayer.SimulationRadius = State.Glue.SimulationRadius :: number
				end)
			end
			State.Glue.Root = nil
			State.Glue.Character = nil
			State.Glue.Humanoid = nil
			State.Glue.PreviousPlatformStand = false
			State.Glue.SimulationRadius = nil
			State.Glue.TargetCharacter = nil
			State.Glue.TargetRoot = nil
			State.Glue.AppliedPart = nil
			State.Glue.OriginalPart = nil
			State.Glue.OriginalRef = nil
		end)

		return `Glued to {Target.Name}`
	end,
})

RegisterCommand("fly", {
	description = "Fly",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off")),
			Centurion.optional(Centurion.args.number("speed", "Fly speed"))
	end,
	callback = function(Ctx, Value, Speed)
		if Speed then
			State.Fly.Speed = Speed
			SaveSettings()
		end

		local Target = if Value == nil then not State.Fly.Enabled else Value

		if Target ~= State.Fly.Enabled then
			State.Fly.Enabled = Target

			if Target then
				if not State.Noclip.Enabled then
					State.Fly.NoclipForced = true
					EnableNoclip()
				elseif State.AntiFling.NoclipForced then
					State.Fly.NoclipForced = true
				end

				State.Fly.Connection = RunService.PreSimulation:Connect(function(Dt)
					local Character = LocalPlayer.Character
					local Camera = workspace.CurrentCamera
					if not Character or not Camera then
						State.Fly.YLevel = nil
						return
					end

					local Root = Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not Root then
						State.Fly.YLevel = nil
						return
					end

					if State.Fly.NoclipForced and not State.Noclip.Enabled then
						EnableNoclip()
					end

					if not State.Fly.YLevel then
						State.Fly.YLevel = Root.Position.Y
					end

					local Typing = UserInputService:GetFocusedTextBox() ~= nil

					local Vertical = 0
					if not Typing and UserInputService:IsKeyDown(Enum.KeyCode.Space) then
						Vertical += 1
					end
					if not Typing and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
						Vertical -= 1
					end
					State.Fly.YLevel += Vertical * State.Fly.Speed * Dt

					local Look = Camera.CFrame.LookVector
					Look = Vector3.new(Look.X, 0, Look.Z)
					if Look.Magnitude > 0 then
						Look = Look.Unit
					end
					local Right = Camera.CFrame.RightVector
					Right = Vector3.new(Right.X, 0, Right.Z)
					if Right.Magnitude > 0 then
						Right = Right.Unit
					end

					local Move = Vector3.zero
					if not Typing and UserInputService:IsKeyDown(Enum.KeyCode.W) then
						Move += Look
					end
					if not Typing and UserInputService:IsKeyDown(Enum.KeyCode.S) then
						Move -= Look
					end
					if not Typing and UserInputService:IsKeyDown(Enum.KeyCode.D) then
						Move += Right
					end
					if not Typing and UserInputService:IsKeyDown(Enum.KeyCode.A) then
						Move -= Right
					end

					Root.AssemblyLinearVelocity = Vector3.zero
					Root.AssemblyAngularVelocity = Vector3.zero
					Root.CFrame += Move * State.Fly.Speed * Dt
					Root.CFrame += Vector3.new(0, State.Fly.YLevel - Root.Position.Y, 0)
					local Humanoid = Character:FindFirstChildOfClass("Humanoid")
					if Humanoid and State.Fly.Humanoid ~= Humanoid then
						State.Fly.Humanoid = Humanoid
						State.Fly.PreviousPlatformStand = Humanoid.PlatformStand
						State.Fly.PlatformStandSaved = true
					end
					if Humanoid and not Humanoid.PlatformStand then
						pcall(function()
							Humanoid.PlatformStand = true
						end)
					end
					Root.CFrame = CFrame.new(Root.CFrame.Position) * (Camera.CFrame - Camera.CFrame.Position)
				end)
			else
				State.Fly.YLevel = nil
				if State.Fly.Connection then
					State.Fly.Connection:Disconnect()
					State.Fly.Connection = nil
				end
				if State.Fly.NoclipForced then
					State.Fly.NoclipForced = false
					DisableNoclip()
				end

				if State.Fly.PlatformStandSaved then
					local Character = LocalPlayer.Character
					local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
					if Humanoid then
						local PreviousPlatformStand = State.Fly.PreviousPlatformStand
						Humanoid.PlatformStand = PreviousPlatformStand
					end
					State.Fly.PlatformStandSaved = false
				end
			end
		end

		return `Fly {(State.Fly.Enabled and "on" or "off")} (speed {State.Fly.Speed})`
	end,
})

RegisterCommand("walkfling", {
	description = "WalkFling",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off")),
			Centurion.optional(Centurion.args.number("strength", "Fling strength percent (default 100)"))
	end,
	callback = function(Ctx, Value, Strength)
		if Strength then
			if Strength <= 0 then
				Ctx.error("Strength must be above 0.")
				return
			end
			State.WalkFling.Strength = math.min(Strength, 1000)
			SaveSettings()
		end

		local Target = if Value == nil then not State.WalkFling.Enabled else Value
		if Target == State.WalkFling.Enabled then
			return `WalkFling {(State.WalkFling.Enabled and "on" or "off")} (strength {State.WalkFling.Strength}%)`
		end
		State.WalkFling.Enabled = Target

		if Target then
			State.WalkFling.Thread = task.spawn(pcall, function()
				local Movel = 0.1

				while State.WalkFling.Enabled do
					local Character = LocalPlayer.Character
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?

					if Character and Character:IsDescendantOf(workspace) and Root and Root.Parent and not Character:FindFirstChildOfClass("ForceField") then
						RunService.Heartbeat:Wait()

						local Vel = Root.AssemblyLinearVelocity
						local Scale = State.WalkFling.Strength / 100
						Root.AssemblyLinearVelocity = Vel * 8000 * Scale + Vector3.new(0, 7000 * Scale, 0)

						RunService.RenderStepped:Wait()

						if Character.Parent and Root.Parent then
							Root.AssemblyLinearVelocity = Vel
						end

						RunService.Stepped:Wait()

						if Character.Parent and Root.Parent then
							Root.AssemblyLinearVelocity = Vel + Vector3.new(0, Movel, 0)
							Movel = Movel * -1
						end
					else
						task.wait()
					end
				end
			end)
		end

		return `WalkFling {(State.WalkFling.Enabled and "on" or "off")} (strength {State.WalkFling.Strength}%)`
	end,
})

RegisterCommand("crash", {
	description = "Crash",
	callback = function()
		task.delay(0.5, function()
			while true do
				Instance.new("Part", workspace)
			end
		end)
		return "Crashing..."
	end,
})

RegisterCommand("rejoin", {
	description = "Rejoin",
	callback = function()
		QueueOnTeleport()
		if game.JobId ~= "" then
			TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
		else
			TeleportService:Teleport(game.PlaceId, LocalPlayer)
		end
		return "Rejoining..."
	end,
})

RegisterCommand("serverhop", {
	description = "Server hop",
	callback = function(Ctx)

		QueueOnTeleport()

		local Servers = "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
		local Server, Next = nil, nil
		local function ListServers(cursor)
			local Raw = game:HttpGet(Servers .. ((cursor and "&cursor=" .. cursor) or ""))
			return HttpService:JSONDecode(Raw)
		end

		repeat
			local Servers = ListServers(Next)
			Server = Servers.data[math.random(1, (#Servers.data / 3))]
			Next = Servers.nextPageCursor

			if Server.playing < Server.maxPlayers and Server.id ~= game.JobId then
				TeleportService:TeleportToPlaceInstance(game.PlaceId, Server.id, game.Players.LocalPlayer)
			end
		until Server




		return "Server hopping..."
	end,
})

RegisterCommand("autorejoin", {
	description = "AutoRejoin",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.AutoRejoin.Enabled else Value

		if Target ~= State.AutoRejoin.Enabled then
			if Target then
				EnableAutoRejoin()
			else
				DisableAutoRejoin()
			end
			SaveSettings()
		end

		return `AutoRejoin {(State.AutoRejoin.Enabled and "on" or "off")}`
	end,
})

RegisterCommand({ "tp", "to" }, {
	description = "Teleport",
	arguments = function()
		return Centurion.args.string("target", "Player name, or a saved teleport name")
	end,
	callback = function(Ctx, TargetName)
		local Character = LocalPlayer.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Root then
			Ctx.error("No character found.")
			return
		end

		local Saved = State.SavedTPs[TargetName]
		if not Saved then
			for Name, Components in State.SavedTPs do
				if Name:lower() == TargetName:lower() then
					Saved = Components
					break
				end
			end
		end

		if Saved then
			Root.CFrame = CFrame.new(table.unpack(Saved))
			return `Teleported to saved teleport {TargetName}`
		end

		local Result = Centurion.transform_arg(Ctx.executor, PlayerArg :: any, TargetName)
		if not Result.success then
			Ctx.error(Result.error)
			return
		end
		local Target = Result.value :: Player

		local TargetCharacter = Target.Character
		local TargetRoot = TargetCharacter and TargetCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not TargetRoot then
			Ctx.error(`{Target.Name} has no character.`)
			return
		end

		Root.CFrame = TargetRoot.CFrame
		return `Teleported to {Target.Name}`
	end,
})

RegisterCommand("copyuser", {
	description = "Copy username",
	arguments = function()
		return Centurion.args.fuzzy_player("target", "Player")
	end,
	callback = function(Ctx, Target)
		if not CopyToClipboard(Target.Name) then
			Ctx.error("setclipboard is not available in this environment.")
			return
		end

		return `Copied username {Target.Name}`
	end,
})

RegisterCommand("copyid", {
	description = "Copy UserId",
	arguments = function()
		return Centurion.args.fuzzy_player("target", "Player")
	end,
	callback = function(Ctx, Target)
		local Copied = tostring(Target.UserId)

		if not CopyToClipboard(Copied) then
			Ctx.error("setclipboard is not available in this environment.")
			return
		end

		return `Copied UserId {Copied}`
	end,
})

RegisterCommand("copyjoin", {
	description = "Copy join script",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player"))
	end,
	callback = function(Ctx, Target)
		local Script: string
		if game.JobId ~= "" then
			Script = `game:GetService("TeleportService"):TeleportToPlaceInstance({game.PlaceId}, "{game.JobId}", game:GetService("Players").LocalPlayer)`
		else
			Script = `game:GetService("TeleportService"):Teleport({game.PlaceId}, game:GetService("Players").LocalPlayer)`
		end

		if not CopyToClipboard(Script) then
			Ctx.error("setclipboard is not available in this environment.")
			return
		end

		return `Copied join script for {game.PlaceId}` .. if game.JobId ~= "" then ` ({game.JobId})` else " (new instance)"
	end,
})

RegisterCommand("savetp", {
	description = "Save teleport",
	arguments = function()
		return Centurion.args.string("name", "Name for this teleport")
	end,
	callback = function(Ctx, Name)
		if Name:match("^%s*$") then
			Ctx.error("Name cannot be blank.")
			return
		end

		local Character = LocalPlayer.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Root then
			Ctx.error("No character found.")
			return
		end

		State.SavedTPs[Name] = { Root.CFrame:GetComponents() }

		if typeof(writefile) == "function" then
			if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
				makefolder("Centurion")
			end
			State.SavedTPsAll[State.SavedTPsPlace] = State.SavedTPs
			writefile("Centurion/SavedTPs.json", HttpService:JSONEncode(State.SavedTPsAll))
			return `Saved teleport {Name} to Centurion/SavedTPs.json`
		end

		return `Saved teleport {Name} (In memory only, No file functions)`
	end,
})

RegisterCommand("removetp", {
	description = "Remove teleport",
	arguments = function()
		return Centurion.args.string("name", "Name of the teleport to remove")
	end,
	callback = function(Ctx, Name)
		local Found: string? = nil
		for SavedName in State.SavedTPs do
			if SavedName == Name or SavedName:lower() == Name:lower() then
				Found = SavedName
				break
			end
		end

		if not Found then
			Ctx.error(`No saved teleport named '{Name}'.`)
			return
		end

		State.SavedTPs[Found] = nil

		if typeof(writefile) == "function" then
			if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
				makefolder("Centurion")
			end
			State.SavedTPsAll[State.SavedTPsPlace] = State.SavedTPs
			writefile("Centurion/SavedTPs.json", HttpService:JSONEncode(State.SavedTPsAll))
			return `Removed teleport {Found} from Centurion/SavedTPs.json`
		end

		return `Removed teleport {Found} (In memory only, No file functions)`
	end,
})

RegisterCommand("addskid", {
	description = "Add skid",
	arguments = function()
		return Centurion.args.string("target", "Player name or UserId"),
			Centurion.rest(Centurion.args.string("reason", "Why they are on the list"))
	end,
	callback = function(Ctx, TargetText, Reason)
		Reason = table.concat(Reason, " ")

		local UserId: number? = nil
		local UserName = TargetText

		local Numeric = TargetText:match("^#?(%d+)$")
		if Numeric then
			UserId = tonumber(Numeric)
			UserName = Players:GetNameFromUserIdAsync(UserId :: number)
		else
			local Result = Centurion.transform_arg(Ctx.executor, PlayerArg :: any, TargetText)
			if Result.success then
				local Target = Result.value :: Player
				UserId = Target.UserId
				UserName = Target.Name
			else
				UserId = Players:GetUserIdFromNameAsync(Players, TargetText)
				UserName = Players:GetNameFromUserIdAsync(Players, UserId :: number)
			end
		end

		local Existed = State.Skids[tostring(UserId :: number)] ~= nil
		State.Skids[tostring(UserId :: number)] = {
			UserId = UserId,
			Name = UserName,
			Reason = Reason,
			DateAdded = DateTime.now():ToIsoDate(),
		}

		if typeof(writefile) == "function" then
			if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
				makefolder("Centurion")
			end
			writefile("Centurion/Skids.json", HttpService:JSONEncode(State.Skids))
		end

		local Present = Players:GetPlayerByUserId(UserId :: number)
		if Present then
			if CenturionUI.Notify then
				CenturionUI.Notify(`Skid in server: {Present.Name} ({UserId}) — {Reason}`, false, "Skid alert")
			end
			Notify("Skid detected", `{Present.Name} ({UserId}): {Reason}`, "error")
		end

		return `Skid {(Existed and "updated" or "added")}: {UserName} ({UserId :: number})`
	end,
})

RegisterCommand("removeskid", {
	description = "Remove skid",
	arguments = function()
		return Centurion.args.string("target", "Player name or UserId")
	end,
	callback = function(Ctx, TargetText)
		local UserId: number? = nil
		local UserName = TargetText

		local Numeric = TargetText:match("^#?(%d+)$")
		if Numeric then
			UserId = tonumber(Numeric)
		else
			local Result = Centurion.transform_arg(Ctx.executor, PlayerArg :: any, TargetText)
			if Result.success then
				local Target = Result.value :: Player
				UserId = Target.UserId
				UserName = Target.Name
			else
				UserId = Players:GetUserIdFromNameAsync(Players, TargetText)
			end
		end

		local Key = tostring(UserId :: number)
		if not State.Skids[Key] then
			Ctx.error(`{UserName} ({UserId :: number}) is not on the skid list.`)
			return
		end

		State.Skids[Key] = nil

		if typeof(writefile) == "function" then
			if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
				makefolder("Centurion")
			end
			writefile("Centurion/Skids.json", HttpService:JSONEncode(State.Skids))
		end

		return `Removed skid {UserName} ({UserId :: number})`
	end,
})

RegisterCommand("lighting fullbright", {
	description = "Fullbright",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.FullBright.Enabled else Value

		if Target ~= State.FullBright.Enabled then
			State.FullBright.Enabled = Target

			if Target then
				if State.Defaults.Brightness == nil then
					State.Defaults.Brightness = Lighting.Brightness
					State.Defaults.FogEnd = Lighting.FogEnd
					State.Defaults.Ambient = Lighting.Ambient
					State.Defaults.OutdoorAmbient = Lighting.OutdoorAmbient
					State.Defaults.GlobalShadows = Lighting.GlobalShadows
				end
				Lighting.Brightness = 2
				Lighting.FogEnd = 100000
				Lighting.Ambient = Color3.fromRGB(255, 255, 255)
				Lighting.OutdoorAmbient = Color3.fromRGB(255, 255, 255)
				Lighting.GlobalShadows = false
			else
				if State.Defaults.Brightness ~= nil then
					Lighting.Brightness = State.Defaults.Brightness
					Lighting.FogEnd = State.Defaults.FogEnd :: number
					Lighting.Ambient = State.Defaults.Ambient :: Color3
					Lighting.OutdoorAmbient = State.Defaults.OutdoorAmbient :: Color3
					Lighting.GlobalShadows = State.Defaults.GlobalShadows :: boolean
				end
			end
		end

		SaveSettings()
		return `Fullbright {(State.FullBright.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("lighting sunrays", {
	description = "SunRays",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.SunRays.Enabled else Value

		if Target ~= State.SunRays.Enabled then
			SetSunRays(Target)
			SaveSettings()
		end

		return `SunRays {(State.SunRays.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("lighting bloom", {
	description = "Bloom",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.Bloom.Enabled else Value

		if Target ~= State.Bloom.Enabled then
			SetBloom(Target)
			SaveSettings()
		end

		return `Bloom {(State.Bloom.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("lighting depth", {
	description = "Depth",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.Depth.Enabled else Value

		if Target ~= State.Depth.Enabled then
			SetDepth(Target)
			SaveSettings()
		end

		return `Depth {(State.Depth.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("lighting color", {
	description = "Color",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.LightingColor.Enabled else Value

		if Target ~= State.LightingColor.Enabled then
			SetLightingColor(Target)
			SaveSettings()
		end

		return `Color {(State.LightingColor.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("lighting blur", {
	description = "Blur",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.Blur.Enabled else Value

		if Target ~= State.Blur.Enabled then
			SetBlur(Target)
			SaveSettings()
		end

		return `Blur {(State.Blur.Enabled and "on" or "off")}`
	end,
})

local function ParseClockTime(Text: string): number?
	local Lowered = Text:lower():match("^%s*(.-)%s*$")
	if not Lowered then
		return nil
	end

	local Meridiem: string? = nil
	local Suffix = Lowered:sub(-2)
	if Suffix == "am" or Suffix == "pm" then
		Meridiem = Suffix
		Lowered = Lowered:sub(1, -3):match("^(.-)%s*$") :: string
	end

	local Hour: number
	local Minute = 0

	local ColonHour, ColonMinute = Lowered:match("^(%d+):(%d+)$")
	if ColonHour then
		Hour = tonumber(ColonHour) :: number
		Minute = tonumber(ColonMinute) :: number
	else
		local Numeric = Lowered:match("^[%d%.]+$") and tonumber(Lowered)
		if not Numeric then
			return nil
		end
		Hour = math.floor(Numeric)
		Minute = math.floor((Numeric - Hour) * 60 + 0.5)
	end

	if Minute < 0 or Minute > 59 then
		return nil
	end

	if Meridiem then
		if Hour < 1 or Hour > 12 then
			return nil
		end
		if Meridiem == "am" then
			if Hour == 12 then
				Hour = 0
			end
		elseif Hour ~= 12 then
			Hour += 12
		end
	elseif Hour < 0 or Hour > 23 then
		return nil
	end

	return Hour + Minute / 60
end

RegisterCommand("lighting time", {
	description = "ClockTime",
	arguments = function()
		return Centurion.optional(Centurion.args.string("value", "Time e.g. 14:30, 2:30pm, or off"))
	end,
	callback = function(Ctx, Value)
		if Value == nil or Value:lower() == "off" then
			if State.LightingTime.Enabled then
				SetLightingTime(false)
				SaveSettings()
			end
			return "ClockTime off"
		end

		local Parsed = ParseClockTime(Value)
		if Parsed == nil then
			Ctx.error(`'{Value}' is not a valid time (e.g. 14:30, 2:30pm, or 9am).`)
			return
		end

		State.LightingTime.Value = Parsed
		if not State.LightingTime.Enabled then
			SetLightingTime(true)
		end
		Lighting.ClockTime = Parsed
		SaveSettings()

		local Hours = math.floor(Parsed)
		local Minutes = math.floor((Parsed - Hours) * 60 + 0.5)
		return string.format("ClockTime locked at %02d:%02d", Hours, Minutes)
	end,
})

RegisterCommand("prefix", {
	description = "Chat prefix",
	arguments = function()
		return Centurion.optional(Centurion.args.string("char", "A single character, e.g. . or !"))
	end,
	callback = function(Ctx, Char)
		if Char == nil then
			return `Prefix is '{State.Prefix}'`
		end
		if #Char ~= 1 then
			Ctx.error("Prefix must be a single character.")
			return
		end
		State.Prefix = Char
		SaveSettings()
		return `Prefix set to '{Char}'`
	end,
})

RegisterCommand("infjump", {
	description = "Infinite jump",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.InfJump.Enabled else Value

		if Target ~= State.InfJump.Enabled then
			State.InfJump.Enabled = Target

			if Target then
				State.InfJump.Connection = UserInputService.JumpRequest:Connect(function()
					local Character = LocalPlayer.Character
					local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
					if Humanoid and Humanoid.FloorMaterial == Enum.Material.Air then
						Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
					end
				end)
			else
				if State.InfJump.Connection then
					State.InfJump.Connection:Disconnect()
					State.InfJump.Connection = nil
				end
			end
		end

		return `InfJump {(State.InfJump.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("backflip", {
	description = "Backflip",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.Backflip.Enabled else Value

		if Target ~= State.Backflip.Enabled then
			State.Backflip.Enabled = Target

			if Target then
				State.Backflip.Connection = UserInputService.JumpRequest:Connect(function()
					if State.Backflip.IsFlipping then
						return
					end

					local Character = LocalPlayer.Character
					local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
					if not Humanoid or Humanoid.Health <= 0 then
						return
					end
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not Root then
						return
					end
					if workspace.Gravity <= 0 then
						return
					end

					local JumpVelocity = if Humanoid.UseJumpPower then Humanoid.JumpPower else math.sqrt(2 * workspace.Gravity * Humanoid.JumpHeight)
					local TotalAirTime = (2 * JumpVelocity / workspace.Gravity) - 0.05
					if TotalAirTime <= 0 then
						return
					end

					local Look = Root.CFrame.LookVector
					Look = Vector3.new(Look.X, 0, Look.Z)
					local Move = Humanoid.MoveDirection
					Move = Vector3.new(Move.X, 0, Move.Z)
					local ForwardAmount = if Look.Magnitude > 0 and Move.Magnitude > 0 then Move.Unit:Dot(Look.Unit) else 0
					local FlipDirection = if ForwardAmount < 0 then 1 else -1

					State.Backflip.IsFlipping = true
					Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)

					local BodyGyro = Instance.new("BodyGyro")
					BodyGyro.MaxTorque = Vector3.new(math.huge, math.huge, math.huge)
					BodyGyro.P = 1000000
					BodyGyro.D = 500
					BodyGyro.CFrame = Root.CFrame
					BodyGyro.Parent = Root
					State.Backflip.Gyro = BodyGyro

					local StartCFrame = Root.CFrame
					local Elapsed = 0
					State.Backflip.FlipConnection = RunService.Heartbeat:Connect(function(Dt)
						if not Character.Parent or not Root.Parent or not BodyGyro.Parent then
							if State.Backflip.FlipConnection then
								State.Backflip.FlipConnection:Disconnect()
								State.Backflip.FlipConnection = nil
							end
							State.Backflip.IsFlipping = false
							State.Backflip.Gyro = nil
							return
						end

						Humanoid.AutoRotate = false
						Elapsed += Dt

						if Elapsed >= TotalAirTime then
							if State.Backflip.FlipConnection then
								State.Backflip.FlipConnection:Disconnect()
								State.Backflip.FlipConnection = nil
							end
							BodyGyro:Destroy()
							State.Backflip.Gyro = nil
							State.Backflip.IsFlipping = false
							Humanoid.AutoRotate = true
							Humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, not State.Backflip.Enabled)
							return
						end

						local CurrentAngle = math.rad(360) * (Elapsed / TotalAirTime) * FlipDirection
						BodyGyro.CFrame = StartCFrame * CFrame.Angles(CurrentAngle, 0, 0)
					end)
				end)
			else
				if State.Backflip.Connection then
					State.Backflip.Connection:Disconnect()
					State.Backflip.Connection = nil
				end
			end
		end

		return `Backflip {(State.Backflip.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("reset", {
	description = "Reset",
	callback = function(Ctx)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found.")
			return
		end
		Humanoid.Health = 0
		return "Resetting..."
	end,
})

RegisterCommand("refresh", {
	description = "Refresh",
	callback = function(Ctx)
		local Character = LocalPlayer.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Character or not Root then
			Ctx.error("No character found.")
			return
		end

		local ReturnCFrame = Root.CFrame
		Character:Destroy()

		task.spawn(function()
			while LocalPlayer.Character == Character or LocalPlayer.Character == nil do
				task.wait()
			end
			local NewRoot = LocalPlayer.Character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
			if NewRoot then
				NewRoot.CFrame = ReturnCFrame
			end
		end)

		return "Refreshing..."
	end,
})

RegisterCommand("fov", {
	description = "FOV",
	arguments = function()
		return Centurion.optional(Centurion.args.number("value", "Field of view 0-180"))
	end,
	callback = function(Ctx, Value)
		local Camera = workspace.CurrentCamera
		if not Camera then
			Ctx.error("No camera found.")
			return
		end

		if State.Defaults.FieldOfView == nil then
			State.Defaults.FieldOfView = Camera.FieldOfView
			SaveSettings()
		end

		if Value == nil then
			Camera.FieldOfView = State.Defaults.FieldOfView
			return `FOV restored to {State.Defaults.FieldOfView}`
		end

		if Value < 0 or Value > 180 then
			Ctx.error("FOV must be between 0 and 180.")
			return
		end

		Camera.FieldOfView = Value
		return `FOV set to {Value}`
	end,
})

RegisterCommand("esp", {
	description = "ESP",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Enabled else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("Drawing API is not available in this environment.")
			return
		end
		State.ESP.Enabled = Target
		if Target then
			ConnectESP()
		end
		SaveSettings()
		return `ESP {(Target and "on" or "off")}`
	end,
})

RegisterCommand("esp name", {
	description = "ESP name",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Name else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("Drawing API is not available in this environment.")
			return
		end
		State.ESP.Name = Target
		SaveSettings()
		return `ESP name {(Target and "on" or "off")}`
	end,
})

RegisterCommand("esp health", {
	description = "ESP health",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Health else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("Drawing API is not available in this environment.")
			return
		end
		State.ESP.Health = Target
		SaveSettings()
		return `ESP health {(Target and "on" or "off")}`
	end,
})

RegisterCommand("esp distance", {
	description = "ESP distance",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Distance else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("Drawing API is not available in this environment.")
			return
		end
		State.ESP.Distance = Target
		SaveSettings()
		return `ESP distance {(Target and "on" or "off")}`
	end,
})

RegisterCommand("esp teamcolor", {
	description = "ESP team color",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.TeamColor else Value
		State.ESP.TeamColor = Target
		SaveSettings()
		return `ESP team color {(Target and "on" or "off")}`
	end,
})

RegisterCommand("tracers", {
	description = "Tracer",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Tracer else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("Drawing API is not available in this environment.")
			return
		end
		State.ESP.Tracer = Target
		if Target then
			ConnectESP()
		end
		SaveSettings()
		return `Tracer {(Target and "on" or "off")}`
	end,
})

RegisterCommand("tracers teamcolor", {
	description = "Tracer team color",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.TracerTeamColor else Value
		State.ESP.TracerTeamColor = Target
		SaveSettings()
		return `Tracer team color {(Target and "on" or "off")}`
	end,
})

RegisterCommand("arrows", {
	description = "Arrows",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Arrows else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("Drawing API is not available in this environment.")
			return
		end
		State.ESP.Arrows = Target
		if Target then
			ConnectESP()
		end
		SaveSettings()
		return `Arrows {(Target and "on" or "off")}`
	end,
})

RegisterCommand("arrows teamcolor", {
	description = "Arrow team color",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.ArrowsTeamColor else Value
		State.ESP.ArrowsTeamColor = Target
		SaveSettings()
		return `Arrow team color {(Target and "on" or "off")}`
	end,
})

RegisterCommand("fpscap", {
	description = "FPS cap",
	arguments = function()
		return Centurion.optional(Centurion.args.number("value", "Frames per second to cap at"))
	end,
	callback = function(Ctx, Value)
		if typeof(setfpscap) ~= "function" then
			Ctx.error("setfpscap is not available in this environment.")
			return
		end
		if Value == nil then
			setfpscap(0)
			return "FPS uncapped"
		end
		if Value <= 0 then
			Ctx.error("FPS cap must be above 0, or omitted to uncap.")
			return
		end
		setfpscap(Value)
		return `FPS cap set to {Value}`
	end,
})

RegisterCommand("alignmentkeys", {
	description = "Alignment keys",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.AlignmentKeys.Enabled else Value

		if Target ~= State.AlignmentKeys.Enabled then
			State.AlignmentKeys.Enabled = Target

			if Target then
				State.AlignmentKeys.Emotes = StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu)
				StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, false)
				State.AlignmentKeys.Connection = UserInputService.InputBegan:Connect(function(Input, GameProcessed)
					if GameProcessed then
						return
					end
					local Camera = workspace.CurrentCamera
					if not Camera then
						return
					end
					if Input.KeyCode == Enum.KeyCode.Comma then
						Camera:PanUnits(-1)
					end
					if Input.KeyCode == Enum.KeyCode.Period then
						Camera:PanUnits(1)
					end
				end)
			else
				if State.AlignmentKeys.Connection then
					State.AlignmentKeys.Connection:Disconnect()
					State.AlignmentKeys.Connection = nil
				end
				if State.AlignmentKeys.Emotes ~= nil then
					StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.EmotesMenu, State.AlignmentKeys.Emotes :: boolean)
					State.AlignmentKeys.Emotes = nil
				end
			end
		end

		return `Alignment keys {(State.AlignmentKeys.Enabled and "on" or "off")}`
	end,
})

RegisterCommand({ "freecam", "fc" }, {
	description = "Freecam",
	arguments = function()
		return Centurion.optional(Centurion.args.number("speed", "Camera move speed (default 50)"))
	end,
	callback = function(Ctx, Speed)
		if Speed then
			if Speed <= 0 then
				Ctx.error("Speed must be above 0.")
				return
			end
			State.Freecam.Speed = Speed
			SaveSettings()
		end

		local Target = if Speed == nil then not State.Freecam.Enabled else true

		if Target and not workspace.CurrentCamera then
			Ctx.error("No camera found.")
			return
		end

		if Target ~= State.Freecam.Enabled then
			State.Freecam.Enabled = Target

			if Target then
				StartFreecam()
			else
				StopFreecam()
			end
		end

		return `Freecam {(State.Freecam.Enabled and "on" or "off")} (speed {State.Freecam.Speed})`
	end,
})

RegisterCommand("chatdebug", {
	description = "Chat debug",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(ctx, value)
		local Target = if value == nil then not State.ChatDebug else value
		State.ChatDebug = Target
		return `Chat debug {(Target and "on" or "off")}`
	end,
})

--[[ RegisterCommand("fling", {
	description = "Fling",
	arguments = function()
		return Centurion.optional(Centurion.args.string("target", "Player name, or off")),
			Centurion.optional(Centurion.args.number("strength", "Fling strength percent (default walkfling strength)"))
	end,
	callback = function(Ctx, TargetName, Strength)
		if Strength then
			if Strength <= 0 then
				Ctx.error("Strength must be above 0.")
				return
			end
			Strength = math.min(Strength, 1000)
		end

		if TargetName == nil or TargetName:lower() == "off" then
			if State.Fling.Target then
				State.Fling.Target = nil
				local FlingHumanoid = State.Fling.Humanoid
				if FlingHumanoid and FlingHumanoid.Parent then
					local PreviousPlatformStand = State.Fling.PreviousPlatformStand
					pcall(function()
						FlingHumanoid.PlatformStand = PreviousPlatformStand
					end)
				end
				if State.Fling.Root and State.Fling.OriginalPart and typeof(sethiddenproperty) == "function" then
					pcall(sethiddenproperty, State.Fling.Root, "PhysicsRepRootPart", State.Fling.OriginalPart)
				end
				State.Fling.Root = nil
				State.Fling.Humanoid = nil
				State.Fling.AppliedPart = nil
				State.Fling.OriginalPart = nil
				State.Fling.ReturnCFrame = nil
			end
			return "Fling off"
		end

		local Result = Centurion.transform_arg(Ctx.executor, PlayerArg :: any, TargetName)
		if not Result.success then
			Ctx.error(Result.error)
			return
		end
		local Target = Result.value :: Player

		local WasFlinging = State.Fling.Target ~= nil
		State.Fling.Target = Target
		State.Fling.Strength = Strength
		State.Fling.StartedAt = os.clock()

		if not WasFlinging then
			local SetHidden = sethiddenproperty
			State.Fling.Thread = task.spawn(pcall, function()
				local Movel = 0.1

				while State.Fling.Target do
					local CurrentTarget = State.Fling.Target
					local Character = LocalPlayer.Character
					local TargetCharacter = CurrentTarget and CurrentTarget.Character
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					local TargetPart = TargetCharacter and TargetCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?

					if Character and Character:IsDescendantOf(workspace) and Root and Root.Parent and TargetPart and TargetPart.Parent and not Character:FindFirstChildOfClass("ForceField") then
						local Humanoid = Character:FindFirstChildOfClass("Humanoid")

						if State.Fling.ReturnCFrame == nil then
							State.Fling.ReturnCFrame = Root.CFrame
						end

						local Flung = TargetPart.AssemblyLinearVelocity.Magnitude > 100
						local TimedOut = os.clock() - State.Fling.StartedAt > 20
						if Flung or TimedOut then
							State.Fling.Target = nil
							if Humanoid and Humanoid.Parent then
								local PreviousPlatformStand = State.Fling.PreviousPlatformStand
								pcall(function()
									Humanoid.PlatformStand = PreviousPlatformStand
								end)
							end
							if State.Fling.OriginalPart and typeof(SetHidden) == "function" then
								pcall(SetHidden, Root, "PhysicsRepRootPart", State.Fling.OriginalPart)
							end
							State.Fling.Root = nil
							State.Fling.Humanoid = nil
							State.Fling.AppliedPart = nil
							State.Fling.OriginalPart = nil
							if State.Fling.ReturnCFrame then
								Root.CFrame = State.Fling.ReturnCFrame
								State.Fling.ReturnCFrame = nil
							end
							if Flung then
								Notify("Fling complete", `Teleported back after flinging {CurrentTarget.Name}`, "success")
								if CenturionUI.Notify then
									CenturionUI.Notify(`Fling complete: teleported back after flinging {CurrentTarget.Name}`, true, "Fling")
								end
							else
								Notify("Fling timeout", `Returning after 20s flinging {CurrentTarget.Name}`, "error")
								if CenturionUI.Notify then
									CenturionUI.Notify("Fling timed out after 20 seconds: teleported back", false, "Fling")
								end
							end
							break
						end

						if State.Fling.Root ~= Root then
							State.Fling.Root = Root
							State.Fling.Humanoid = Humanoid
							State.Fling.PreviousPlatformStand = if Humanoid then Humanoid.PlatformStand else false
							State.Fling.AppliedPart = nil
							if typeof(gethiddenproperty) == "function" then
								local Ok, Original = pcall(gethiddenproperty, Root, "PhysicsRepRootPart")
								if Ok and typeof(Original) == "Instance" then
									State.Fling.OriginalPart = Original :: BasePart
								end
							end
						end

						if typeof(SetHidden) == "function" and State.Fling.AppliedPart ~= TargetPart then
							if pcall(SetHidden, Root, "PhysicsRepRootPart", TargetPart) then
								State.Fling.AppliedPart = TargetPart
							end
						end

						if Humanoid and not Humanoid.PlatformStand then
							pcall(function()
								Humanoid.PlatformStand = true
							end)
						end

						RunService.Heartbeat:Wait()

						local Vel = Root.AssemblyLinearVelocity
						local Scale = (State.Fling.Strength or State.WalkFling.Strength) / 100
						pcall(function()
							Root.CFrame = TargetPart.CFrame * CFrame.new((math.random() * 2 - 1), (math.random() * 2 - 1), (math.random() * 2 - 1))
							Root.AssemblyLinearVelocity = Vel * 8000 * Scale + Vector3.new(0, 7000 * Scale, 0)
						end)

						RunService.RenderStepped:Wait()

						if Character.Parent and Root.Parent and TargetPart.Parent then
							pcall(function()
								Root.CFrame = TargetPart.CFrame * CFrame.new((math.random() * 2 - 1), (math.random() * 2 - 1), (math.random() * 2 - 1))
								Root.AssemblyLinearVelocity = Vel
							end)
						end

						RunService.Stepped:Wait()

						if Character.Parent and Root.Parent and TargetPart.Parent then
							pcall(function()
								Root.CFrame = TargetPart.CFrame * CFrame.new((math.random() * 2 - 1), (math.random() * 2 - 1), (math.random() * 2 - 1))
								Root.AssemblyLinearVelocity = Vel + Vector3.new(0, Movel, 0)
							end)
							Movel = Movel * -1
						end
					else
						task.wait()
					end
				end
			end)
		end

		return `Flinging {Target.Name} (strength {(Strength or State.WalkFling.Strength)}%)`
	end,
}) ]]

RegisterCommand("maxzoom", {
	description = "Max zoom",
	arguments = function()
		return Centurion.optional(Centurion.args.number("value", "Max zoom distance"))
	end,
	callback = function(Ctx, Value)
		if State.Defaults.CameraMaxZoomDistance == nil then
			State.Defaults.CameraMaxZoomDistance = LocalPlayer.CameraMaxZoomDistance
			SaveSettings()
		end

		if Value == nil then
			LocalPlayer.CameraMaxZoomDistance = State.Defaults.CameraMaxZoomDistance
			return `Max zoom restored to {State.Defaults.CameraMaxZoomDistance}`
		end

		if Value < 0 then
			Ctx.error("Max zoom cannot be negative.")
			return
		end

		LocalPlayer.CameraMaxZoomDistance = Value
		return `Max zoom set to {Value}`
	end,
})

RegisterCommand("thirdperson", {
	description = "Third person",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Captured = false
		if State.Defaults.CameraMode == nil then
			State.Defaults.CameraMode = LocalPlayer.CameraMode
			Captured = true
		end
		if State.Defaults.CameraMinZoomDistance == nil then
			State.Defaults.CameraMinZoomDistance = LocalPlayer.CameraMinZoomDistance
			Captured = true
		end
		if Captured then
			SaveSettings()
		end

		local Target = if Value == nil then LocalPlayer.CameraMode ~= Enum.CameraMode.Classic else Value

		if Target then
			LocalPlayer.CameraMode = Enum.CameraMode.Classic
			LocalPlayer.CameraMinZoomDistance = 10
			task.delay(0.15, function()
				LocalPlayer.CameraMinZoomDistance = State.Defaults.CameraMinZoomDistance :: number
			end)
		else
			LocalPlayer.CameraMode = Enum.CameraMode.LockFirstPerson
			LocalPlayer.CameraMinZoomDistance = State.Defaults.CameraMinZoomDistance :: number
		end

		return `Third person {(Target and "on" or "off")}`
	end,
})

RegisterCommand("debugownership", {
	description = "Ownership debug",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.OwnershipDebug.Enabled else Value

		if Target ~= State.OwnershipDebug.Enabled then
			State.OwnershipDebug.Enabled = Target

			if Target then
				State.OwnershipDebug.WasOwned = false
				State.OwnershipDebug.Connection = RunService.Heartbeat:Connect(function()
					local Character = LocalPlayer.Character
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not Root then
						return
					end

					local Owned = false
					local Ok, Owner = pcall(function()
						return Root:GetNetworkOwner()
					end)
					if Ok then
						Owned = Owner == LocalPlayer
					end

					if Owned then
						State.OwnershipDebug.WasOwned = true
					elseif State.OwnershipDebug.WasOwned then
						State.OwnershipDebug.WasOwned = false
						Notify("Network ownership lost", "Your root part is no longer owned by you", "error")
						if CenturionUI.Notify then
							CenturionUI.Notify("Lost network ownership of HumanoidRootPart", false, "Ownership debug")
						end
					end
				end)
			else
				State.OwnershipDebug.WasOwned = false
				if State.OwnershipDebug.Connection then
					State.OwnershipDebug.Connection:Disconnect()
					State.OwnershipDebug.Connection = nil
				end
			end
		end

		return `Ownership debug {(Target and "on" or "off")}`
	end,
})

RegisterCommand("float", {
	description = "Float",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off")),
			Centurion.optional(Centurion.args.number("speed", "Float height speed (default 10)"))
	end,
	callback = function(Ctx, Value, Speed)
		if Speed then
			if Speed <= 0 then
				Ctx.error("Speed must be above 0.")
				return
			end
			State.Float.Speed = Speed
			SaveSettings()
		end

		local Target = if Value == nil then not State.Float.Enabled else Value

		if Target ~= State.Float.Enabled then
			State.Float.Enabled = Target

			if Target then
				State.Float.YLevel = nil
				State.Float.Connection = RunService.Stepped:Connect(function(Dt)
					local Character = LocalPlayer.Character
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not Root then
						State.Float.YLevel = nil
						return
					end

					if not State.Float.YLevel then
						State.Float.YLevel = Root.Position.Y
					end

					local Typing = UserInputService:GetFocusedTextBox() ~= nil
					local Vertical = 0
					if not Typing and UserInputService:IsKeyDown(Enum.KeyCode.Space) then
						Vertical += 1
					end
					if not Typing and UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
						Vertical -= 1
					end
					State.Float.YLevel = math.clamp(State.Float.YLevel + Vertical * (State.Float.Speed / 5000) * Dt, -10000, 10000)

					local Vel = Root.AssemblyLinearVelocity
					Root.AssemblyLinearVelocity = Vector3.new(Vel.X, 0, Vel.Z)
					Root.CFrame += Vector3.new(0, State.Float.YLevel - Root.Position.Y, 0)
				end)
			else
				if State.Float.Connection then
					State.Float.Connection:Disconnect()
					State.Float.Connection = nil
				end
			end
		end

		return `Float {(Target and "on" or "off")} (speed {State.Float.Speed})`
	end,
})

RegisterCommand("antifling", {
	description = "AntiFling",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.AntiFling.Enabled else Value

		if Target ~= State.AntiFling.Enabled then
			SetAntiFling(Target)
			SaveSettings()
		end

		return `AntiFling {(Target and "on" or "off")}`
	end,
})

RegisterCommand("speed", {
	description = "Speed",
	arguments = function()
		return Centurion.optional(Centurion.args.string("value", "true, false, or toggling (omitted toggles)")),
			Centurion.optional(Centurion.args.number("speed", "Speed in studs per frame (default 1)"))
	end,
	callback = function(Ctx, Value, Speed)
		if Speed then
			if Speed <= 0 then
				Ctx.error("Speed must be above 0.")
				return
			end
			State.Speed.Value = Speed
			SaveSettings()
		end

		local Target = not State.Speed.Enabled
		if Value ~= nil then
			local Lowered = Value:lower()
			if Lowered == "true" or Lowered == "on" then
				Target = true
			elseif Lowered == "false" or Lowered == "off" then
				Target = false
			elseif Lowered ~= "toggling" then
				Ctx.error("Speed expects true, false, or toggling.")
				return
			end
		end

		if Target ~= State.Speed.Enabled then
			State.Speed.Enabled = Target

			if Target then
				State.Speed.Connection = RunService.Stepped:Connect(function()
					if UserInputService:GetFocusedTextBox() ~= nil then
						return
					end
					local Character = LocalPlayer.Character
					local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not Humanoid or not Root then
						return
					end
					Root.CFrame += Humanoid.MoveDirection * (State.Speed.Value / 10)
				end)
			else
				if State.Speed.Connection then
					State.Speed.Connection:Disconnect()
					State.Speed.Connection = nil
				end
			end
		end

		return `Speed {(Target and "on" or "off")} (value {State.Speed.Value})`
	end,
})

RegisterCommand("sit", {
	description = "Sit",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found.")
			return
		end
		local Target = if Value == nil then not Humanoid.Sit else Value
		Humanoid.Sit = Target
		return `Sit {(Target and "on" or "off")}`
	end,
})

RegisterCommand("gravity", {
	description = "Gravity",
	arguments = function()
		return Centurion.args.number("value", "Gravity value")
	end,
	callback = function(Ctx, Value)
		if Value < 0 then
			Ctx.error("Gravity cannot be negative.")
			return
		end
		if State.Defaults.Gravity == nil then
			State.Defaults.Gravity = workspace.Gravity
			SaveSettings()
		end
		workspace.Gravity = Value
		return `Gravity set to {Value}`
	end,
})

RegisterCommand("setpos", {
	description = "Teleport to a position",
	arguments = function()
		return Centurion.args.vector3("position", "Position as x,y,z")
	end,
	callback = function(Ctx, Position)
		local Character = LocalPlayer.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Root then
			Ctx.error("No character found.")
			return
		end
		Root.CFrame = CFrame.new(Position) * (Root.CFrame - Root.CFrame.Position)
		return `Teleported to {Position}`
	end,
})

Centurion.register_command({ "help", "?" }, {
    description = "show command syntax: help [command]",
    arguments = function()
        return Centurion.optional(Centurion.args.string("command", "Command name"))
    end,
    callback = function(Ctx, TargetArg)
        local target = ""
        if TargetArg ~= nil then
            target = string.lower(tostring(TargetArg))
        end
        if target ~= "" then
            local syntax = COMMAND_SYNTAX[target]
            if syntax then
                return "Usage: " .. syntax
            end
            for name, command in Centurion.registry.commands do
                if string.lower(name) == target then
                    if command.description and command.description ~= "" then
                        return name .. " — " .. command.description
                    end
                    return name
                end
            end
            Ctx.error("unknown command \"" .. target .. "\". Type 'help' for all syntax.")
            return
        end
        return commandListText()
    end,
})

Centurion.register_command({ "cmds", "commands" }, {
    description = "list commands",
    callback = function(Ctx)
        return commandListText()
    end,
})

Centurion.register_command("clear", {
    description = "Clear history",
    callback = function(Ctx)
        CenturionUI.Clear()
        return ""
    end,
})

Centurion.register_command("destroy", {
    description = "disconnect all bots, then stop this host (UI + websocket) and disable auto-restart/rejoin",
    callback = function(Ctx)
        setAutoRestartDisabled()
        sendCommandRaw("disconnect")
        DestroyAll()
        print("[host] destroying host (bots disconnected, auto-restart/rejoin disabled)")
        stopHost("Destroyed by user")
        pcall(function()
            CenturionUI.Unmount()
        end)
        return "disconnecting"
    end,
})

Centurion.register_command("disablereconnect", {
    description = "disable auto-reconnect/restart on server hop (host and bots): disablereconnect <bots...> (bots omitted = all)",
    arguments = function()
        return Centurion.optional(Centurion.rest(Centurion.args.string("args", "Bots")))
    end,
    callback = function(Ctx, Args)
        setAutoRestartDisabled()
        local raw = trimString(Ctx.input or "disablereconnect")
        local Sent, Err = sendCommandRaw(raw)
        if not Sent then
            Ctx.error(Err or "Failed to send command to relay.")
            return
        end
        return "Auto-reconnect disabled"
    end,
})

local OriginalHostExecuteText = Centurion.execute_text
Centurion.execute_text = function(Text)
    if string.sub(Text, 1, 1) == "." then
        Text = string.sub(Text, 2)
    end
    return OriginalHostExecuteText(Text)
end

local OriginalHostExecuteCommand = Centurion.execute_command
Centurion.execute_command = function(Executor, Name, Args, Input)
    if string.sub(Name, 1, 1) == "." then
        Name = string.sub(Name, 2)
    end
    return OriginalHostExecuteCommand(Executor, Name, Args, Input)
end

if sharedState then
    sharedState.BotHostCenturion = Centurion
    sharedState.BotHostSendCommand = function(raw)
        local text = trimString(raw)
        if text ~= "" then
            sendCommandRaw(text)
        end
    end
end

local function handleServerMessage(message)
    if type(message) ~= "table" then
        return
    end
    if message.type == "notice" then
        notify(message.level or "info", message.message or "")
    elseif message.type == "result" then
        local botLabel = "bot"
        if type(message.bot) == "table" and message.bot.username then
            botLabel = tostring(message.bot.username)
            if message.bot.displayName and message.bot.displayName ~= "" and message.bot.displayName ~= message.bot.username then
                botLabel = botLabel .. " (" .. tostring(message.bot.displayName) .. ")"
            end
        end
        local level = "error"
        if message.ok == true then
            level = "ok"
        end
        notify(level, botLabel .. ": " .. tostring(message.message or "done"))
    elseif message.type == "roster" then
        displayRoster(message.bots)
    elseif message.type == "connected" then
        notify("ok", "Connected to relay over websocket.")
    elseif message.type == "unauthorized" or message.type == "kick" then
        stopHost(message.reason or "Disconnected by server")
    end
end

local function syncHttp()
    local response = postJSON("/sync", withIdentity({type = "sync"}))
    if not response then
        return false
    end
    if response.ok == false then
        if response.code == "unauthorized" then
            stopHost(response.reason or "unauthorized")
        end
        return false
    end
    if type(response.messages) == "table" then
        for _, message in ipairs(response.messages) do
            handleServerMessage(message)
        end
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
        if sharedState then
            sharedState.__hostRelayRunning = nil
        end
        pcall(function()
            postJSON("/leave", withIdentity({type = "leave"}))
        end)
        if wsSocket ~= nil then
            local socket = wsSocket
            wsSocket = nil
            closeWebSocket(socket)
        end
    end
end)

if queueAutoRestart() then
    print("[host] auto-restart on teleport queued")
else
    warn("[host] queueonteleport unavailable - auto-restart on teleport is disabled on this executor")
end

notify("info", "Host ready as " .. LP.Name .. " (" .. getDisplayName() .. "). Press F2 to toggle this console. Type cmds, or a command like: bring all")

task.spawn(function()
    local ws = nil
    local wsAnnounced = false
    local nextWsRetry = 0
    local failures = 0

    while not stopped do
        flushPendingResults()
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
                if failures == 1 then
                    notify("warn", "Relay server unreachable, retrying (Render free tier may be waking up)...")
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


