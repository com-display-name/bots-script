--!strict

if typeof(getgenv) == "function" and getgenv().__centurion_loader_destroy then
	pcall(getgenv().__centurion_loader_destroy)
	getgenv().__centurion_loader_destroy = nil
end

local CenturionLibrary = loadstring(game:HttpGet("https://raw.githubusercontent.com/com-display-name/script/refs/heads/main/centurion-client/main.lua"))()

local Centurion = CenturionLibrary.centurion
local CenturionUI = CenturionLibrary.CenturionUI

CenturionUI.Mount = CenturionUI.Mount or CenturionUI.mount
CenturionUI.Unmount = CenturionUI.Unmount or CenturionUI.unmount
CenturionUI.Configure = CenturionUI.Configure or CenturionUI.configure
CenturionUI.Clear = CenturionUI.Clear or CenturionUI.clear
CenturionUI.Notify = CenturionUI.Notify or CenturionUI.notify
CenturionUI.Open = CenturionUI.Open or CenturionUI.open
CenturionUI.Close = CenturionUI.Close or CenturionUI.close
CenturionUI.Toggle = CenturionUI.Toggle or CenturionUI.toggle
CenturionUI.IsOpen = CenturionUI.IsOpen or CenturionUI.is_open
CenturionUI.Themes = CenturionUI.Themes or CenturionUI.themes


CenturionUI.Configure({ clear_button = true })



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
local ProximityPromptService = cloneref(game:GetService("ProximityPromptService")) :: ProximityPromptService
local MarketplaceService = cloneref(game:GetService("MarketplaceService")) :: MarketplaceService
local Terrain = cloneref(workspace:FindFirstChildWhichIsA("Terrain")) :: Terrain

local LocalPlayer = Players.LocalPlayer :: Player


local State = {

    Noclip = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?,
        Modified = {} :: { [BasePart]: { CanCollide: boolean, CanQuery: boolean, CanTouch: boolean } },
        DisabledConnections = {} :: { any },
        Hooked = false,
        OldIndex = nil :: ((any, any) -> any)?,
        OldNewIndex = nil :: ((any, any, any) -> any)?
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
        OriginalRef = nil :: any,
        Offset = 2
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

    Swim = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?,
        LastPos = nil :: Region3?
    },

    ShiftLock = {
        Enabled = false,
        PreviousMouseBehavior = nil :: Enum.MouseBehavior?,
        PreviousMouseIconEnabled = nil :: boolean?
    },

    InstantPrompt = {
        Enabled = false,
        ShownConnection = nil :: RBXScriptConnection?,
        HiddenConnection = nil :: RBXScriptConnection?,
        Modified = {} :: { [ProximityPrompt]: number }
    },

    PlayAnim = {
        Track = nil :: AnimationTrack?,
        Animation = nil :: Animation?,
        Connection = nil :: RBXScriptConnection?
    },

    DiedTP = {
        Enabled = false,
        Generation = 0,
        LastDeath = nil :: CFrame?,
        LastAlive = nil :: CFrame?,
        LastSampleAt = 0,
        DeathConnection = nil :: RBXScriptConnection?,
        AliveConnection = nil :: RBXScriptConnection?,
        TeleportConnection = nil :: RBXScriptConnection?,
        CharacterConnection = nil :: RBXScriptConnection?,
        RemovingConnection = nil :: RBXScriptConnection?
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
        Skeleton = false,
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

    NoSit = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?
    },

    NoVoid = {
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

    OwnershipDebug = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?,
        Owned = {} :: { [BasePart]: boolean }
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

    CamNoClip = {
        Enabled = false,
        Distance = 0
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

    Logs = {
        Join = {} :: { string },
        Death = {} :: { string },
        Leave = {} :: { string }
    },
    LogCharacterConnections = {} :: { [Player]: RBXScriptConnection },
    LogDiedConnections = {} :: { [Player]: RBXScriptConnection },
    LogWatchConnections = {} :: { RBXScriptConnection },
    LogsAutoSave = false,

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
        ClockTime = nil :: number?,
        JumpPower = nil :: number?,
        JumpHeight = nil :: number?,
        UseJumpPower = nil :: boolean?
    },

    HipHeight = {
        Value = nil :: number?
    },

    WalkSpeed = {
        Value = nil :: number?
    },

    Jump = {
        Value = nil :: number?
    },

    ClickTP = {
        Enabled = false,
        Connection = nil :: RBXScriptConnection?
    },

    SpinBot = {
        Speed = 0,
        Connection = nil :: RBXScriptConnection?
    },

    Binds = {} :: { [Enum.KeyCode]: string },
    BindConnection = nil :: RBXScriptConnection?,

    RespawnConnection = nil :: RBXScriptConnection?,
    CameraConnection = nil :: RBXScriptConnection?

}

local PlayerArg = Centurion.args.fuzzy_player("player", "Player")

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

local function SimplifyResponse(Ctx: any): any
	if Ctx and Ctx.response and not Ctx.response.success then
		local Text = tostring(Ctx.response.message)
		local Prefix = State.Prefix

		if Text:find("Unknown command", 1, true) == 1 then
			Ctx.response.message = `Unknown command. Type {Prefix}cmds to see all commands.`
			return Ctx
		end

		local Missing = Text:match("^Missing required argument: (.+)$")
		if Missing then
			Ctx.response.message = `Missing argument: {Missing}. Type {Prefix}cmds to see how to use this command.`
			return Ctx
		end

		if Text:find("Expected no arguments", 1, true) == 1 or Text:find("Expected at most", 1, true) == 1 then
			Ctx.response.message = `Too many arguments. Type {Prefix}cmds to see how to use this command.`
			return Ctx
		end

		local Inner = Text:match("^Invalid value[^:]*: (.+)$") or Text

		local SuggestedName, Suggestion = Inner:match("^Player '(.+)' not found%. Did you mean (.+)%?$")
		if SuggestedName then
			Ctx.response.message = `Player '{SuggestedName}' was not found. Did you mean {Suggestion}?`
			return Ctx
		end

		local PlayerName = Inner:match("^Player '(.+)' not found%.$")
		if PlayerName then
			Ctx.response.message = `Player '{PlayerName}' was not found. Please check the spelling and try again.`
			return Ctx
		end

		local Value, Rest = Inner:match("^'(.+)' (.*)$")
		if Value and Rest then
			if Rest == "is not a number" then
				Ctx.response.message = `'{Value}' is not a number. Please enter a number.`
				return Ctx
			elseif Rest == "is not a boolean" then
				Ctx.response.message = `'{Value}' is not valid. Please enter on or off.`
				return Ctx
			elseif Rest == "is not an integer" then
				Ctx.response.message = `'{Value}' is not a whole number. Please enter a whole number.`
				return Ctx
			elseif Rest:find("matches more than one player", 1, true) == 1 then
				local List = Rest:match(": (.+)%.$") or Rest:match(": (.+)$")
				Ctx.response.message = `'{Value}' matches more than one player: {List}. Please type more of the name.`
				return Ctx
			elseif Rest:find("is not available", 1, true) == 1 then
				Ctx.response.message = `'{Value}' is not available here.`
				return Ctx
			elseif Rest == "can't be used here." then
				Ctx.response.message = `'{Value}' cannot be used here.`
				return Ctx
			end
		end

		if Inner == "Vector must have 3 components." then
			Ctx.response.message = "Please enter 3 numbers, for example: 10,5,10."
			return Ctx
		elseif Inner == "Vector must have 2 components." then
			Ctx.response.message = "Please enter 2 numbers, for example: 10,5."
			return Ctx
		elseif Inner == "All vector components must be valid numbers." then
			Ctx.response.message = "Please enter numbers only, for example: 10,5,10."
			return Ctx
		end

		if Text == "Failed to execute command." or #Text > 120 then
			Ctx.response.message = "Something went wrong. Please try again."
			return Ctx
		end

		Ctx.response.message = Text
	end
	return Ctx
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
	return SimplifyResponse(OriginalExecuteCommand(Executor, Name, Args, Input))
end

Centurion.execute_text = function(Text: string)
	return SimplifyResponse(OriginalExecuteText(StripPrefix(Text)))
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
	if State.Jump.Value ~= nil then
		Humanoid.UseJumpPower = true
		Humanoid.JumpPower = State.Jump.Value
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
	TextLabel.RichText = true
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
		LogsAutoSave = State.LogsAutoSave,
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
			Skeleton = State.ESP.Skeleton,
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
State.CameraConnection = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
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

		function ThumbstickCurve(X)
			local Curved = (math.exp(2.0*((math.abs(X) - 0.15)/(1 - 0.15))) - 1)/(math.exp(2.0) - 1)
			return math.sign(X)*math.clamp(Curved, 0, 1)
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
		local MouseLockAvailable = Players.LocalPlayer.DevEnableMouseLock
			and GameSettings.ControlMode == Enum.ControlMode.MouseLockSwitch
			and GameSettings.ComputerMovementMode ~= Enum.ComputerMovementMode.ClickToMove
			and Players.LocalPlayer.DevComputerMovementMode ~= Enum.DevComputerMovementMode.Scriptable
		if FFlagSuccess and FFlagResult and MouseLockAvailable then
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

local function StopFreecam()
	Input.StopCapture()
	RunService:UnbindFromRenderStep("Freecam")
	PlayerState.Pop()
end

------------------------------------------------------------------------



local SkeletonBones = {
	{ "Head", "UpperTorso" },
	{ "UpperTorso", "LowerTorso" },
	{ "UpperTorso", "LeftUpperArm" },
	{ "LeftUpperArm", "LeftLowerArm" },
	{ "LeftLowerArm", "LeftHand" },
	{ "UpperTorso", "RightUpperArm" },
	{ "RightUpperArm", "RightLowerArm" },
	{ "RightLowerArm", "RightHand" },
	{ "LowerTorso", "LeftUpperLeg" },
	{ "LeftUpperLeg", "LeftLowerLeg" },
	{ "LeftLowerLeg", "LeftFoot" },
	{ "LowerTorso", "RightUpperLeg" },
	{ "RightUpperLeg", "RightLowerLeg" },
	{ "RightLowerLeg", "RightFoot" },
	{ "HumanoidRootPart", "LowerTorso" },
	{ "Head", "Torso" },
	{ "Torso", "Left Arm" },
	{ "Torso", "Right Arm" },
	{ "Torso", "Left Leg" },
	{ "Torso", "Right Leg" },
}

local SkeletonParts = {
	"Head",
	"UpperTorso",
	"LowerTorso",
	"Torso",
	"HumanoidRootPart",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
	"Left Arm",
	"Right Arm",
	"Left Leg",
	"Right Leg",
}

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
						HealthBar = Make("Square"),
						HealthBarFill = Make("Square"),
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
					Objects.Name.Position = Vector2.new(RootPosition.X, if State.ESP.Distance then BoxY - 43 else BoxY - 22)
					Objects.Name.Size = 16
					Objects.Name.Color = MainColor
					Objects.Name.Center = true
					Objects.Name.Outline = true
				end
				if Objects.Name then
					Objects.Name.Visible = State.ESP.Enabled and State.ESP.Name and Alive and Root ~= nil and OnScreen
				end

				local ShowInfo = State.ESP.Enabled and Alive and Root ~= nil and OnScreen and State.ESP.Distance
				if Objects.Info and ShowInfo then
					Objects.Info.Text = `[{math.floor(Distance)}]`
					Objects.Info.Position = Vector2.new(RootPosition.X, BoxY - 21)
					Objects.Info.Size = 14
					Objects.Info.Color = Color3.fromRGB(255, 255, 255)
					Objects.Info.Center = true
					Objects.Info.Outline = true
				end
				if Objects.Info then
					Objects.Info.Visible = ShowInfo
				end

				local ShowHealthBar = State.ESP.Enabled and State.ESP.Health and Alive and Root ~= nil and OnScreen and Humanoid ~= nil
				local HealthFraction = if Humanoid then math.clamp(Humanoid.Health / math.max(Humanoid.MaxHealth, 1), 0, 1) else 0
				if Objects.HealthBar and ShowHealthBar then
					Objects.HealthBar.Position = Vector2.new(BoxX - 8, BoxY)
					Objects.HealthBar.Size = Vector2.new(4, BoxHeight)
					Objects.HealthBar.Color = Color3.fromRGB(0, 0, 0)
					Objects.HealthBar.Filled = true
					Objects.HealthBar.Transparency = 0.5
				end
				if Objects.HealthBar then
					Objects.HealthBar.Visible = ShowHealthBar
				end
				if Objects.HealthBarFill and ShowHealthBar then
					local FillHeight = BoxHeight * HealthFraction
					Objects.HealthBarFill.Position = Vector2.new(BoxX - 8, BoxY + BoxHeight - FillHeight)
					Objects.HealthBarFill.Size = Vector2.new(4, FillHeight)
					Objects.HealthBarFill.Color = Color3.fromRGB(255, 0, 0):Lerp(Color3.fromRGB(0, 255, 0), HealthFraction)
					Objects.HealthBarFill.Filled = true
				end
				if Objects.HealthBarFill then
					Objects.HealthBarFill.Visible = ShowHealthBar
				end

				local ShowSkeleton = State.ESP.Enabled and State.ESP.Skeleton and Alive and Root ~= nil and OnScreen
				if ShowSkeleton and not Objects.Skeleton1 and typeof(Drawing) == "table" then
					for Index = 1, #SkeletonBones do
						local OkLine, LineObject = pcall(Drawing.new, "Line")
						if OkLine and LineObject then
							LineObject.Transparency = 1
							Objects[`Skeleton{Index}`] = LineObject
						end
					end
				end

				if ShowSkeleton then
					local PartPositions = {}
					for _, PartName in SkeletonParts do
						local Part = Character and Character:FindFirstChild(PartName)
						if Part and Part:IsA("BasePart") then
							PartPositions[PartName] = Part.Position
						end
					end

					for Index, Bone in SkeletonBones do
						local Line = Objects[`Skeleton{Index}`]
						if Line then
							local First = PartPositions[Bone[1]]
							local Second = PartPositions[Bone[2]]
							local LineVisible = First ~= nil and Second ~= nil
							if LineVisible then
								LineVisible = (First - Camera.CFrame.Position):Dot(Camera.CFrame.LookVector) > 0
									and (Second - Camera.CFrame.Position):Dot(Camera.CFrame.LookVector) > 0
							end
							if LineVisible then
								local FirstPoint = Camera:WorldToViewportPoint(First)
								local SecondPoint = Camera:WorldToViewportPoint(Second)
								Line.From = Vector2.new(FirstPoint.X, FirstPoint.Y)
								Line.To = Vector2.new(SecondPoint.X, SecondPoint.Y)
								Line.Color = MainColor
								Line.Thickness = 1
							end
							Line.Visible = LineVisible
						end
					end
				else
					for Index = 1, #SkeletonBones do
						local Line = Objects[`Skeleton{Index}`]
						if Line then
							Line.Visible = false
						end
					end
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

