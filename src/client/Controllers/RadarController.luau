--!strict

-- Compact PKE meter (specs/Mechanics.md §3.3): 3 signal bars reacting to the
-- server-computed RadarLevel (0..3), visible only for Active Humans, with a pulsing
-- beep feedback dot. No audio assets in greybox, so the "beep" is a visual pulse.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local ATTR = Constants.Attributes
local NAMES = Constants.Names

local LEVEL_COLORS: { Color3 } = {
	Color3.fromRGB(90, 220, 120), -- 1 weak
	Color3.fromRGB(230, 220, 90), -- 2 mid
	Color3.fromRGB(255, 90, 90), -- 3 strong
}

local RadarController = {}

local player: Player
local matchState: Folder
local widget: Frame
local relicTracker: Frame
local relicArrow: TextLabel
local bars: { Frame } = {}
local beepDot: Frame
local pulse = 0

local function getNumber(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function getString(instance: Instance, name: string, default: string): string
	local value = instance:GetAttribute(name)
	return if typeof(value) == "string" then value else default
end

local function buildGui()
	local screen = Instance.new("ScreenGui")
	screen.Name = "Radar"
	screen.ResetOnSpawn = false
	screen.Parent = player:WaitForChild("PlayerGui")

	widget = Instance.new("Frame")
	widget.Name = "PkeMeter"
	widget.Size = UDim2.fromOffset(132, 64)
	widget.Position = UDim2.new(1, -144, 0, 44)
	widget.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
	widget.BackgroundTransparency = 0.25
	widget.BorderSizePixel = 0
	widget.Parent = screen

	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromOffset(132, 18)
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.fromRGB(140, 240, 160)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.Text = "PKE"
	title.Parent = widget

	for i = 0, 2 do
		local bar = Instance.new("Frame")
		bar.Name = "Bar" .. (i + 1)
		bar.Size = UDim2.fromOffset(22, 12 + i * 7)
		bar.Position = UDim2.fromOffset(12 + i * 28, 36 - i * 7)
		bar.BackgroundColor3 = Color3.fromRGB(50, 50, 60)
		bar.BorderSizePixel = 0
		bar.Parent = widget
		bars[i + 1] = bar
	end

	beepDot = Instance.new("Frame")
	beepDot.Name = "BeepDot"
	beepDot.Size = UDim2.fromOffset(10, 10)
	beepDot.Position = UDim2.fromOffset(112, 50)
	beepDot.BackgroundColor3 = Color3.fromRGB(120, 255, 140)
	beepDot.BorderSizePixel = 0
	beepDot.AnchorPoint = Vector2.new(0.5, 0.5)
	beepDot.Parent = widget
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = beepDot

	-- Act 2+ Relic tracker: arrow rotated toward RelicPosition relative to the camera.
	relicTracker = Instance.new("Frame")
	relicTracker.Name = "RelicTracker"
	relicTracker.Size = UDim2.fromOffset(132, 58)
	relicTracker.Position = UDim2.fromOffset(0, 66)
	relicTracker.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
	relicTracker.BackgroundTransparency = 0.25
	relicTracker.BorderSizePixel = 0
	relicTracker.Visible = false
	relicTracker.Parent = widget
	relicArrow = Instance.new("TextLabel")
	relicArrow.Size = UDim2.fromOffset(36, 36)
	relicArrow.Position = UDim2.fromOffset(48, 2)
	relicArrow.BackgroundTransparency = 1
	relicArrow.TextColor3 = Color3.fromRGB(200, 120, 255)
	relicArrow.Font = Enum.Font.GothamBold
	relicArrow.TextSize = 30
	relicArrow.Text = "▲"
	relicArrow.Parent = relicTracker
	local arrowLabel = Instance.new("TextLabel")
	arrowLabel.Size = UDim2.fromOffset(132, 16)
	arrowLabel.Position = UDim2.fromOffset(0, 40)
	arrowLabel.BackgroundTransparency = 1
	arrowLabel.TextColor3 = Color3.fromRGB(200, 120, 255)
	arrowLabel.Font = Enum.Font.GothamBold
	arrowLabel.TextSize = 12
	arrowLabel.Text = "Relíquia"
	arrowLabel.Parent = relicTracker
end

local function updateRelicArrow()
	local relicPosition = matchState:GetAttribute(ATTR.RelicPosition)
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	local camera = workspace.CurrentCamera
	if matchState:GetAttribute(ATTR.RelicUnlocked) ~= true or typeof(relicPosition) ~= "Vector3" or not hrp or not hrp:IsA("BasePart") or not camera then
		relicTracker.Visible = false
		return
	end
	relicTracker.Visible = true
	local look = camera.CFrame.LookVector
	local to = relicPosition - hrp.Position
	-- Signed XZ angle from camera forward to the relic direction (clockwise = right).
	local angle = math.atan2(look.X * to.Z - look.Z * to.X, look.X * to.X + look.Z * to.Z)
	relicArrow.Rotation = math.deg(angle)
end

local function update(dt: number)
	local role = getString(player, ATTR.Role, "None")
	local state = getString(player, ATTR.PlayerState, "Lobby")
	local visible = role == "Human" and state == "Active"
	widget.Visible = visible
	if not visible then
		return
	end
	updateRelicArrow()

	local level = getNumber(player, ATTR.RadarLevel, 0)
	local color = LEVEL_COLORS[level] or Color3.fromRGB(50, 50, 60)
	for i = 1, 3 do
		bars[i].BackgroundColor3 = if i <= level then color else Color3.fromRGB(50, 50, 60)
	end

	-- Pulsing beep: faster + stronger with level.
	if level > 0 then
		pulse += dt * (4 + level * 4)
		local scale = 1 + 0.4 * math.sin(pulse)
		beepDot.Size = UDim2.fromOffset(10 * scale, 10 * scale)
		beepDot.BackgroundColor3 = color
	else
		beepDot.Size = UDim2.fromOffset(10, 10)
		beepDot.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
	end
end

function RadarController.Init()
	player = Players.LocalPlayer
	matchState = ReplicatedStorage:WaitForChild(NAMES.MatchState) :: Folder
	buildGui()
end

function RadarController.Start()
	RunService.Heartbeat:Connect(update)
end

return RadarController
