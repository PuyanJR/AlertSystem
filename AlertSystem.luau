--!strict
--[[ 
	AlertSystem.luau | ModuleScript
	Authors: @david.ltc / Big Pickle@opencode
	Date: 12.30.2026 --yo its my bday today

 Ported and generalized from the leaked place's top-of-screen alert system:
   * game.StarterPlayer.StarterPlayerScripts.CL_MAIN_GameScript
       - newAlert(...)   (lines 2045-2172)
       - handleAlert(...) (lines 2014-2044)
       - queue v56, container l_Alerts_0 (line 105)
   * game.StarterGui.GameGui.Alerts (container layout)
   * game.ReplicatedStorage.Remote.Alert (server -> client payload)

Self-contained: creates its own ScreenGui + Alerts container on first use.
Put this ModuleScript in ReplicatedStorage (or StarterPlayerScripts) and
require it from a LocalScript.
]]
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local AlertSystem = {}

AlertSystem.Config = {
	MaxVisible = 4,
	DefaultDuration = 4.5,
	DefaultColor = Color3.new(1, 1, 1),
	ContainerSize = UDim2.new(1.125, 0, 0.06, 0),
	ContainerPosition = UDim2.new(0.5, 0, 0.025, 0),
	ProgressBarThreshold = 8,
	FontName = "Ubuntu",
	ProgressImage = "rbxassetid://156579757",
	ScreenGuiName = "AlertSystemGui",
	ContainerName = "Alerts",
	DisplayOrder = 10,
	FadeDuration = 0.3,
	MoveDuration = 0.325,
	EventLabel = nil :: TextLabel?, -- optional HUD label for Mode = "event"
}

export type AlertMode = "normal" | "prompt" | "rainbow" | "event"

export type AlertOptions = {
	Color: Color3?,
	Duration: number?,
	Mode: AlertMode?,
	DisableAutoLocalize: boolean?,
	Priority: boolean?,
	ProgressBar: boolean?,
	EventLabel: TextLabel?,
}

local container: Frame? = nil
local queue: { Frame } = {}

local function getFont(weight: Enum.FontWeight): Font
	local ok, font = pcall(Font.fromName, AlertSystem.Config.FontName, weight)
	if ok then
		return font
	end
	return Font.fromEnum(weight == Enum.FontWeight.Bold and Enum.Font.GothamBold or Enum.Font.Gotham)
end

--- Optionally attach the module to an existing Alerts Frame (e.g. GameGui.Alerts).
--- Passing nil restores automatic ScreenGui creation.
function AlertSystem.SetContainer(newContainer: Frame?)
	queue = {}
	container = newContainer
end

local function ensureContainer(): Frame
	if container and container.Parent then
		return container
	end
	local player = Players.LocalPlayer
	if not player then
		error("AlertSystem must be required from a LocalScript on the client")
	end
	local playerGui = player:WaitForChild("PlayerGui")
	local cfg = AlertSystem.Config

	local screenGui = playerGui:FindFirstChild(cfg.ScreenGuiName)
	if not screenGui or not screenGui:IsA("ScreenGui") then
		screenGui = Instance.new("ScreenGui")
		screenGui.Name = cfg.ScreenGuiName
		screenGui.IgnoreGuiInset = true
		screenGui.ResetOnSpawn = false
		screenGui.DisplayOrder = cfg.DisplayOrder
		screenGui.Parent = playerGui
	end

	local frame = screenGui:FindFirstChild(cfg.ContainerName)
	if not frame or not frame:IsA("Frame") then
		frame = Instance.new("Frame")
		frame.Name = cfg.ContainerName
		frame.Size = cfg.ContainerSize
		frame.Position = cfg.ContainerPosition
		frame.AnchorPoint = Vector2.new(0.5, 0)
		frame.BackgroundTransparency = 1
		frame.ZIndex = 2
		frame.Parent = screenGui
	end

	container = frame
	return frame
end