local CreatedLightingEffects = {} :: { [Instance]: boolean }

local function SetSunRays(Enabled: boolean)
	local Effect = Lighting:FindFirstChildOfClass("SunRaysEffect") :: SunRaysEffect?
	if not Effect then
		if not Enabled then
			State.SunRays.Enabled = false
			return
		end
		Effect = Instance.new("SunRaysEffect")
		Effect.Parent = Lighting
		CreatedLightingEffects[Effect] = true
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
		if CreatedLightingEffects[Effect] then
			CreatedLightingEffects[Effect] = nil
			Effect:Destroy()
			State.SunRays.Enabled = false
			return
		end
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
		CreatedLightingEffects[Effect] = true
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
		if CreatedLightingEffects[Effect] then
			CreatedLightingEffects[Effect] = nil
			Effect:Destroy()
			State.Bloom.Enabled = false
			return
		end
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
		CreatedLightingEffects[Effect] = true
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
		if CreatedLightingEffects[Effect] then
			CreatedLightingEffects[Effect] = nil
			Effect:Destroy()
			State.Depth.Enabled = false
			return
		end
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
		CreatedLightingEffects[Effect] = true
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
		if CreatedLightingEffects[Effect] then
			CreatedLightingEffects[Effect] = nil
			Effect:Destroy()
			State.LightingColor.Enabled = false
			return
		end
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
		CreatedLightingEffects[Effect] = true
	end

	if State.Defaults.BlurSize == nil then
		State.Defaults.BlurSize = Effect.Size
		State.Defaults.BlurEnabled = Effect.Enabled
	end

	if Enabled then
		Effect.Size = 3
		Effect.Enabled = true
	else
		if CreatedLightingEffects[Effect] then
			CreatedLightingEffects[Effect] = nil
			Effect:Destroy()
			State.Blur.Enabled = false
			return
		end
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

local NoclipClasses = { "MeshPart", "Part", "BasePart" }

local function NotifySwimNoclip()
	Notify("Swim + Noclip", "Swim does not work while noclip is on. Turn noclip off to swim.", "error")
end

local function EnableNoclip()
	if State.Noclip.Enabled then
		return
	end

	State.Noclip.Enabled = true

	if not State.Noclip.Hooked and typeof(hookmetamethod) == "function" then
		local OkIndex = pcall(function()
			local OldIndex
			OldIndex = hookmetamethod(game, "__index", function(Self, Key)
				if State.Noclip.Enabled and Key == "CanCollide" and Self:IsA("BasePart") and not (typeof(checkcaller) == "function" and checkcaller()) then
					local Character = LocalPlayer.Character
					if Character and Self:IsDescendantOf(Character) then
						return false
					end
				end
				return OldIndex(Self, Key)
			end)
			State.Noclip.OldIndex = OldIndex
		end)
		local OkNewIndex = pcall(function()
			local OldNewIndex
			OldNewIndex = hookmetamethod(game, "__newindex", function(Self, Key, Value)
				if State.Noclip.Enabled and Value == true and (Key == "CanCollide" or Key == "CanQuery" or Key == "CanTouch") and Self:IsA("BasePart") then
					local Character = LocalPlayer.Character
					if Character and Self:IsDescendantOf(Character) then
						return
					end
				end
				return OldNewIndex(Self, Key, Value)
			end)
			State.Noclip.OldNewIndex = OldNewIndex
		end)

		if OkIndex or OkNewIndex then
			State.Noclip.Hooked = true
		end
	end

	if State.Swim.Enabled then
		NotifySwimNoclip()
	end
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
			if table.find(NoclipClasses, Part.ClassName) or Part:IsA("BasePart") then
				if not State.Noclip.Modified[Part] then
					State.Noclip.Modified[Part] = {
						CanCollide = Part.CanCollide,
						CanQuery = Part.CanQuery,
						CanTouch = Part.CanTouch,
					}
				end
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
	for _, Connection in State.Noclip.DisabledConnections do
		Connection:Enable()
	end
	table.clear(State.Noclip.DisabledConnections)

	for Part, Original in State.Noclip.Modified do
		if Part.Parent then
			Part.CanCollide = Original.CanCollide
			Part.CanQuery = Original.CanQuery
			Part.CanTouch = Original.CanTouch
		end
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

if typeof(readfile) == "function" and typeof(isfile) == "function" and isfile("Centurion/Settings.json") then
	local Ok, Data = pcall(function()
		return HttpService:JSONDecode(readfile("Centurion/Settings.json"))
	end)
	if Ok and typeof(Data) == "table" then
		if typeof(Data.Prefix) == "string" and #Data.Prefix == 1 then
			State.Prefix = Data.Prefix
		end
		if Data.LogsAutoSave == true then
			State.LogsAutoSave = true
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
			if typeof(Data.ESP.Skeleton) == "boolean" then
				State.ESP.Skeleton = Data.ESP.Skeleton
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

local LogFiles = {
	Join = "Centurion/Logs_Join.json",
	Death = "Centurion/Logs_Death.json",
	Leave = "Centurion/Logs_Leave.json",
}

local function SaveLog(Name: string, List: { string })
	if typeof(writefile) ~= "function" then
		return
	end
	if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
		makefolder("Centurion")
	end
	local Path = (LogFiles :: any)[Name]
	if Path then
		pcall(writefile, Path, HttpService:JSONEncode(List))
	end
end

local function SaveAllLogs()
	for Name, List in State.Logs do
		SaveLog(Name, List)
	end
end

local function PushLog(Name: string, Player: Player)
	local List: { string } = (State.Logs :: any)[Name]
	table.insert(List, `@{Player.Name} ({Player.DisplayName}) {Player.UserId}`)
	while #List > 20 do
		table.remove(List, 1)
	end
	if State.LogsAutoSave then
		SaveLog(Name, List)
	end
end

local function WatchPlayerDeaths(Player: Player)
	local function HookHumanoid(Character: Model)
		local Humanoid = Character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not Humanoid then
			return
		end

		local Existing = State.LogDiedConnections[Player]
		if Existing then
			Existing:Disconnect()
			State.LogDiedConnections[Player] = nil
		end

		State.LogDiedConnections[Player] = Humanoid.Died:Connect(function()
			PushLog("Death", Player)
		end)
	end

	State.LogCharacterConnections[Player] = Player.CharacterAdded:Connect(HookHumanoid)

	local Character = Player.Character
	if Character then
		task.spawn(HookHumanoid, Character)
	end
end

for _, Player in Players:GetPlayers() do
	PushLog("Join", Player)
	WatchPlayerDeaths(Player)
end

table.insert(State.LogWatchConnections, Players.PlayerAdded:Connect(function(Player)
	PushLog("Join", Player)
	WatchPlayerDeaths(Player)
end))

table.insert(State.LogWatchConnections, LocalPlayer.AncestryChanged:Connect(function(_, Parent)
	if Parent == nil and State.LogsAutoSave then
		SaveAllLogs()
	end
end))

table.insert(State.LogWatchConnections, Players.PlayerRemoving:Connect(function(Player)
	PushLog("Leave", Player)

	if Player == LocalPlayer and State.LogsAutoSave then
		SaveAllLogs()
	end

	local CharacterConnection = State.LogCharacterConnections[Player]
	if CharacterConnection then
		CharacterConnection:Disconnect()
		State.LogCharacterConnections[Player] = nil
	end

	local DiedConnection = State.LogDiedConnections[Player]
	if DiedConnection then
		DiedConnection:Disconnect()
		State.LogDiedConnections[Player] = nil
	end
end))


table.insert(State.ChatConnections, TextChatService.SendingMessage:Connect(function(ChatMessage)
	local Message = ChatMessage.Text

	if State.ChatDebug then
		Notify("Chat debug", `SendingMessage: {Message}`)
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
		Notify("Chat command failed", "Something went wrong. Please try again.", "error")
	elseif Result.response then
		if Result.response.message ~= "" then
			Notify("Chat command", Result.response.message, if Result.response.success then "success" else "error")
		end
	else
		Notify("Chat command", "Command executed", "success")
	end

	if CenturionUI.Notify then
		if not Ok then
			CenturionUI.Notify("Something went wrong. Please try again.", false, "Chat command")
		elseif Result.response then
			if Result.response.message ~= "" then
				CenturionUI.Notify(Result.response.message, Result.response.success, "Chat command")
			end
		else
			CenturionUI.Notify("Command executed", true, "Chat command")
		end
	end
end))

local function RegisterCommand(Name, Definition)
	local Callback = Definition.callback
	Definition.callback = function(Ctx, ...)
		local Packed = table.pack(...)
		for i = 1, Packed.n do
			local Arg = Packed[i]
			if typeof(Arg) == "number" and Name ~= "fpscap" and (Arg ~= Arg or Arg == math.huge or Arg == -math.huge) then
				Ctx.error("Please enter a valid number.")
				return
			end
		end

		local Ok, Result = pcall(Callback, Ctx, table.unpack(Packed, 1, Packed.n))
		if not Ok then
			warn(Result)
			Ctx.error("Something went wrong. Please try again.")
			return
		end
		return Result
	end
	Centurion.register_command(Name, Definition)
end

RegisterCommand("clear", {
	description = "Clear the console",
	callback = function()
		CenturionUI.Clear()
		return ""
	end,
})

local function DestroyAll()
	pcall(SaveSettings)
	pcall(function()
		if State.RespawnConnection then
			State.RespawnConnection:Disconnect()
			State.RespawnConnection = nil
		end
	end)

	pcall(function()
		if State.CameraConnection then
			State.CameraConnection:Disconnect()
			State.CameraConnection = nil
		end
	end)

	pcall(function()
		if State.LogsAutoSave then
			SaveAllLogs()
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
			for Part, Original in State.Noclip.Modified do
				if Part.Parent then
					Part.CanCollide = Original.CanCollide
					Part.CanQuery = Original.CanQuery
					Part.CanTouch = Original.CanTouch
				end
			end
			table.clear(State.Noclip.Modified)
		end

		if typeof(hookmetamethod) == "function" then
			if State.Noclip.OldIndex then
				hookmetamethod(game, "__index", State.Noclip.OldIndex)
				State.Noclip.OldIndex = nil
			end
			if State.Noclip.OldNewIndex then
				hookmetamethod(game, "__newindex", State.Noclip.OldNewIndex)
				State.Noclip.OldNewIndex = nil
			end
		end
		State.Noclip.Hooked = false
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
		local WasViewing = State.View.Target ~= nil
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
		if WasViewing then
			local Camera = workspace.CurrentCamera
			if Camera then
				local Character = LocalPlayer.Character
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				if Humanoid then
					Camera.CameraSubject = Humanoid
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
		for _, Connection in State.LogWatchConnections do
			Connection:Disconnect()
		end
		table.clear(State.LogWatchConnections)

		for _, Connection in State.LogCharacterConnections do
			Connection:Disconnect()
		end
		table.clear(State.LogCharacterConnections)

		for _, Connection in State.LogDiedConnections do
			Connection:Disconnect()
		end
		table.clear(State.LogDiedConnections)
	end)

	pcall(function()
		if State.FullBright.Enabled then
			State.FullBright.Enabled = false
			if State.Defaults.Brightness ~= nil then
				Lighting.Brightness = State.Defaults.Brightness
			end
			if State.Defaults.FogEnd ~= nil then
				Lighting.FogEnd = State.Defaults.FogEnd
			end
			if State.Defaults.Ambient ~= nil then
				Lighting.Ambient = State.Defaults.Ambient
			end
			if State.Defaults.OutdoorAmbient ~= nil then
				Lighting.OutdoorAmbient = State.Defaults.OutdoorAmbient
			end
			if State.Defaults.GlobalShadows ~= nil then
				Lighting.GlobalShadows = State.Defaults.GlobalShadows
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
		for Effect in CreatedLightingEffects do
			if Effect.Parent then
				Effect:Destroy()
			end
		end
		table.clear(CreatedLightingEffects)
	end)

	pcall(function()
		if State.LightingTime.Enabled then
			SetLightingTime(false)
		end
		if State.LightingTime.Connection then
			State.LightingTime.Connection:Disconnect()
			State.LightingTime.Connection = nil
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
		if State.NoSit.Enabled then
			State.NoSit.Enabled = false
			if State.NoSit.Connection then
				State.NoSit.Connection:Disconnect()
				State.NoSit.Connection = nil
			end

			local Character = LocalPlayer.Character
			local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
			if Humanoid then
				Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
			end
		end
	end)

	pcall(function()
		if State.NoVoid.Enabled then
			State.NoVoid.Enabled = false
			if State.NoVoid.Connection then
				State.NoVoid.Connection:Disconnect()
				State.NoVoid.Connection = nil
			end
		end
	end)

	pcall(function()
		if State.ClickTP.Enabled then
			State.ClickTP.Enabled = false
			if State.ClickTP.Connection then
				State.ClickTP.Connection:Disconnect()
				State.ClickTP.Connection = nil
			end
		end
	end)

	pcall(function()
		local WasSpinning = State.SpinBot.Connection ~= nil

		if State.SpinBot.Connection then
			State.SpinBot.Connection:Disconnect()
			State.SpinBot.Connection = nil
		end
		State.SpinBot.Speed = 0

		if WasSpinning then
			local Character = LocalPlayer.Character
			local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
			if Humanoid then
				Humanoid.AutoRotate = true
			end
		end
	end)

	pcall(function()
		if State.BindConnection then
			State.BindConnection:Disconnect()
			State.BindConnection = nil
		end
		table.clear(State.Binds)
	end)

	pcall(function()
		if State.PlayAnim.Connection then
			State.PlayAnim.Connection:Disconnect()
			State.PlayAnim.Connection = nil
		end
		if State.PlayAnim.Track then
			State.PlayAnim.Track:Stop()
			State.PlayAnim.Track = nil
		end
		if State.PlayAnim.Animation then
			State.PlayAnim.Animation:Destroy()
			State.PlayAnim.Animation = nil
		end
	end)

	pcall(function()
		State.DiedTP.Enabled = false
		State.DiedTP.Generation += 1

		if State.DiedTP.DeathConnection then
			State.DiedTP.DeathConnection:Disconnect()
			State.DiedTP.DeathConnection = nil
		end
		if State.DiedTP.AliveConnection then
			State.DiedTP.AliveConnection:Disconnect()
			State.DiedTP.AliveConnection = nil
		end
		if State.DiedTP.TeleportConnection then
			State.DiedTP.TeleportConnection:Disconnect()
			State.DiedTP.TeleportConnection = nil
		end
		if State.DiedTP.CharacterConnection then
			State.DiedTP.CharacterConnection:Disconnect()
			State.DiedTP.CharacterConnection = nil
		end
		if State.DiedTP.RemovingConnection then
			State.DiedTP.RemovingConnection:Disconnect()
			State.DiedTP.RemovingConnection = nil
		end

		State.DiedTP.LastDeath = nil
		State.DiedTP.LastAlive = nil
		State.DiedTP.LastSampleAt = 0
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
		RunService:UnbindFromRenderStep("Freecam")
	end)

	pcall(function()
		State.CamNoClip.Enabled = false
		State.CamNoClip.Distance = 0
		RunService:UnbindFromRenderStep("CamNoClip")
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
	end)

	pcall(function()
		if State.Float.Enabled then
			State.Float.Enabled = false
			if State.Float.Connection then
				State.Float.Connection:Disconnect()
				State.Float.Connection = nil
			end
		end
	end)

	pcall(function()
		State.OwnershipDebug.Enabled = false
		if State.OwnershipDebug.Connection then
			State.OwnershipDebug.Connection:Disconnect()
			State.OwnershipDebug.Connection = nil
		end
		table.clear(State.OwnershipDebug.Owned)
	end)

	pcall(function()
		if State.Swim.Enabled then
			State.Swim.Enabled = false
			if State.Swim.Connection then
				State.Swim.Connection:Disconnect()
				State.Swim.Connection = nil
			end

			if Terrain and State.Swim.LastPos then
				Terrain:ReplaceMaterial(State.Swim.LastPos, 4, Enum.Material.Water, Enum.Material.Air)
				State.Swim.LastPos = nil
			end

			local Character = LocalPlayer.Character
			local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
			if Humanoid and Humanoid:GetState() == Enum.HumanoidStateType.Swimming then
				Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end
	end)

	pcall(function()
		if State.ShiftLock.Enabled then
			State.ShiftLock.Enabled = false

			if State.ShiftLock.PreviousMouseBehavior ~= nil then
				UserInputService.MouseBehavior = State.ShiftLock.PreviousMouseBehavior :: Enum.MouseBehavior
				State.ShiftLock.PreviousMouseBehavior = nil
			end
			if State.ShiftLock.PreviousMouseIconEnabled ~= nil then
				UserInputService.MouseIconEnabled = State.ShiftLock.PreviousMouseIconEnabled :: boolean
				State.ShiftLock.PreviousMouseIconEnabled = nil
			end
		end
	end)

	pcall(function()
		State.InstantPrompt.Enabled = false

		if State.InstantPrompt.ShownConnection then
			State.InstantPrompt.ShownConnection:Disconnect()
			State.InstantPrompt.ShownConnection = nil
		end
		if State.InstantPrompt.HiddenConnection then
			State.InstantPrompt.HiddenConnection:Disconnect()
			State.InstantPrompt.HiddenConnection = nil
		end

		for Prompt, OldDuration in State.InstantPrompt.Modified do
			if Prompt.Parent then
				Prompt.HoldDuration = OldDuration
			end
		end
		table.clear(State.InstantPrompt.Modified)
	end)

	pcall(function()
		if State.AntiFling.Enabled then
			State.AntiFling.Enabled = false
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
			State.AntiFling.NoclipForced = false
		end
	end)

	pcall(function()
		if State.Speed.Enabled then
			State.Speed.Enabled = false
			if State.Speed.Connection then
				State.Speed.Connection:Disconnect()
				State.Speed.Connection = nil
			end
		end
	end)

	pcall(function()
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

if typeof(getgenv) == "function" then
	getgenv().__centurion_loader_destroy = DestroyAll
end

RegisterCommand("destroy", {
	description = "Unload the script",
	callback = function()
		DestroyAll()
		return "Centurion unloaded."
	end,
})

RegisterCommand("dex", {
	description = "Open the Dex explorer",
	callback = function(Ctx)
		local Downloaded, Source = pcall(function()
			return game:HttpGet("https://github.com/AZYsGithub/DexPlusPlus/releases/download/stable-3.0/out.lua")
		end)
		if not Downloaded then
			Ctx.error("Could not download Dex. Please check your connection and try again.")
			return
		end

		local Chunk = loadstring(Source)
		if not Chunk then
			Ctx.error("Failed to load Dex. Please try again.")
			return
		end
		task.spawn(Chunk)
		return "Dex loading..."
	end,
})

RegisterCommand("cobalt", {
	description = "Open the Cobalt explorer",
	callback = function(Ctx)
		local Downloaded, Source = pcall(function()
			return game:HttpGet("https://gitlab.com/upio/cobalt/-/releases/permalink/latest/downloads/Cobalt.luau")
		end)
		if not Downloaded then
			Ctx.error("Could not download Cobalt. Please check your connection and try again.")
			return
		end

		local Chunk = loadstring(Source)
		if not Chunk then
			Ctx.error("Failed to load Cobalt. Please try again.")
			return
		end
		local Ran = pcall(Chunk)
		if not Ran then
			Ctx.error("Failed to start Cobalt. Please try again.")
			return
		end
		return "Cobalt loading..."
	end,
})

RegisterCommand("iy", {
	description = "Open Infinite Yield",
	callback = function(Ctx)

		loadstring(game:HttpGet("https://raw.githubusercontent.com/EdgeIY/infiniteyield/master/source"))()
		return "Infinite Yield loading..."
	end,
})

RegisterCommand("noclip", {
	description = "Walk through walls",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.Noclip.Enabled else Value

		if Target ~= State.Noclip.Enabled then
			if not Target then
				if State.AntiFling.Enabled then
					Ctx.error("Noclip is on because AntiFling needs it. Please turn off AntiFling first.")
					return
				elseif State.Fly.Enabled then
					Ctx.error("Noclip is on because Fly needs it. Please turn off Fly first.")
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

RegisterCommand("follow", {
	description = "Follow a player",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player"))
	end,
	callback = function(Ctx, Target)
		if Target == nil then
			if State.Follow.Connection then
				State.Follow.Connection:Disconnect()
				State.Follow.Connection = nil
			end
			if State.Follow.RemovingConnection then
				State.Follow.RemovingConnection:Disconnect()
				State.Follow.RemovingConnection = nil
			end
			State.Follow.Target = nil
			return "Follow off"
		end

		if State.Follow.Connection then
			State.Follow.Connection:Disconnect()
			State.Follow.Connection = nil
		end
		if Target == LocalPlayer then
			Ctx.error("You cannot follow yourself.")
			return
		end

		if State.Follow.RemovingConnection then
			State.Follow.RemovingConnection:Disconnect()
			State.Follow.RemovingConnection = nil
		end

		State.Follow.Target = Target
		State.Follow.Connection = RunService.Heartbeat:Connect(function()
			local Character = LocalPlayer.Character
			local TargetCharacter = Target.Character
			if not Character or not TargetCharacter then
				return
			end
			local Root = Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local TargetRoot = TargetCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?
			if Root and TargetRoot then
				Root.CFrame = TargetRoot.CFrame * CFrame.new(0, 0, 5)
				Root.AssemblyLinearVelocity = Vector3.zero
			end
		end)
		State.Follow.RemovingConnection = Players.PlayerRemoving:Connect(function(Player)
			if Player ~= Target then
				return
			end

			if State.Follow.Connection then
				State.Follow.Connection:Disconnect()
				State.Follow.Connection = nil
			end
			if State.Follow.RemovingConnection then
				State.Follow.RemovingConnection:Disconnect()
				State.Follow.RemovingConnection = nil
			end
			State.Follow.Target = nil
		end)

		return `Following {Target.Name}`
	end,
})

RegisterCommand("view", {
	description = "Watch a player",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player"))
	end,
	callback = function(Ctx, Target)
		local Camera = workspace.CurrentCamera
		if not Camera then
			Ctx.error("No camera found. Please try again.")
			return
		end

		if Target == nil then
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
			local Character = LocalPlayer.Character
			local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
			if Humanoid then
				Camera.CameraSubject = Humanoid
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
		if State.Defaults.CameraType == nil then
			State.Defaults.CameraType = Camera.CameraType
			SaveSettings()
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
			local NewHumanoid = NewCharacter:WaitForChild("Humanoid", 10)
			if NewHumanoid and State.View.Target == Target then
				local CurrentCharacter = Target.Character
				local CurrentHumanoid = CurrentCharacter and CurrentCharacter:FindFirstChildOfClass("Humanoid")
				if CurrentHumanoid then
					Camera.CameraSubject = CurrentHumanoid
				end
			end
		end)

		State.View.OwnConnection = RunService.Heartbeat:Connect(function()
			if State.View.Target ~= Target then
				return
			end

			local Camera = workspace.CurrentCamera
			if not Camera then
				return
			end

			local TargetCharacter = Target.Character
			local TargetHumanoid = TargetCharacter and TargetCharacter:FindFirstChildOfClass("Humanoid")
			if TargetHumanoid and Camera.CameraSubject ~= TargetHumanoid then
				Camera.CameraSubject = TargetHumanoid
			end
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
			if State.View.OwnConnection then
				State.View.OwnConnection:Disconnect()
				State.View.OwnConnection = nil
			end
			if State.View.RemovingConnection then
				State.View.RemovingConnection:Disconnect()
				State.View.RemovingConnection = nil
			end
			local Character = LocalPlayer.Character
			local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
			if Humanoid then
				Camera.CameraSubject = Humanoid
			end
			local RestoredType = State.Defaults.CameraType
			Camera.CameraType = if RestoredType == nil or RestoredType == Enum.CameraType.Scriptable then Enum.CameraType.Custom else RestoredType
		end)

		return `Viewing {Target.Name}`
	end,
})

RegisterCommand("hipheight", {
	description = "Change hip height",
	arguments = function()
		return Centurion.optional(Centurion.args.string("value", "Number, or off"))
	end,
	callback = function(Ctx, Value)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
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
			Ctx.error("Please enter a number, or 'off' to reset.")
			return
		end

		State.HipHeight.Value = Amount
		Humanoid.HipHeight = Amount
		return `HipHeight set to {Amount}`
	end,
})

RegisterCommand("walkspeed", {
	description = "Change walk speed",
	arguments = function()
		return Centurion.optional(Centurion.args.number("speed", "Walk speed"))
	end,
	callback = function(Ctx, Speed)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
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

RegisterCommand("jump", {
	description = "Jump power",
	arguments = function()
		return Centurion.optional(Centurion.args.string("value", "Number or reset"))
	end,
	callback = function(Ctx, Value)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
			return
		end

		if State.Defaults.JumpPower == nil then
			State.Defaults.JumpPower = Humanoid.JumpPower
			State.Defaults.JumpHeight = Humanoid.JumpHeight
			State.Defaults.UseJumpPower = Humanoid.UseJumpPower
		end

		if Value == nil or Value:lower() == "reset" or Value:lower() == "off" then
			State.Jump.Value = nil
			Humanoid.UseJumpPower = State.Defaults.UseJumpPower :: boolean
			Humanoid.JumpPower = State.Defaults.JumpPower :: number
			Humanoid.JumpHeight = State.Defaults.JumpHeight :: number
			return "Jump reset"
		end

		local Amount = tonumber(Value)
		if Amount == nil or Amount ~= Amount or Amount == math.huge or Amount == -math.huge or Amount <= 0 then
			Ctx.error("Please enter a number above 0, or 'reset' to reset it.")
			return
		end

		State.Jump.Value = Amount
		Humanoid.UseJumpPower = true
		Humanoid.JumpPower = Amount
		return `Jump power set to {Amount}`
	end,
})

RegisterCommand("glue", {
	description = "Stick to a player",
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

			local GlueOffset = TargetPart.CFrame.LookVector * State.Glue.Offset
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
	description = "Fly around",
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

RegisterCommand("swim", {
	description = "Swim anywhere",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.Swim.Enabled else Value

		if Target ~= State.Swim.Enabled then
			State.Swim.Enabled = Target

			if Target then
				if State.Noclip.Enabled then
					NotifySwimNoclip()
				end

				State.Swim.Connection = RunService.PreSimulation:Connect(function()
					local Character = LocalPlayer.Character
					local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not Humanoid or not Root or Humanoid.Health <= 0 or not Terrain then
						return
					end

					local Moving = Humanoid.MoveDirection ~= Vector3.zero
					local Space = UserInputService:IsKeyDown(Enum.KeyCode.Space)
					local Factor = (Moving or Space) and Vector3.new(6, 6, 6) or Vector3.new(2, 1, 2)
					local Pos = Root.Position - Vector3.new(0, 1, 0)
					local NewPos = Region3.new(Pos - Factor, Pos + Factor):ExpandToGrid(4)

					if State.Swim.LastPos then
						Terrain:ReplaceMaterial(State.Swim.LastPos, 4, Enum.Material.Water, Enum.Material.Air)
					end
					Terrain:ReplaceMaterial(NewPos, 4, Enum.Material.Air, Enum.Material.Water)
					State.Swim.LastPos = NewPos
				end)
			else
				if State.Swim.Connection then
					State.Swim.Connection:Disconnect()
					State.Swim.Connection = nil
				end

				if Terrain and State.Swim.LastPos then
					Terrain:ReplaceMaterial(State.Swim.LastPos, 4, Enum.Material.Water, Enum.Material.Air)
					State.Swim.LastPos = nil
				end

				local Character = LocalPlayer.Character
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				if Humanoid and Humanoid:GetState() == Enum.HumanoidStateType.Swimming then
					Humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
				end
			end
		end

		return `Swim {(State.Swim.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("instantprompt", {
	description = "Make prompts instant",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.InstantPrompt.Enabled else Value

		if Target ~= State.InstantPrompt.Enabled then
			State.InstantPrompt.Enabled = Target

			local function ApplyPrompt(Prompt: ProximityPrompt)
				if State.InstantPrompt.Modified[Prompt] == nil then
					State.InstantPrompt.Modified[Prompt] = Prompt.HoldDuration
				end
				Prompt.HoldDuration = 0
			end

			if Target then
				State.InstantPrompt.ShownConnection = ProximityPromptService.PromptShown:Connect(function(Prompt: ProximityPrompt)
					ApplyPrompt(Prompt)
				end)
				State.InstantPrompt.HiddenConnection = ProximityPromptService.PromptHidden:Connect(function(Prompt: ProximityPrompt)
					local OldDuration = State.InstantPrompt.Modified[Prompt]
					if OldDuration ~= nil then
						Prompt.HoldDuration = OldDuration
						State.InstantPrompt.Modified[Prompt] = nil
					end
				end)

				for _, Prompt in workspace:GetDescendants() do
					if Prompt:IsA("ProximityPrompt") then
						ApplyPrompt(Prompt)
					end
				end
			else
				if State.InstantPrompt.ShownConnection then
					State.InstantPrompt.ShownConnection:Disconnect()
					State.InstantPrompt.ShownConnection = nil
				end
				if State.InstantPrompt.HiddenConnection then
					State.InstantPrompt.HiddenConnection:Disconnect()
					State.InstantPrompt.HiddenConnection = nil
				end

				for Prompt, OldDuration in State.InstantPrompt.Modified do
					if Prompt.Parent then
						Prompt.HoldDuration = OldDuration
					end
				end
				table.clear(State.InstantPrompt.Modified)
			end
		end

		return `InstantPrompt {(State.InstantPrompt.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("walkfling", {
	description = "Fling players on contact",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off")),
			Centurion.optional(Centurion.args.number("strength", "Strength (default 100)"))
	end,
	callback = function(Ctx, Value, Strength)
		if Strength then
			if Strength <= 0 then
				Ctx.error("Strength must be greater than 0.")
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

RegisterCommand("fling", {
	description = "Fling a player with glue",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player")),
			Centurion.optional(Centurion.args.number("timeout", "Seconds (default 5)"))
	end,
	callback = function(Ctx, Target, Timeout)
		if not Target then
			Ctx.error(`Please give a player. Example: {State.Prefix}fling playername`)
			return
		end
		if Target == LocalPlayer then
			Ctx.error("You cannot fling yourself.")
			return
		end

		local Seconds = Timeout or 5
		if Seconds <= 0 then
			Ctx.error("Timeout must be greater than 0 seconds.")
			return
		end

		if State.Fling.Thread then
			Ctx.error("A fling is already running.")
			return
		end

		local WasGlueTarget = State.Glue.Target
		local WasGlueOffset = State.Glue.Offset
		local WasWalkFling = State.WalkFling.Enabled
		State.Glue.Offset = 0

		local StartCharacter = LocalPlayer.Character
		local StartRoot = StartCharacter and StartCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?
		local OriginalCFrame = if StartRoot then StartRoot.CFrame else nil

		local StartTargetCharacter = Target.Character
		local StartTargetRoot = StartTargetCharacter and StartTargetCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?
		local BaselineVelocity = if StartTargetRoot then StartTargetRoot.AssemblyLinearVelocity.Magnitude else nil

		Centurion.execute_text(`glue {Target.Name}`)
		Centurion.execute_text("walkfling on")

		State.Fling.Target = Target
		local Thread: thread?
		Thread = task.spawn(function()
			local Deadline = os.clock() + Seconds
			local Flung = false

			while os.clock() < Deadline do
				if State.Fling.Thread ~= Thread then
					return
				end

				local TargetCharacter = Target.Character
				local TargetRoot = TargetCharacter and TargetCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?
				if TargetRoot then
					local Magnitude = TargetRoot.AssemblyLinearVelocity.Magnitude
					if BaselineVelocity == nil then
						BaselineVelocity = Magnitude
					elseif Magnitude >= BaselineVelocity + 100 then
						task.wait()

						local ConfirmCharacter = Target.Character
						local ConfirmRoot = ConfirmCharacter and ConfirmCharacter:FindFirstChild("HumanoidRootPart") :: BasePart?
						if ConfirmRoot and ConfirmRoot.AssemblyLinearVelocity.Magnitude >= BaselineVelocity + 100 then
							Flung = true
							break
						end
					end
				end

				if not OriginalCFrame then
					local Character = LocalPlayer.Character
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if Root then
						OriginalCFrame = Root.CFrame
					end
				end

				RunService.Heartbeat:Wait()
			end

			if State.Fling.Thread ~= Thread then
				return
			end

			State.Glue.Offset = WasGlueOffset

			if WasGlueTarget and WasGlueTarget ~= Target then
				Centurion.execute_text(`glue {WasGlueTarget.Name}`)
			elseif not WasGlueTarget then
				Centurion.execute_text("glue")
			end

			if not WasWalkFling then
				Centurion.execute_text("walkfling off")
			end

			if Flung and OriginalCFrame then
				local Character = LocalPlayer.Character
				local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if Root then
					Root.CFrame = OriginalCFrame
				end
			end

			State.Fling.Target = nil
			State.Fling.Thread = nil
		end)
		State.Fling.Thread = Thread

		return `Flinging {Target.Name} for {Seconds} second{if Seconds == 1 then "" else "s"}`
	end,
})

RegisterCommand("crash", {
	description = "Crash the game",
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
	description = "Rejoin this server",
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
	description = "Join a different server",
	callback = function(Ctx)

		QueueOnTeleport()

		local ServerListUrl = "https://games.roblox.com/v1/games/" .. game.PlaceId .. "/servers/Public?sortOrder=Asc&limit=100"
		local Server, Next = nil, nil

		repeat
			local Raw = game:HttpGet(ServerListUrl .. ((Next and "&cursor=" .. Next) or ""))
			local Response = HttpService:JSONDecode(Raw)
			Server = Response.data[math.random(1, (#Response.data / 3))]
			Next = Response.nextPageCursor

			if Server.playing < Server.maxPlayers and Server.id ~= game.JobId then
				TeleportService:TeleportToPlaceInstance(game.PlaceId, Server.id, game.Players.LocalPlayer)
			end
		until Server




		return "Server hopping..."
	end,
})

RegisterCommand("autorejoin", {
	description = "Rejoin if kicked",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.AutoRejoin.Enabled else Value

		if Target ~= State.AutoRejoin.Enabled then
			if Target then
				EnableAutoRejoin()
			else
				State.AutoRejoin.Enabled = false
				if State.AutoRejoin.Connection then
					State.AutoRejoin.Connection:Disconnect()
					State.AutoRejoin.Connection = nil
				end
			end
			SaveSettings()
		end

		return `AutoRejoin {(State.AutoRejoin.Enabled and "on" or "off")}`
	end,
})

RegisterCommand({ "tp", "to" }, {
	description = "Teleport to a player or position",
	arguments = function()
		return Centurion.optional(Centurion.args.string("target", "Player or saved position"))
	end,
	callback = function(Ctx, TargetName)
		if not TargetName or TargetName:match("^%s*$") then
			Ctx.error(`Please say where to teleport. Example: {State.Prefix}tp playername`)
			return
		end
		local Character = LocalPlayer.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Root then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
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
			Ctx.error(`{Target.Name} has no character right now. Please try again in a moment.`)
			return
		end

		Root.CFrame = TargetRoot.CFrame
		return `Teleported to {Target.Name}`
	end,
})

RegisterCommand("copyuser", {
	description = "Copy a player's username",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player"))
	end,
	callback = function(Ctx, Target)
		Target = Target or LocalPlayer
		if not CopyToClipboard(Target.Name) then
			Ctx.error("Copying to the clipboard is not supported by your executor.")
			return
		end

		return `Copied username {Target.Name}`
	end,
})

RegisterCommand("copyid", {
	description = "Copy a player's UserId",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player"))
	end,
	callback = function(Ctx, Target)
		Target = Target or LocalPlayer
		local Copied = tostring(Target.UserId)

		if not CopyToClipboard(Copied) then
			Ctx.error("Copying to the clipboard is not supported by your executor.")
			return
		end

		return `Copied UserId {Copied}`
	end,
})

RegisterCommand("copyjoin", {
	description = "Copy a join script",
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
			Ctx.error("Copying to the clipboard is not supported by your executor.")
			return
		end

		return `Copied join script for {game.PlaceId}` .. if game.JobId ~= "" then ` ({game.JobId})` else " (new instance)"
	end,
})

RegisterCommand("savetp", {
	description = "Save this position",
	arguments = function()
		return Centurion.optional(Centurion.args.string("name", "Name"))
	end,
	callback = function(Ctx, Name)
		if not Name or Name:match("^%s*$") then
			Ctx.error(`Please give the teleport a name. Example: {State.Prefix}savetp base`)
			return
		end
		Name = Name:match("^%s*(.-)%s*$") or Name

		local Character = LocalPlayer.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Root then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
			return
		end

		State.SavedTPs[Name] = { Root.CFrame:GetComponents() }

		if typeof(writefile) == "function" then
			if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
				makefolder("Centurion")
			end
			State.SavedTPsAll[State.SavedTPsPlace] = State.SavedTPs
			writefile("Centurion/SavedTPs.json", HttpService:JSONEncode(State.SavedTPsAll))
			return `Saved teleport '{Name}'`
		end

		return `Saved teleport '{Name}'`
	end,
})

RegisterCommand("removetp", {
	description = "Delete a saved position",
	arguments = function()
		return Centurion.optional(Centurion.args.string("name", "Name"))
	end,
	callback = function(Ctx, Name)
		if not Name or Name:match("^%s*$") then
			Ctx.error(`Please give the name of a saved teleport. Example: {State.Prefix}removetp base`)
			return
		end
		local Found: string? = nil
		for SavedName in State.SavedTPs do
			if SavedName == Name or SavedName:lower() == Name:lower() then
				Found = SavedName
				break
			end
		end

		if not Found then
			local SavedNames = {}
			for SavedName in State.SavedTPs do
				table.insert(SavedNames, SavedName)
			end
			if #SavedNames > 0 then
				table.sort(SavedNames)
				Ctx.error(`No saved teleport named '{Name}'. Saved teleports: {table.concat(SavedNames, ", ")}`)
			else
				Ctx.error(`No saved teleport named '{Name}'. You have no saved teleports.`)
			end
			return
		end

		State.SavedTPs[Found] = nil

		if typeof(writefile) == "function" then
			if typeof(isfolder) == "function" and typeof(makefolder) == "function" and not isfolder("Centurion") then
				makefolder("Centurion")
			end
			State.SavedTPsAll[State.SavedTPsPlace] = State.SavedTPs
			writefile("Centurion/SavedTPs.json", HttpService:JSONEncode(State.SavedTPsAll))
			return `Removed teleport '{Found}'`
		end

		return `Removed teleport '{Found}'`
	end,
})

RegisterCommand("listtps", {
	description = "List saved teleports",
	callback = function()
		local Names = {}
		for Name in State.SavedTPs do
			table.insert(Names, Name)
		end

		if #Names == 0 then
			return "No saved teleports."
		end

		table.sort(Names)
		return `Saved teleports ({#Names}):\n` .. table.concat(Names, ", ")
	end,
})

RegisterCommand("addskid", {
	description = "Add to the skid list",
	arguments = function()
		return Centurion.optional(Centurion.args.fuzzy_player("target", "Player")),
			Centurion.optional(Centurion.rest(Centurion.args.string("reason", "Reason")))
	end,
	callback = function(Ctx, Target, Reason)
		if not Target then
			Ctx.error(`Please give a player in this server. Example: {State.Prefix}addskid playername reason`)
			return
		end

		Reason = table.concat(Reason or {}, " ")
		if Reason:match("^%s*$") then
			Reason = "No reason given"
		end

		local UserId = Target.UserId
		local UserName = Target.Name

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
	description = "Remove from the skid list",
	arguments = function()
		return Centurion.optional(Centurion.args.string("target", "Player name or UserId"))
	end,
	callback = function(Ctx, TargetText)
		if not TargetText or TargetText:match("^%s*$") then
			Ctx.error(`Please give a player name or UserId. Example: {State.Prefix}removeskid playername`)
			return
		end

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
				local IdOk, ResolvedId = pcall(function()
					return Players:GetUserIdFromNameAsync(TargetText)
				end)
				if not IdOk then
					Ctx.error(`Player '{TargetText}' was not found. Please check the spelling and try again.`)
					return
				end
				UserId = ResolvedId
			end
		end

		local Key = tostring(UserId :: number)
		if not State.Skids[Key] then
			Ctx.error(`{UserName} is not on the skid list.`)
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
	description = "Fullbright lighting",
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
	description = "Sun rays effect",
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
	description = "Bloom effect",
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
	description = "Depth of field",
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
	description = "Color correction",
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
	description = "Blur effect",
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

RegisterCommand("lighting time", {
	description = "Set the time of day",
	arguments = function()
		return Centurion.optional(Centurion.args.string("value", "Time or off, e.g. 14:30"))
	end,
	callback = function(Ctx, Value)
		if Value == nil or Value:lower() == "off" then
			if State.LightingTime.Enabled then
				SetLightingTime(false)
				SaveSettings()
			end
			return "ClockTime off"
		end

		local Parsed: number = 0
		do
			local Lowered = Value:lower():match("^%s*(.-)%s*$")
			if not Lowered then
				Ctx.error(`'{Value}' is not a valid time. Please use a time like 14:30, 2:30pm, or 9am.`)
				return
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
					Ctx.error(`'{Value}' is not a valid time. Please use a time like 14:30, 2:30pm, or 9am.`)
					return
				end
				Hour = math.floor(Numeric)
				Minute = math.floor((Numeric - Hour) * 60 + 0.5)
			end

			if Minute < 0 or Minute > 59 then
				Ctx.error(`'{Value}' is not a valid time. Please use a time like 14:30, 2:30pm, or 9am.`)
				return
			end

			if Meridiem then
				if Hour < 1 or Hour > 12 then
					Ctx.error(`'{Value}' is not a valid time. Please use a time like 14:30, 2:30pm, or 9am.`)
					return
				end
				if Meridiem == "am" then
					if Hour == 12 then
						Hour = 0
					end
				elseif Hour ~= 12 then
					Hour += 12
				end
			elseif Hour < 0 or Hour > 23 then
				Ctx.error(`'{Value}' is not a valid time. Please use a time like 14:30, 2:30pm, or 9am.`)
				return
			end

			Parsed = Hour + Minute / 60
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
	description = "Set the command prefix",
	arguments = function()
		return Centurion.optional(Centurion.args.string("char", "One character, e.g. . or !"))
	end,
	callback = function(Ctx, Char)
		if Char == nil then
			return `Prefix is '{State.Prefix}'`
		end
		if #Char ~= 1 then
			Ctx.error("The prefix must be one character, for example: . or !")
			return
		end
		State.Prefix = Char
		SaveSettings()
		return `Prefix set to '{Char}'`
	end,
})

RegisterCommand("infjump", {
	description = "Infinite jumping",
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
	description = "Backflip when you jump",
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
	description = "Reset your character",
	callback = function(Ctx)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
			return
		end
		Humanoid.Health = 0
		return "Resetting..."
	end,
})

RegisterCommand("refresh", {
	description = "Respawn at the same spot",
	callback = function(Ctx)
		local Character = LocalPlayer.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Character or not Root then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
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
	description = "Set the field of view",
	arguments = function()
		return Centurion.optional(Centurion.args.number("value", "Number from 0 to 180"))
	end,
	callback = function(Ctx, Value)
		local Camera = workspace.CurrentCamera
		if not Camera then
			Ctx.error("No camera found. Please try again.")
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
			Ctx.error("Please enter a FOV between 0 and 180.")
			return
		end

		Camera.FieldOfView = Value
		return `FOV set to {Value}`
	end,
})

RegisterCommand("esp", {
	description = "Show ESP on players",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Enabled else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("This feature is not supported by your executor.")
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
	description = "Show names in ESP",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Name else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("This feature is not supported by your executor.")
			return
		end
		State.ESP.Name = Target
		SaveSettings()
		return `ESP name {(Target and "on" or "off")}`
	end,
})

RegisterCommand("esp health", {
	description = "Show health in ESP",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Health else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("This feature is not supported by your executor.")
			return
		end
		State.ESP.Health = Target
		SaveSettings()
		return `ESP health {(Target and "on" or "off")}`
	end,
})

RegisterCommand("esp distance", {
	description = "Show distance in ESP",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Distance else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("This feature is not supported by your executor.")
			return
		end
		State.ESP.Distance = Target
		SaveSettings()
		return `ESP distance {(Target and "on" or "off")}`
	end,
})

RegisterCommand("esp teamcolor", {
	description = "ESP uses team colors",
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

RegisterCommand("esp skeleton", {
	description = "Show skeleton in ESP",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Skeleton else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("This feature is not supported by your executor.")
			return
		end
		State.ESP.Skeleton = Target
		SaveSettings()
		return `ESP skeleton {(Target and "on" or "off")}`
	end,
})

RegisterCommand("tracers", {
	description = "Show lines to players",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Tracer else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("This feature is not supported by your executor.")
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
	description = "Tracers use team colors",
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
	description = "Show arrows to players",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ESP.Arrows else Value
		if Target and (typeof(Drawing) ~= "table" or typeof(Drawing.new) ~= "function") then
			Ctx.error("This feature is not supported by your executor.")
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
	description = "Arrows use team colors",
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
	description = "Limit your FPS",
	arguments = function()
		return Centurion.optional(Centurion.args.number("value", "FPS limit"))
	end,
	callback = function(Ctx, Value)
		if typeof(setfpscap) ~= "function" then
			Ctx.error("FPS limiting is not supported by your executor.")
			return
		end
		if Value == nil or Value ~= Value or Value == math.huge or Value == -math.huge then
			setfpscap(0)
			return "FPS uncapped"
		end
		if Value <= 0 then
			Ctx.error("The FPS limit must be greater than 0. Leave it blank to remove the limit.")
			return
		end
		setfpscap(Value)
		return `FPS cap set to {Value}`
	end,
})

RegisterCommand("camnoclip", {
	description = "Camera through walls",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.CamNoClip.Enabled else Value

		if Target ~= State.CamNoClip.Enabled then
			State.CamNoClip.Enabled = Target

			if Target then
				State.CamNoClip.Distance = 0
				RunService:BindToRenderStep("CamNoClip", Enum.RenderPriority.Camera.Value + 1, function()
					local Camera = workspace.CurrentCamera
					if not Camera or State.Freecam.Enabled then
						return
					end

					local Focus = Camera.Focus.Position
					local Offset = Camera.CFrame.Position - Focus
					local Raw = Offset.Magnitude
					if Raw < 1 then
						return
					end
					local Dir = Offset.Unit

					local Params = RaycastParams.new()
					Params.FilterType = Enum.RaycastFilterType.Exclude
					local Character = LocalPlayer.Character
					if Character then
						Params.FilterDescendantsInstances = { Character }
					end

					local Hit = workspace:Raycast(Focus + Dir * 0.5, Dir * 500, Params)
					local Occluded = Hit ~= nil and math.abs(Hit.Distance - (Raw - 0.5)) < 2

					if Occluded and State.CamNoClip.Distance > Raw then
						Camera.CFrame = CFrame.new(Focus + Dir * State.CamNoClip.Distance) * (Camera.CFrame - Camera.CFrame.Position)
					else
						State.CamNoClip.Distance = Raw
					end
				end)
			else
				RunService:UnbindFromRenderStep("CamNoClip")
				State.CamNoClip.Distance = 0
			end
		end

		return `CamNoClip {(State.CamNoClip.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("volume", {
	description = "Set game volume",
	arguments = function()
		return Centurion.optional(Centurion.args.number("target", "Volume 0-10"))
	end,
	callback = function(Ctx, Target)
		local Amount = Target or 5
		if Amount < 0 or Amount > 10 then
			Ctx.error("Please enter a volume between 0 and 10.")
			return
		end

		GameSettings.MasterVolume = Amount / 10
		return `Volume set to {Amount}`
	end,
})

RegisterCommand("alignmentkeys", {
	description = "Turn the camera with keys",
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
	description = "Free camera",
	arguments = function()
		return Centurion.optional(Centurion.args.number("speed", "Speed (default 50)"))
	end,
	callback = function(Ctx, Speed)
		if Speed then
			if Speed <= 0 then
				Ctx.error("Speed must be greater than 0.")
				return
			end
			State.Freecam.Speed = Speed
			SaveSettings()
		end

		local Target = if Speed == nil then not State.Freecam.Enabled else true

		if Target and not workspace.CurrentCamera then
			Ctx.error("No camera found. Please try again.")
			return
		end

		if Target ~= State.Freecam.Enabled then
			State.Freecam.Enabled = Target

			if Target then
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
			else
				StopFreecam()
			end
		end

		return `Freecam {(State.Freecam.Enabled and "on" or "off")} (speed {State.Freecam.Speed})`
	end,
})

local function LogListText(Title: string, List: { string }, EmptyText: string): string
	if #List == 0 then
		return EmptyText
	end
	return `{Title} ({#List}):\n` .. table.concat(List, "\n")
end

RegisterCommand("logs join", {
	description = "Recent player joins",
	callback = function()
		return LogListText("Joins", State.Logs.Join, "No joins logged yet.")
	end,
})

RegisterCommand("logs death", {
	description = "Recent player deaths",
	callback = function()
		return LogListText("Deaths", State.Logs.Death, "No deaths logged yet.")
	end,
})

RegisterCommand("logs leave", {
	description = "Recent player leaves",
	callback = function()
		return LogListText("Leaves", State.Logs.Leave, "No leaves logged yet.")
	end,
})

RegisterCommand("logs autosave", {
	description = "Auto save logs to files",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.LogsAutoSave else Value

		if Target and typeof(writefile) ~= "function" then
			Ctx.error("Saving files is not supported by your executor.")
			return
		end

		State.LogsAutoSave = Target
		if Target then
			SaveAllLogs()
		end
		SaveSettings()

		return `Logs autosave {(Target and "on" or "off")}`
	end,
})

RegisterCommand("maxzoom", {
	description = "Set maximum zoom distance",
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
			Ctx.error("Please enter a zoom distance of 0 or more.")
			return
		end

		LocalPlayer.CameraMaxZoomDistance = Value
		return `Max zoom set to {Value}`
	end,
})

RegisterCommand("thirdperson", {
	description = "Third-person camera",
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
	description = "Alert when you lose part ownership",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.OwnershipDebug.Enabled else Value

		if Target ~= State.OwnershipDebug.Enabled then
			State.OwnershipDebug.Enabled = Target

			if Target then
				table.clear(State.OwnershipDebug.Owned)
				State.OwnershipDebug.Connection = RunService.Heartbeat:Connect(function()
					local Character = LocalPlayer.Character
					if not Character then
						return
					end

					for _, Part in Character:GetDescendants() do
						if Part:IsA("BasePart") then
							local Ok, Owner = pcall(function()
								return Part:GetNetworkOwner()
							end)
							if not Ok then
								continue
							end

							if Owner == LocalPlayer then
								State.OwnershipDebug.Owned[Part] = true
							elseif State.OwnershipDebug.Owned[Part] then
								State.OwnershipDebug.Owned[Part] = nil
								Notify("Network ownership lost", `You no longer own {Part.Name}`, "error")
								if CenturionUI.Notify then
									CenturionUI.Notify(`Lost network ownership of {Part.Name}`, false, "Ownership debug")
								end
							end
						end
					end
				end)
			elseif State.OwnershipDebug.Connection then
				State.OwnershipDebug.Connection:Disconnect()
				State.OwnershipDebug.Connection = nil
				table.clear(State.OwnershipDebug.Owned)
			end
		end

		return `Ownership debug {(State.OwnershipDebug.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("float", {
	description = "Float in the air",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off")),
			Centurion.optional(Centurion.args.number("speed", "Speed (default 10)"))
	end,
	callback = function(Ctx, Value, Speed)
		if Speed then
			if Speed <= 0 then
				Ctx.error("Speed must be greater than 0.")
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
	description = "Prevent being flung",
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

local EnabledChecks: { [string]: () -> boolean } = {
	["noclip"] = function() return State.Noclip.Enabled end,
	["follow"] = function() return State.Follow.Target ~= nil end,
	["view"] = function() return State.View.Target ~= nil end,
	["glue"] = function() return State.Glue.Target ~= nil end,
	["fly"] = function() return State.Fly.Enabled end,
	["swim"] = function() return State.Swim.Enabled end,
	["walkfling"] = function() return State.WalkFling.Enabled end,
	["autorejoin"] = function() return State.AutoRejoin.Enabled end,
	["lighting fullbright"] = function() return State.FullBright.Enabled end,
	["lighting sunrays"] = function() return State.SunRays.Enabled end,
	["lighting bloom"] = function() return State.Bloom.Enabled end,
	["lighting depth"] = function() return State.Depth.Enabled end,
	["lighting color"] = function() return State.LightingColor.Enabled end,
	["lighting blur"] = function() return State.Blur.Enabled end,
	["lighting time"] = function() return State.LightingTime.Enabled end,
	["infjump"] = function() return State.InfJump.Enabled end,
	["backflip"] = function() return State.Backflip.Enabled end,
	["esp"] = function() return State.ESP.Enabled end,
	["esp name"] = function() return State.ESP.Name end,
	["esp health"] = function() return State.ESP.Health end,
	["esp distance"] = function() return State.ESP.Distance end,
	["esp teamcolor"] = function() return State.ESP.TeamColor end,
	["esp skeleton"] = function() return State.ESP.Skeleton end,
	["tracers"] = function() return State.ESP.Tracer end,
	["tracers teamcolor"] = function() return State.ESP.TracerTeamColor end,
	["arrows"] = function() return State.ESP.Arrows end,
	["arrows teamcolor"] = function() return State.ESP.ArrowsTeamColor end,
	["alignmentkeys"] = function() return State.AlignmentKeys.Enabled end,
	["freecam"] = function() return State.Freecam.Enabled end,
	["fc"] = function() return State.Freecam.Enabled end,
	["camnoclip"] = function() return State.CamNoClip.Enabled end,
	["chatdebug"] = function() return State.ChatDebug end,
	["antifling"] = function() return State.AntiFling.Enabled end,
	["float"] = function() return State.Float.Enabled end,
	["speed"] = function() return State.Speed.Enabled end,
	["spinbot"] = function() return State.SpinBot.Speed ~= 0 end,
	["nosit"] = function() return State.NoSit.Enabled end,
	["novoid"] = function() return State.NoVoid.Enabled end,
	["clicktp"] = function() return State.ClickTP.Enabled end,
	["enableshiftlock"] = function() return State.ShiftLock.Enabled end,
	["instantprompt"] = function() return State.InstantPrompt.Enabled end,
	["diedtp"] = function() return State.DiedTP.Enabled end,
	["playanim"] = function() return State.PlayAnim.Animation ~= nil end,
	["logs autosave"] = function() return State.LogsAutoSave end,
	["debugownership"] = function() return State.OwnershipDebug.Enabled end,
}

RegisterCommand({ "cmds", "commands", "help" }, {
	description = "List all commands",
	callback = function(Ctx)
		local Groups: { [any]: { string } } = {}
		for Name, Command in Centurion.registry.commands do
			local Names = Groups[Command]
			if not Names then
				Names = {}
				Groups[Command] = Names
			end
			table.insert(Names, Name)
		end

		local Entries = {}
		for Command, Names in Groups do
			table.sort(Names)

			local IsEnabled = false
			for _, Name in Names do
				local Check = EnabledChecks[Name]
				if Check and Check() then
					IsEnabled = true
					break
				end
			end

			local Line = table.concat(Names, ", ")
			if Command.description then
				Line ..= ` — {Command.description}`
			end
			if IsEnabled then
				Line = `<font color="#00ff00">{Line}</font>`
			end

			table.insert(Entries, {
				Sort = table.concat(Names, ", "):lower(),
				Line = Line,
			})
		end
		table.sort(Entries, function(A, B)
			return A.Sort < B.Sort
		end)

		local Lines = {}
		for _, Entry in Entries do
			table.insert(Lines, Entry.Line)
		end

		return `Commands ({#Lines}):\n` .. table.concat(Lines, "\n")
	end,
})

RegisterCommand("speed", {
	description = "Move faster",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off")),
			Centurion.optional(Centurion.args.number("speed", "Speed (default 1)"))
	end,
	callback = function(Ctx, Value, Speed)
		if Speed then
			if Speed <= 0 then
				Ctx.error("Speed must be greater than 0.")
				return
			end
			State.Speed.Value = Speed
			SaveSettings()
		end

		local Target = if Value == nil then not State.Speed.Enabled else Value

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

		return `Speed {(Target and "on" or "off")} (speed {State.Speed.Value})`
	end,
})

RegisterCommand("sit", {
	description = "Sit or stand up",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Character = LocalPlayer.Character
		local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
		if not Humanoid then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
			return
		end
		local Target = if Value == nil then not Humanoid.Sit else Value
		Humanoid.Sit = Target
		return `Sit {(Target and "on" or "off")}`
	end,
})

RegisterCommand("nosit", {
	description = "Prevent sitting",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.NoSit.Enabled else Value

		if Target ~= State.NoSit.Enabled then
			State.NoSit.Enabled = Target

			if Target then
				State.NoSit.Connection = RunService.Heartbeat:Connect(function()
					local Character = LocalPlayer.Character
					local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
					if Humanoid then
						if Humanoid.Sit then
							Humanoid.Sit = false
						end
						if Humanoid:GetStateEnabled(Enum.HumanoidStateType.Seated) then
							Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, false)
						end
					end
				end)
			else
				if State.NoSit.Connection then
					State.NoSit.Connection:Disconnect()
					State.NoSit.Connection = nil
				end

				local Character = LocalPlayer.Character
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				if Humanoid then
					Humanoid:SetStateEnabled(Enum.HumanoidStateType.Seated, true)
				end
			end
		end

		return `NoSit {(State.NoSit.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("novoid", {
	description = "Stay above the void",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.NoVoid.Enabled else Value

		if Target ~= State.NoVoid.Enabled then
			State.NoVoid.Enabled = Target

			if Target then
				State.NoVoid.Connection = RunService.PreSimulation:Connect(function()
					local Character = LocalPlayer.Character
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					if not Root then
						return
					end

					local VoidY = workspace.FallenPartsDestroyHeight
					if Root.Position.Y < VoidY then
						Root.CFrame = CFrame.new(Root.Position.X, VoidY + 10, Root.Position.Z) * (Root.CFrame - Root.CFrame.Position)
						local Vel = Root.AssemblyLinearVelocity
						Root.AssemblyLinearVelocity = Vector3.new(Vel.X, math.max(Vel.Y, 0), Vel.Z)
					end
				end)
			else
				if State.NoVoid.Connection then
					State.NoVoid.Connection:Disconnect()
					State.NoVoid.Connection = nil
				end
			end
		end

		return `NoVoid {(State.NoVoid.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("gravity", {
	description = "Change gravity",
	arguments = function()
		return Centurion.optional(Centurion.args.number("value", "Gravity"))
	end,
	callback = function(Ctx, Value)
		if State.Defaults.Gravity == nil then
			State.Defaults.Gravity = workspace.Gravity
			SaveSettings()
		end

		if Value == nil then
			workspace.Gravity = State.Defaults.Gravity
			return `Gravity restored to {State.Defaults.Gravity}`
		end

		if Value < 0 then
			Ctx.error("Please enter a gravity of 0 or more.")
			return
		end

		workspace.Gravity = Value
		return `Gravity set to {Value}`
	end,
})

RegisterCommand("setpos", {
	description = "Teleport to coordinates",
	arguments = function()
		return Centurion.optional(Centurion.args.vector3("position", "Position, e.g. 10,5,10"))
	end,
	callback = function(Ctx, Position)
		if not Position then
			Ctx.error(`Please enter a position. Example: {State.Prefix}setpos 10,5,10`)
			return
		end
		local Character = LocalPlayer.Character
		local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not Root then
			Ctx.error("No character found. Please wait until you respawn, then try again.")
			return
		end
		Root.CFrame = CFrame.new(Position) * (Root.CFrame - Root.CFrame.Position)
		return `Teleported to {Position}`
	end,
})

RegisterCommand("clicktp", {
	description = "TP by pressing CTRL and LMB",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.ClickTP.Enabled else Value

		if Target ~= State.ClickTP.Enabled then
			State.ClickTP.Enabled = Target

			if Target then
				State.ClickTP.Connection = UserInputService.InputBegan:Connect(function(Input, GameProcessed)
					if GameProcessed or Input.UserInputType ~= Enum.UserInputType.MouseButton1 then
						return
					end
					if not (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
						return
					end
					if UserInputService:GetFocusedTextBox() ~= nil then
						return
					end

					local Character = LocalPlayer.Character
					local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
					local Camera = workspace.CurrentCamera
					if not Root or not Camera then
						return
					end

					local MouseLocation = UserInputService:GetMouseLocation()
					local Ray = Camera:ScreenPointToRay(MouseLocation.X, MouseLocation.Y)
					local Params = RaycastParams.new()
					Params.FilterType = Enum.RaycastFilterType.Exclude
					Params.FilterDescendantsInstances = { Character }
					local Result = workspace:Raycast(Ray.Origin, Ray.Direction * 1000, Params)
					if Result then
						Root.CFrame = CFrame.new(Result.Position + Vector3.new(0, 3, 0)) * (Root.CFrame - Root.CFrame.Position)
					end
				end)
			else
				if State.ClickTP.Connection then
					State.ClickTP.Connection:Disconnect()
					State.ClickTP.Connection = nil
				end
			end
		end

		return `ClickTP {(State.ClickTP.Enabled and "on" or "off")}`
	end,
})

RegisterCommand("spinbot", {
	description = "Spin your character",
	arguments = function()
		return Centurion.optional(Centurion.args.number("speed", "Speed (blank resets)"))
	end,
	callback = function(Ctx, Speed)
		local Amount = Speed or 0
		State.SpinBot.Speed = Amount

		if Amount ~= 0 and not State.SpinBot.Connection then
			State.SpinBot.Connection = RunService.Heartbeat:Connect(function(Dt)
				local Character = LocalPlayer.Character
				local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
				local Root = Character and Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if Humanoid then
					Humanoid.AutoRotate = false
				end
				if Root then
					Root.CFrame = Root.CFrame * CFrame.Angles(0, math.rad(State.SpinBot.Speed) * Dt, 0)
				end
			end)
		elseif Amount == 0 and State.SpinBot.Connection then
			State.SpinBot.Connection:Disconnect()
			State.SpinBot.Connection = nil

			local Character = LocalPlayer.Character
			local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
			if Humanoid then
				Humanoid.AutoRotate = true
			end
		end

		if Amount == 0 then
			return "SpinBot off"
		end
		return `SpinBot speed {Amount}`
	end,
})

RegisterCommand("bind", {
	description = "Bind a key to a command",
	arguments = function()
		return Centurion.optional(Centurion.args.string("key", "Key, e.g. k")),
			Centurion.optional(Centurion.rest(Centurion.args.string("command", "Command, or reset to unbind")))
	end,
	callback = function(Ctx, KeyText, Commands)
		if not KeyText or KeyText:match("^%s*$") then
			Ctx.error(`Please give a key. Example: {State.Prefix}bind k fly`)
			return
		end

		local Lowered = KeyText:lower()
		local SpecialNames = {
			leftshift = "LeftShift",
			rightshift = "RightShift",
			leftcontrol = "LeftControl",
			rightcontrol = "RightControl",
			leftalt = "LeftAlt",
			rightalt = "RightAlt",
			space = "Space",
			escape = "Escape",
			tab = "Tab",
			capslock = "CapsLock",
			backspace = "Backspace",
			delete = "Delete",
			insert = "Insert",
			home = "Home",
			["end"] = "End",
			pageup = "PageUp",
			pagedown = "PageDown",
			up = "Up",
			down = "Down",
			left = "Left",
			right = "Right",
			comma = "Comma",
			period = "Period",
			minus = "Minus",
			equals = "Equals",
			slash = "Slash",
			backslash = "BackSlash",
			semicolon = "Semicolon",
			quote = "Quote",
			leftbracket = "LeftBracket",
			rightbracket = "RightBracket",
		}
		local DigitNames = { "Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine" }

		local Candidates = {}
		if SpecialNames[Lowered] then
			table.insert(Candidates, SpecialNames[Lowered])
		end
		if #KeyText == 1 and tonumber(KeyText) then
			table.insert(Candidates, DigitNames[(tonumber(KeyText) :: number) + 1])
		end
		table.insert(Candidates, KeyText:upper())
		table.insert(Candidates, KeyText:sub(1, 1):upper() .. KeyText:sub(2):lower())
		table.insert(Candidates, KeyText)

		local KeyCode: Enum.KeyCode? = nil
		local KeyName: string? = nil
		for _, Name in Candidates do
			local Ok, Code = pcall(function()
				return Enum.KeyCode[Name]
			end)
			if Ok and Code then
				KeyCode = Code
				KeyName = Name
				break
			end
		end

		if not KeyCode then
			Ctx.error(`'{KeyText}' is not a valid key. Please use a key like k, f, or LeftShift.`)
			return
		end

		local CommandText = table.concat(Commands or {}, " ")
		if CommandText == "" or CommandText:lower() == "reset" then
			if State.Binds[KeyCode] then
				State.Binds[KeyCode] = nil
				return `Unbound {KeyName}`
			end
			return `{KeyName} is not bound`
		end

		State.Binds[KeyCode] = CommandText

		if not State.BindConnection then
			State.BindConnection = UserInputService.InputBegan:Connect(function(Input, GameProcessed)
				if GameProcessed or Input.UserInputType ~= Enum.UserInputType.Keyboard then
					return
				end
				local BoundCommand = State.Binds[Input.KeyCode]
				if BoundCommand then
					Centurion.execute_text(BoundCommand)
				end
			end)
		end

		return `Bound {KeyName} to {CommandText}`
	end,
})

local function StopPlayAnim()
	if State.PlayAnim.Connection then
		State.PlayAnim.Connection:Disconnect()
		State.PlayAnim.Connection = nil
	end
	if State.PlayAnim.Track then
		State.PlayAnim.Track:Stop()
		State.PlayAnim.Track = nil
	end
	if State.PlayAnim.Animation then
		State.PlayAnim.Animation:Destroy()
		State.PlayAnim.Animation = nil
	end
end

local function PlayAnimOnCharacter(Character: Model): boolean
	local Humanoid = Character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not Humanoid then
		return false
	end

	local Animator = Humanoid:WaitForChild("Animator", 10) :: Animator?
	if not Animator or not State.PlayAnim.Animation then
		return false
	end

	if State.PlayAnim.Track then
		State.PlayAnim.Track:Stop()
		State.PlayAnim.Track = nil
	end

	local Ok, Track = pcall(function()
		return Animator:LoadAnimation(State.PlayAnim.Animation :: Animation)
	end)
	if not Ok or not Track then
		return false
	end

	State.PlayAnim.Track = Track
	Track.Priority = Enum.AnimationPriority.Action4
	Track.Looped = true
	Track:Play()
	return true
end

RegisterCommand("playanim", {
	description = "Play an animation",
	arguments = function()
		return Centurion.optional(Centurion.args.number("id", "Animation id"))
	end,
	callback = function(Ctx, Id)
		if Id == nil then
			local WasPlaying = State.PlayAnim.Animation ~= nil
			StopPlayAnim()
			if WasPlaying then
				return "Animation stopped"
			end
			return "No animation playing"
		end

		if Id <= 0 or math.floor(Id) ~= Id then
			Ctx.error("Please enter a valid animation id.")
			return
		end

		if State.PlayAnim.Track then
			State.PlayAnim.Track:Stop()
			State.PlayAnim.Track = nil
		end
		if State.PlayAnim.Animation then
			State.PlayAnim.Animation:Destroy()
			State.PlayAnim.Animation = nil
		end

		local ResolvedId = tostring(math.floor(Id))
		local OkInfo, Info = pcall(function()
			return MarketplaceService:GetProductInfo(Id)
		end)
		if not (OkInfo and Info and Info.AssetTypeId == 24) then
			local OkObjects, Objects = pcall(function()
				return game:GetObjects(`rbxassetid://{ResolvedId}`)
			end)
			if OkObjects and Objects and Objects[1] then
				local AnimationId = Objects[1].AnimationId
				if AnimationId then
					ResolvedId = AnimationId:match("%?id=(%d+)") or AnimationId:match("%d+") or ResolvedId
				end
			end
		end

		local Animation = Instance.new("Animation")
		Animation.AnimationId = `rbxassetid://{ResolvedId}`
		State.PlayAnim.Animation = Animation

		if not State.PlayAnim.Connection then
			State.PlayAnim.Connection = LocalPlayer.CharacterAdded:Connect(function(Character)
				PlayAnimOnCharacter(Character)
			end)
		end

		local Character = LocalPlayer.Character
		if Character then
			local Played = PlayAnimOnCharacter(Character)
			if not Played then
				StopPlayAnim()
				Ctx.error(`Animation {math.floor(Id)} could not be loaded. Please check the id.`)
				return
			end
		end

		return `Playing animation {math.floor(Id)}`
	end,
})

local function DiedTPRoot(Character: Model?): BasePart?
	if not Character then
		return nil
	end
	return (Character:FindFirstChild("HumanoidRootPart") or Character:FindFirstChild("RootPart")) :: BasePart?
end

local function RememberAlivePos(Character: Model?)
	local Root = DiedTPRoot(Character)
	local Humanoid = Character and Character:FindFirstChildOfClass("Humanoid")
	if not Root or not Humanoid or Humanoid.Health <= 0 then
		return
	end

	local Ok, Frame = pcall(function()
		return Root.CFrame
	end)
	if Ok and Frame.Position.Y > workspace.FallenPartsDestroyHeight + 10 then
		State.DiedTP.LastAlive = Frame
	end
end

local function CaptureDeathPos(Character: Model?)
	if not Character then
		return
	end

	local Humanoid = Character:FindFirstChildOfClass("Humanoid")
	if Humanoid and Humanoid.Health > 0 then
		return
	end

	local Root = DiedTPRoot(Character)
	local TargetPos: CFrame? = nil
	if Root then
		local Ok, Frame = pcall(function()
			return Root.CFrame
		end)
		if Ok and Frame.Position.Y > workspace.FallenPartsDestroyHeight + 10 and (not State.DiedTP.LastAlive or (Frame.Position - State.DiedTP.LastAlive.Position).Magnitude <= 25) then
			TargetPos = Frame
		end
	end

	State.DiedTP.LastDeath = TargetPos or State.DiedTP.LastAlive
end

local function WatchDiedTPDeath(Character: Model, Generation: number)
	task.spawn(function()
		local Humanoid = Character:WaitForChild("Humanoid", 10) :: Humanoid?
		if not Humanoid then
			return
		end
		if not State.DiedTP.Enabled or Generation ~= State.DiedTP.Generation then
			return
		end

		if State.DiedTP.DeathConnection then
			State.DiedTP.DeathConnection:Disconnect()
			State.DiedTP.DeathConnection = nil
		end

		State.DiedTP.DeathConnection = Humanoid.Died:Connect(function()
			if State.DiedTP.Enabled and Generation == State.DiedTP.Generation then
				CaptureDeathPos(Character)
			end
		end)
	end)
end

RegisterCommand("diedtp", {
	description = "Return to death spot on respawn",
	arguments = function()
		return Centurion.optional(Centurion.args.boolean("value", "on/off"))
	end,
	callback = function(Ctx, Value)
		local Target = if Value == nil then not State.DiedTP.Enabled else Value

		if Target ~= State.DiedTP.Enabled then
			if State.DiedTP.DeathConnection then
				State.DiedTP.DeathConnection:Disconnect()
				State.DiedTP.DeathConnection = nil
			end
			if State.DiedTP.AliveConnection then
				State.DiedTP.AliveConnection:Disconnect()
				State.DiedTP.AliveConnection = nil
			end
			if State.DiedTP.TeleportConnection then
				State.DiedTP.TeleportConnection:Disconnect()
				State.DiedTP.TeleportConnection = nil
			end
			if State.DiedTP.CharacterConnection then
				State.DiedTP.CharacterConnection:Disconnect()
				State.DiedTP.CharacterConnection = nil
			end
			if State.DiedTP.RemovingConnection then
				State.DiedTP.RemovingConnection:Disconnect()
				State.DiedTP.RemovingConnection = nil
			end
			State.DiedTP.LastDeath = nil
			State.DiedTP.LastAlive = nil
			State.DiedTP.LastSampleAt = 0

			State.DiedTP.Enabled = Target
			State.DiedTP.Generation += 1
			local Generation = State.DiedTP.Generation

			if Target then
				State.DiedTP.CharacterConnection = LocalPlayer.CharacterAdded:Connect(function(Character)
					if not State.DiedTP.Enabled or Generation ~= State.DiedTP.Generation then
						return
					end
					WatchDiedTPDeath(Character, Generation)
					if State.DiedTP.LastDeath then
						local Humanoid = Character:FindFirstChildOfClass("Humanoid")
						local Root = DiedTPRoot(Character)
						local TargetPos = State.DiedTP.LastDeath
						if Humanoid and Root and TargetPos then
							local LiveHumanoid = Humanoid :: Humanoid
							local LiveRoot = Root :: BasePart
							local LiveTarget = TargetPos :: CFrame

							if (LiveRoot.CFrame.Position - LiveTarget.Position).Magnitude <= 3 then
								State.DiedTP.LastDeath = nil
								return
							end

							if State.DiedTP.TeleportConnection then
								State.DiedTP.TeleportConnection:Disconnect()
								State.DiedTP.TeleportConnection = nil
							end

							local PreviousPlatformStand = LiveHumanoid.PlatformStand
							LiveHumanoid.Sit = false
							LiveHumanoid.PlatformStand = true

							local Frames = 0
							local Settled = 0
							local Connection: RBXScriptConnection?
							local function Finish()
								if Connection then
									Connection:Disconnect()
									if State.DiedTP.TeleportConnection == Connection then
										State.DiedTP.TeleportConnection = nil
									end
								end
								if LiveHumanoid.Parent then
									LiveHumanoid.PlatformStand = PreviousPlatformStand
								end
								State.DiedTP.LastDeath = nil
							end

							Connection = RunService.PreSimulation:Connect(function()
								if not State.DiedTP.Enabled or Generation ~= State.DiedTP.Generation or LocalPlayer.Character ~= Character or not LiveRoot.Parent or not LiveHumanoid.Parent or LiveHumanoid.Health <= 0 then
									Finish()
									return
								end

								if (LiveRoot.CFrame.Position - LiveTarget.Position).Magnitude > 0.1 then
									LiveRoot.CFrame = LiveTarget
									LiveRoot.AssemblyLinearVelocity = Vector3.zero
									LiveRoot.AssemblyAngularVelocity = Vector3.zero
									Settled = 0
								else
									Settled += 1
								end

								Frames += 1
								if Settled >= 30 then
									Finish()
								elseif Frames >= 120 then
									Finish()
								end
							end)
							State.DiedTP.TeleportConnection = Connection
						end
					end
				end)
				State.DiedTP.RemovingConnection = LocalPlayer.CharacterRemoving:Connect(function(Character)
					if not State.DiedTP.Enabled or Generation ~= State.DiedTP.Generation or State.DiedTP.LastDeath then
						return
					end
					CaptureDeathPos(Character)
				end)
				State.DiedTP.AliveConnection = RunService.PreSimulation:Connect(function()
					local Now = os.clock()
					if Now - State.DiedTP.LastSampleAt < 0.15 then
						return
					end
					State.DiedTP.LastSampleAt = Now
					RememberAlivePos(LocalPlayer.Character)
				end)

				local Character = LocalPlayer.Character
				if Character then
					WatchDiedTPDeath(Character, Generation)
					RememberAlivePos(Character)
				end
			end
		end

		return `DiedTP {(State.DiedTP.Enabled and "on" or "off")}`
	end,
})



if typeof(getgenv) == "function" then
	getgenv().__centurion_loader_destroy = DestroyAll
end




------------------------------------------------------------------------
-- bots relay: websocket transport (http fallback) + terminal commands

local BASE_URL = "__BASE_URL__"
BASE_URL = string.gsub(BASE_URL, "/+$", "")

if string.sub(BASE_URL, 1, 2) == "__" then
	warn("[host] BASE_URL placeholder was not replaced - run the /host loadstring from the relay server")
	return
end

local RelayState: any = nil
if typeof(getgenv) == "function" then
	local Ok, Env = pcall(getgenv)
	if Ok and typeof(Env) == "table" then
		RelayState = Env
	end
end

local HostRelay: any = { Stopped = false }

if RelayState then
	local Previous = RelayState.__hostRelayRunning
	if typeof(Previous) == "table" and typeof(Previous.stop) == "function" then
		pcall(Previous.stop)
	elseif Previous then
		warn("[host] host relay is already running in this client")
		return
	end
	RelayState.__HostRelayDisabled = nil
	RelayState.__hostRelayRunning = HostRelay
end

local RelaySocket: any = nil

local function trimString(Value: any): string
	local Text = tostring(Value or "")
	Text = string.gsub(Text, "^%s+", "")
	Text = string.gsub(Text, "%s+$", "")
	return Text
end

local function getExecutorName(): string
	if typeof(identifyexecutor) == "function" then
		local Ok, Name = pcall(identifyexecutor)
		if Ok and Name and Name ~= "" then
			return tostring(Name)
		end
	end
	if typeof(getexecutorname) == "function" then
		local Ok, Name = pcall(getexecutorname)
		if Ok and Name and Name ~= "" then
			return tostring(Name)
		end
	end
	return "Unknown"
end

local function getDisplayName(): string
	local Ok, Value = pcall(function()
		return LocalPlayer.DisplayName
	end)
	if Ok and Value and tostring(Value) ~= "" then
		return tostring(Value)
	end
	return LocalPlayer.Name
end

local SESSION_ID = HttpService:GenerateGUID(false)

local function identityPayload(): { [string]: string }
	return {
		role = "host",
		sessionId = SESSION_ID,
		username = LocalPlayer.Name,
		displayName = getDisplayName(),
		userId = tostring(LocalPlayer.UserId),
		executor = getExecutorName(),
		placeId = tostring(game.PlaceId),
		jobId = tostring(game.JobId),
	}
end

local function withIdentity(Payload: any): { [string]: any }
	local Out: { [string]: any } = identityPayload()
	if typeof(Payload) == "table" then
		for Key, Value in pairs(Payload) do
			Out[Key] = Value
		end
	end
	return Out
end

local function urlEncode(Value: any): string
	return string.gsub(tostring(Value), "([^%w%-%_%.%~])", function(Char: string)
		return string.format("%%%02X", string.byte(Char))
	end)
end

local AutoRestartQueued = false

local function queueAutoRestart(): boolean
	if AutoRestartQueued then
		return true
	end
	if typeof(queueonteleport) ~= "function" then
		return false
	end
	local Source = "task.wait(2); if not (getgenv and getgenv().__HostRelayDisabled) then loadstring(game:HttpGet(" .. string.format("%q", BASE_URL .. "/host") .. "))() end"
	local Ok = pcall(queueonteleport, Source)
	if Ok then
		AutoRestartQueued = true
	end
	return Ok
end

local function toWebSocketBaseUrl(): string
	local Url = string.gsub(BASE_URL, "^https://", "wss://", 1)
	Url = string.gsub(Url, "^http://", "ws://", 1)
	return Url
end

local function executorRequest(Options: any): string?
	local Fn: any = nil
	if typeof(syn) == "table" and typeof(syn.request) == "function" then
		Fn = syn.request
	elseif typeof(request) == "function" then
		Fn = request
	elseif typeof(http_request) == "function" then
		Fn = http_request
	end
	if Fn then
		local Ok, Response = pcall(Fn, Options)
		if Ok and typeof(Response) == "table" then
			return Response.Body or Response.body
		end
		return nil
	end
	return nil
end

local function postJSON(Path: string, Payload: any): any
	local Url = BASE_URL .. Path
	local Encoded = HttpService:JSONEncode(Payload)
	local Body = executorRequest({
		Url = Url,
		Method = "POST",
		Headers = { ["Content-Type"] = "application/json" },
		Body = Encoded,
	})
	if Body then
		local Ok, Decoded = pcall(function()
			return HttpService:JSONDecode(Body)
		end)
		if Ok then
			return Decoded
		end
		return nil
	end
	local Ok, ResponseBody = pcall(function()
		return HttpService:PostAsync(Url, Encoded, Enum.HttpContentType.ApplicationJson)
	end)
	if Ok and ResponseBody then
		local DecodeOk, Decoded = pcall(function()
			return HttpService:JSONDecode(ResponseBody)
		end)
		if DecodeOk then
			return Decoded
		end
	end
	return nil
end

local function closeWebSocket(Socket: any)
	if Socket == nil then
		return
	end
	pcall(function()
		if Socket.Close then
			Socket:Close()
		elseif Socket.Disconnect then
			Socket:Disconnect()
		end
	end)
end

local function connectSignal(Signal: any, Handler: (...any) -> ()): any
	if Signal == nil then
		return nil
	end
	local Ok, Result = pcall(function()
		return Signal:Connect(Handler)
	end)
	if Ok then
		return Result
	end
	return nil
end

local function tryConnectWebSocket(Url: string): any
	local Libraries = {}
	if websocket ~= nil then
		table.insert(Libraries, websocket)
	end
	if WebSocket ~= nil then
		table.insert(Libraries, WebSocket)
	end
	for _, Library in ipairs(Libraries) do
		local ConnectFn: any = nil
		local OkLookup, Fn = pcall(function()
			return Library.connect or Library.Connect
		end)
		if OkLookup then
			ConnectFn = Fn
		end
		if typeof(ConnectFn) == "function" then
			local Ok, Socket = pcall(ConnectFn, Url)
			if Ok and Socket ~= nil then
				return Socket
			end
		end
	end
	return nil
end

local function sendWebSocket(Socket: any, Payload: any): boolean
	if HostRelay.Stopped or Socket == nil then
		return false
	end
	local Ok = pcall(function()
		if Socket.IsClosed == true then
			error("websocket closed")
		end
		Socket:Send(HttpService:JSONEncode(Payload))
	end)
	return Ok
end

local function stopHostRelay(Reason: string?)
	if HostRelay.Stopped then
		return
	end
	HostRelay.Stopped = true
	if RelayState then
		RelayState.__HostRelayDisabled = true
		if RelayState.__hostRelayRunning == HostRelay then
			RelayState.__hostRelayRunning = nil
		end
	end
	local Text = tostring(Reason or "Disconnected from relay. Re-run the host script to reconnect.")
	warn("[host] " .. Text)
	pcall(function()
		CenturionUI.Notify(Text, false, "Relay")
	end)
	if RelaySocket ~= nil then
		local Socket = RelaySocket
		RelaySocket = nil
		closeWebSocket(Socket)
	end
end

HostRelay.stop = function()
	stopHostRelay("restarted by re-executing the host script")
end

local function notify(Level: string, Text: any)
	local Clean = string.gsub(tostring(Text or ""), "[<>]", "")
	if Level == "error" then
		CenturionUI.Notify(Clean, false, "Error")
	elseif Level == "warn" then
		CenturionUI.Notify(Clean, false, "Warning")
	elseif Level == "ok" then
		CenturionUI.Notify(Clean, true, "Relay")
	else
		CenturionUI.Notify(Clean, true, "Info")
	end
end

local function formatBotEntry(Bot: any): string
	local Label = tostring(Bot.username or "Unknown")
	local Display = tostring(Bot.displayName or "")
	if Display ~= "" and Display ~= Label then
		Label = Label .. " (" .. Display .. ")"
	end
	local Details = {}
	if Bot.placeId and tostring(Bot.placeId) ~= "" then
		table.insert(Details, "place " .. tostring(Bot.placeId))
	end
	if Bot.jobId and tostring(Bot.jobId) ~= "" then
		table.insert(Details, "job " .. string.sub(tostring(Bot.jobId), 1, 8))
	end
	if Bot.executor and tostring(Bot.executor) ~= "" then
		table.insert(Details, tostring(Bot.executor))
	end
	if typeof(Bot.uptime) == "number" then
		table.insert(Details, "up " .. tostring(math.floor(Bot.uptime)) .. "s")
	end
	if #Details > 0 then
		return Label .. " - " .. table.concat(Details, ", ")
	end
	return Label
end

local function displayRoster(Bots: any)
	if typeof(Bots) ~= "table" or #Bots == 0 then
		notify("warn", "No bots have connected yet.")
		return
	end
	for _, Bot in ipairs(Bots) do
		local Status = if Bot.online == true then "online" else "offline"
		notify("info", "Bot: " .. formatBotEntry(Bot) .. " - " .. Status)
	end
end

local function displayBotResult(Message: string): boolean
	local Ok, Decoded = pcall(function()
		return HttpService:JSONDecode(Message)
	end)
	if not Ok or typeof(Decoded) ~= "table" then
		return false
	end
	local Bots = Decoded
	if typeof(Bots[1]) ~= "table" then
		if Bots.username == nil then
			return false
		end
		Bots = { Bots }
	end
	if #Bots == 0 then
		return false
	end
	for _, Bot in ipairs(Bots) do
		notify("ok", "Bot: " .. formatBotEntry(Bot))
	end
	return true
end

local function sendCommandRaw(Raw: string): (boolean, string?)
	local Payload = withIdentity({ type = "command", raw = Raw })
	if RelaySocket ~= nil and sendWebSocket(RelaySocket, Payload) then
		return true
	end
	local Response = postJSON("/command", Payload)
	if Response and Response.ok == false then
		if Response.code == "unauthorized" then
			stopHostRelay(Response.reason or "unauthorized")
		end
		return false, tostring(Response.reason or "Command failed to send")
	end
	if not Response then
		return false, "Could not reach the relay server. Is the Render service awake?"
	end
	if typeof(Response.roster) == "table" then
		displayRoster(Response.roster)
	end
	if typeof(Response.help) == "string" and Response.help ~= "" then
		notify("info", Response.help)
	end
	if typeof(Response.errors) == "table" and #Response.errors > 0 then
		local Messages = {}
		for _, Message in ipairs(Response.errors) do
			table.insert(Messages, tostring(Message))
		end
		return false, table.concat(Messages, "; ")
	end
	return true
end

Centurion.register_command("bots", {
	description = "show connected bots in the terminal history: bots [bots...]",
	arguments = function()
		return Centurion.optional(Centurion.rest(Centurion.args.string("bots", "Bot names")))
	end,
	callback = function(Ctx, Args)
		local Extra = if typeof(Args) == "table" then table.concat(Args, " ") else ""
		local Raw = trimString("bots " .. Extra)
		local Sent, Err = sendCommandRaw(Raw)
		if not Sent then
			Ctx.error(Err or "Failed to send command to relay.")
			return
		end
		return "Asked bots to identify themselves."
	end,
})

Centurion.register_command("disablereconnect", {
	description = "disable auto-reconnect/restart on server hop (host)",
	callback = function()
		if RelayState then
			RelayState.__HostRelayDisabled = true
		end
		return "Auto-reconnect disabled."
	end,
})

local OnCommandExecute = Centurion.events and Centurion.events.on_command_execute or Centurion.on_command_execute
if typeof(OnCommandExecute) == "function" then
	OnCommandExecute(function(Ctx: any)
		if Ctx.command == "destroy" then
			pcall(stopHostRelay, "Host unloaded.")
		end
	end)
end

if RelayState and typeof(RelayState.__centurion_loader_destroy) == "function" then
	local PreviousDestroy = RelayState.__centurion_loader_destroy
	RelayState.__centurion_loader_destroy = function()
		pcall(stopHostRelay, "Host unloaded.")
		pcall(PreviousDestroy)
	end
end

if RelayState then
	RelayState.BotHostCenturion = Centurion
	RelayState.BotHostSendCommand = function(Raw: string)
		local Text = trimString(Raw)
		if Text ~= "" then
			sendCommandRaw(Text)
		end
	end
end

local function handleServerMessage(Message: any)
	if typeof(Message) ~= "table" then
		return
	end
	if Message.type == "notice" then
		notify(Message.level or "info", Message.message or "")
	elseif Message.type == "result" then
		local Label = "bot"
		if typeof(Message.bot) == "table" and Message.bot.username then
			Label = tostring(Message.bot.username)
			if Message.bot.displayName and Message.bot.displayName ~= "" and Message.bot.displayName ~= Message.bot.username then
				Label = Label .. " (" .. tostring(Message.bot.displayName) .. ")"
			end
		end
		if Message.verb == "bots" and Message.ok == true and displayBotResult(tostring(Message.message or "")) then
			return
		end
		local Level = if Message.ok == true then "ok" else "error"
		notify(Level, Label .. ": " .. tostring(Message.message or "done"))
	elseif Message.type == "roster" then
		displayRoster(Message.bots)
	elseif Message.type == "connected" then
		notify("ok", "Connected to relay over websocket.")
	elseif Message.type == "unauthorized" or Message.type == "kick" then
		stopHostRelay(Message.reason or "Disconnected by server")
	end
end

local function syncHttp(): boolean
	local Response = postJSON("/sync", withIdentity({ type = "sync" }))
	if not Response then
		return false
	end
	if Response.ok == false then
		if Response.code == "unauthorized" then
			stopHostRelay(Response.reason or "unauthorized")
		end
		return false
	end
	if typeof(Response.messages) == "table" then
		for _, Message in ipairs(Response.messages) do
			handleServerMessage(Message)
		end
	end
	return true
end

local function connectWebSocket(): any
	local Identity = identityPayload()
	local WsUrl = toWebSocketBaseUrl()
		.. "/ws?role=" .. urlEncode(Identity.role)
		.. "&sessionId=" .. urlEncode(Identity.sessionId)
		.. "&username=" .. urlEncode(Identity.username)
		.. "&displayName=" .. urlEncode(Identity.displayName)
		.. "&userId=" .. urlEncode(Identity.userId)
		.. "&executor=" .. urlEncode(Identity.executor)
		.. "&placeId=" .. urlEncode(Identity.placeId)
		.. "&jobId=" .. urlEncode(Identity.jobId)
	local Socket = tryConnectWebSocket(WsUrl)
	if Socket == nil then
		return nil
	end
	RelaySocket = Socket
	connectSignal(Socket.OnMessage or Socket.OnMessageReceived, function(Raw: any)
		local Ok, Decoded = pcall(function()
			return HttpService:JSONDecode(tostring(Raw))
		end)
		if Ok and typeof(Decoded) == "table" then
			handleServerMessage(Decoded)
		end
	end)
	connectSignal(Socket.OnClose or Socket.OnDisconnect, function()
		if RelaySocket == Socket then
			RelaySocket = nil
		end
	end)
	return Socket
end

Players.PlayerRemoving:Connect(function(Player)
	if Player ~= LocalPlayer then
		return
	end
	if RelayState then
		RelayState.__hostRelayRunning = nil
	end
	pcall(function()
		postJSON("/leave", withIdentity({ type = "leave" }))
	end)
	if RelaySocket ~= nil then
		local Socket = RelaySocket
		RelaySocket = nil
		closeWebSocket(Socket)
	end
end)

CenturionUI.Open()

if queueAutoRestart() then
	print("[host] auto-restart on teleport queued")
else
	warn("[host] queueonteleport unavailable - auto-restart on teleport is disabled on this executor")
end

notify("info", "Host ready as " .. LocalPlayer.Name .. " (" .. getDisplayName() .. "). Press F2 to toggle this console. Type .bots to see the connected bots.")

task.spawn(function()
	local Ws: any = nil
	local NextWsRetry = 0
	local Failures = 0

	while not HostRelay.Stopped do
		local Sent = false

		if Ws ~= nil then
			local Closed = false
			pcall(function()
				Closed = Ws.IsClosed == true
			end)
			if Closed then
				Ws = nil
				RelaySocket = nil
			else
				Sent = sendWebSocket(Ws, withIdentity({ type = "heartbeat" }))
				if not Sent then
					closeWebSocket(Ws)
					Ws = nil
					RelaySocket = nil
					NextWsRetry = os.clock() + 10
				end
			end
		end

		if Ws == nil and not HostRelay.Stopped and os.clock() >= NextWsRetry then
			local OkConnect, Connected = pcall(connectWebSocket)
			if OkConnect then
				Ws = Connected
			end
			if Ws ~= nil then
				Sent = sendWebSocket(Ws, withIdentity({ type = "heartbeat" }))
				if not Sent then
					closeWebSocket(Ws)
					Ws = nil
					RelaySocket = nil
					NextWsRetry = os.clock() + 10
				end
			else
				NextWsRetry = os.clock() + 10
			end
		end

		if Ws == nil and not HostRelay.Stopped then
			local Ok = syncHttp()
			if HostRelay.Stopped then
				break
			end
			if Ok then
				Failures = 0
			else
				Failures += 1
				if Failures == 1 then
					notify("warn", "Relay server unreachable, retrying (Render free tier may be waking up)...")
				end
			end
			task.wait(2)
		else
			if Ws ~= nil and Sent then
				Failures = 0
			end
			task.wait(3)
		end
	end
end)