local function dismiss(frame: Frame)
	local index = table.find(queue, frame)
	if index then
		table.remove(queue, index)
	end
	if frame:GetAttribute("Dismissing") then
		return
	end
	frame:SetAttribute("Dismissing", true)
	frame.ZIndex = 0

	local label = frame:FindFirstChild("Alert")
	if label and label:IsA("TextLabel") then
		TweenService:Create(label, TweenInfo.new(AlertSystem.Config.FadeDuration, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
	end
	frame:TweenPosition(UDim2.new(0.5, 0, index or 1, 0), Enum.EasingDirection.In, Enum.EasingStyle.Sine, AlertSystem.Config.MoveDuration, true)
	task.delay(AlertSystem.Config.FadeDuration, function()
		frame:Destroy()
	end)
end

local function updateLayout(forceRemove: Frame?)
	local root = container
	if not root then
		return
	end

	-- Iterate backwards so removals never skip an entry.
	for index = #queue, 1, -1 do
		local frame = queue[index]
		if frame.Parent ~= root or frame:GetAttribute("Dismissing") then
			table.remove(queue, index)
		elseif index > AlertSystem.Config.MaxVisible or frame == forceRemove then
			dismiss(frame)
		end
	end

	for index, frame in ipairs(queue) do
		local label = frame:FindFirstChild("Alert")
		if label and label:IsA("TextLabel") then
			frame:TweenPosition(UDim2.new(0.5, 0, index - 1, 0), Enum.EasingDirection.Out, Enum.EasingStyle.Sine, AlertSystem.Config.MoveDuration, true)
			TweenService:Create(label, TweenInfo.new(AlertSystem.Config.FadeDuration, Enum.EasingStyle.Quint, Enum.EasingDirection.In), {
				TextTransparency = 0,
				TextStrokeTransparency = 0.8,
			}):Play()
		end
	end
end

--- Immediately fade out every queued alert.
function AlertSystem.Clear()
	for index = #queue, 1, -1 do
		dismiss(queue[index])
	end
end

local function showEvent(message: string, color: Color3?, duration: number, eventLabel: TextLabel?)
	local label = eventLabel or AlertSystem.Config.EventLabel
	if not label or label.Parent == nil then
		return nil
	end
	local baseColor = color or label.TextColor3
	label.Text = message
	label.TextColor3 = baseColor
	label.TextStrokeTransparency = 0.625
	label.TextTransparency = 0
	label:TweenSize(UDim2.new(1, 0, 0.8, 0), Enum.EasingDirection.Out, Enum.EasingStyle.Quint, 0.5, true)

	local endTime = os.clock() + duration
	task.spawn(function()
		while os.clock() < endTime and label.Parent do
			label.TextColor3 = baseColor:Lerp(Color3.new(1, 0, 0), math.abs(math.sin(os.clock() * 3)))
			task.wait()
		end
		if label.Parent then
			label.TextColor3 = baseColor
			label.TextStrokeTransparency = 1
			label.TextTransparency = 0
			if label.Size.Y.Scale >= 0.79 then
				label:TweenSize(UDim2.new(1.2, 0, 0.35, 0), Enum.EasingDirection.Out, Enum.EasingStyle.Quint, 0.3, true)
			end
		end
	end)
	return label
end

--- Positional signature matches the original newAlert / Remote.Alert payload:
---   (Message, Color, Duration, Mode, DisableAutoLocalize, Priority)
--- You can also pass an options table as the 2nd argument.
--- Returns the created TextLabel (or nil if suppressed).
function AlertSystem.Show(
	message: any,
	colorOrOptions: Color3 | AlertOptions?,
	durationArg: number?,
	modeArg: AlertMode?,
	disableAutoLocalizeArg: boolean?,
	priorityArg: boolean?
): TextLabel?
	if typeof(message) ~= "string" then
		message = tostring(message)
	end

	local options: AlertOptions
	if typeof(colorOrOptions) == "table" then
		options = colorOrOptions
	else
		options = {
			Color = if typeof(colorOrOptions) == "Color3" then colorOrOptions else nil,
			Duration = durationArg,
			Mode = modeArg,
			DisableAutoLocalize = disableAutoLocalizeArg,
			Priority = priorityArg,
		}
	end

	local cfg = AlertSystem.Config
	local color = options.Color or cfg.DefaultColor
	local duration = options.Duration or cfg.DefaultDuration
	local mode = options.Mode or "normal"
	local priority = options.Priority == true

	if mode == "event" then
		return showEvent(message, options.Color, duration, options.EventLabel)
	end
	if mode == "prompt" then
		if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
			return nil
		end
		priority = true
	end

	local root = ensureContainer()
	local frame = Instance.new("Frame")
	frame.Name = "Alert_Frame"
	frame.Size = UDim2.new(1, 0, 1, 0)
	frame.Position = UDim2.new(0.5, 0, -1, 0)
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.BackgroundTransparency = 1
	frame:SetAttribute("Priority", priority)

	local uiScale = Instance.new("UIScale")
	uiScale.Scale = 0
	uiScale.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "Alert"
	label.ZIndex = 3
	label.Text = message
	label.TextColor3 = color
	label.TextScaled = true
	label.FontFace = getFont(if mode == "prompt" then Enum.FontWeight.Bold else Enum.FontWeight.Regular)
	label.TextStrokeTransparency = 1
	label.BackgroundTransparency = 1
	label.BackgroundColor3 = Color3.new()
	label.BorderSizePixel = 0
	label.Size = UDim2.new(1, 0, 1, 0)
	if options.DisableAutoLocalize then
		label.AutoLocalize = false
	end
	label.Parent = frame

	if options.ProgressBar ~= false and duration > cfg.ProgressBarThreshold then
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = color
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5, 0.5)
		bar.Size = UDim2.new(1, 0, 0.1, 0)
		bar.Parent = label

		local shine = Instance.new("ImageLabel")
		shine.Image = cfg.ProgressImage
		shine.Size = UDim2.fromScale(1, 1)
		shine.BackgroundTransparency = 1
		shine.ImageTransparency = 0.5
		shine.Parent = bar

		bar:TweenSize(UDim2.new(0, 0, 0.1, 0), Enum.EasingDirection.Out, Enum.EasingStyle.Linear, duration, true)
	end

	if mode == "rainbow" then
		local hue = 0
		local connection: RBXScriptConnection? = nil
		connection = RunService.Heartbeat:Connect(function(dt)
			hue = (hue + dt * 0.5) % 1
			label.TextColor3 = Color3.fromHSV(hue, 1, 1)
		end)
		label.Destroying:Connect(function()
			if connection then
				connection:Disconnect()
			end
		end)
	end

	-- Insert after the leading block of priority alerts, matching the original.
	local insertAt = 1
	for i = 1, #queue do
		if queue[i]:GetAttribute("Priority") == true then
			insertAt = i + 1
		else
			break
		end
	end
	table.insert(queue, insertAt, frame)
	frame.Parent = root

	updateLayout()

	local enterInfo = TweenInfo.new(cfg.MoveDuration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	TweenService:Create(uiScale, enterInfo, { Scale = 1 }):Play()
	TweenService:Create(label, enterInfo, {
		TextTransparency = 0,
		TextStrokeTransparency = 0.8,
	}):Play()

	task.delay(duration, function()
		if frame.Parent == root and not frame:GetAttribute("Dismissing") and label.TextTransparency <= 0 then
			updateLayout(frame)
		end
	end)

	return label
end

--- Alias so existing code calling `Alert(...)` keeps working.
AlertSystem.Alert = AlertSystem.Show

return AlertSystem
