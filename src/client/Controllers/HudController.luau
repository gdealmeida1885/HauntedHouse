--!strict

-- Lightweight programmatic HUD (specs/Architecture.md §4, M1 + M3). Reacts to
-- ReplicatedStorage.MatchState attributes and the local player's role/state attributes:
-- top bar (phase/timer/stations/role), a Human panel (Fear, Isolation, Weapon Heat),
-- a Poltergeist panel (Energy, Exposure/Stun) and a Fainted panic-countdown overlay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Constants = require(Shared:WaitForChild("Constants"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ATTR = Constants.Attributes
local NAMES = Constants.Names

local ROLE_LABELS: { [string]: string } = {
	None = "Lobby",
	Human = "Removedor de Pragas",
	Poltergeist = "Poltergeist",
}

local POLY_STATE_LABELS: { [string]: string } = {
	Ethereal = "Etéreo",
	Exposed = "Exposto",
	Stunned = "Atordoado",
}

local ISOLATION_LABELS: { [string]: string } = {
	Group = "Em Grupo",
	Near = "Afastado",
	Isolated = "ISOLADO!",
}

local HudController = {}

local player: Player
local matchState: Folder

local phaseLabel: TextLabel
local timerLabel: TextLabel
local stationsLabel: TextLabel
local seedLabel: TextLabel?
local roleBadge: TextLabel
local banner: TextLabel
local bannerToken = 0

local humanPanel: Frame
local poltergeistPanel: Frame
local statusPanel: Frame
local fearFill: Frame
local heatFill: Frame
local energyFill: Frame
local isolationLabel: TextLabel
local overheatLabel: TextLabel
local exposureLabel: TextLabel
local faintOverlay: Frame
local relicBar: Frame
local relicFill: Frame
local faintTimerLabel: TextLabel

local function formatTime(seconds: number): string
	local m = math.floor(seconds / 60)
	local s = math.floor(seconds) % 60
	return string.format("%02d:%02d", m, s)
end

local function makeBar(parent: Instance, name: string, fillColor: Color3, position: UDim2, size: UDim2): Frame
	local bar = Instance.new("Frame")
	bar.Name = name
	bar.Position = position
	bar.Size = size
	bar.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
	bar.BorderSizePixel = 0
	bar.Parent = parent
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = fillColor
	fill.BorderSizePixel = 0
	fill.Parent = bar
	return bar
end

local function makePanelLabel(parent: Instance, name: string, position: UDim2, size: UDim2, text: string): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.Position = position
	lbl.Size = size
	lbl.BackgroundTransparency = 1
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = text
	lbl.Parent = parent
	return lbl
end

local function buildGui(): ScreenGui
	local screen = Instance.new("ScreenGui")
	screen.Name = "Hud"
	screen.ResetOnSpawn = false
	screen.Parent = player:WaitForChild("PlayerGui")

	local topBar = Instance.new("Frame")
	topBar.Name = "TopBar"
	topBar.Size = UDim2.new(1, 0, 0, 34)
	topBar.Position = UDim2.new(0, 0, 0, 0)
	topBar.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
	topBar.BackgroundTransparency = 0.2
	topBar.BorderSizePixel = 0
	topBar.Parent = screen

	local function makeTopLabel(name: string, position: UDim2, size: UDim2): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.Position = position
		lbl.Size = size
		lbl.BackgroundTransparency = 1
		lbl.TextColor3 = Color3.new(1, 1, 1)
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 14
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Parent = topBar
		return lbl
	end

	phaseLabel = makeTopLabel("Phase", UDim2.fromScale(0, 0), UDim2.fromScale(0.24, 1))
	timerLabel = makeTopLabel("Timer", UDim2.fromScale(0.24, 0), UDim2.fromScale(0.14, 1))
	stationsLabel = makeTopLabel("Stations", UDim2.fromScale(0.38, 0), UDim2.fromScale(0.14, 1))

	if GameConfig.DevMode.Enabled then
		seedLabel = makeTopLabel("Seed", UDim2.fromScale(0.52, 0), UDim2.fromScale(0.16, 1))
	end

	roleBadge = makeTopLabel("Role", UDim2.fromScale(0.68, 0), UDim2.fromScale(0.32, 1))
	roleBadge.TextXAlignment = Enum.TextXAlignment.Right

	-- Relic integrity bar (Act 2+), just below the TopBar.
	relicBar = makeBar(screen, "RelicBar", Color3.fromRGB(200, 120, 255), UDim2.new(0.5, -150, 0, 40), UDim2.fromOffset(300, 14))
	relicFill = relicBar:FindFirstChild("Fill") :: Frame
	relicBar.Visible = false
	local relicLabel = makePanelLabel(relicBar, "Label", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), "Relíquia Amaldiçoada")
	relicLabel.TextXAlignment = Enum.TextXAlignment.Center
	relicLabel.TextSize = 12
	relicLabel.ZIndex = 2

	banner = Instance.new("TextLabel")
	banner.Name = "Banner"
	banner.Size = UDim2.fromScale(0.7, 0.12)
	banner.Position = UDim2.fromScale(0.15, 0.42)
	banner.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	banner.BackgroundTransparency = 0.3
	banner.TextColor3 = Color3.new(1, 1, 1)
	banner.Font = Enum.Font.GothamBold
	banner.TextScaled = true
	banner.Visible = false
	banner.Parent = screen

	-- Bottom-left role panel.
	statusPanel = Instance.new("Frame")
	statusPanel.Name = "StatusPanel"
	statusPanel.Size = UDim2.fromOffset(280, 150)
	statusPanel.Position = UDim2.new(0, 12, 1, -162)
	statusPanel.BackgroundColor3 = Color3.fromRGB(16, 16, 20)
	statusPanel.BackgroundTransparency = 0.25
	statusPanel.BorderSizePixel = 0
	statusPanel.Parent = screen

	humanPanel = Instance.new("Frame")
	humanPanel.Name = "HumanPanel"
	humanPanel.Size = UDim2.fromScale(1, 1)
	humanPanel.BackgroundTransparency = 1
	humanPanel.Parent = statusPanel
	makePanelLabel(humanPanel, "FearLabel", UDim2.fromOffset(8, 6), UDim2.fromOffset(60, 16), "Medo")
	makePanelLabel(humanPanel, "Isolation", UDim2.fromOffset(70, 6), UDim2.fromOffset(200, 16), "")
	-- store isolation label reference
	isolationLabel = humanPanel:FindFirstChild("Isolation") :: TextLabel
	local fearBar = makeBar(humanPanel, "FearBar", Color3.fromRGB(230, 90, 90), UDim2.fromOffset(8, 24), UDim2.fromOffset(264, 12))
	fearFill = fearBar:FindFirstChild("Fill") :: Frame
	makePanelLabel(humanPanel, "HeatLabel", UDim2.fromOffset(8, 44), UDim2.fromOffset(120, 16), "Calor da Arma")
	overheatLabel = makePanelLabel(humanPanel, "Overheat", UDim2.fromOffset(130, 44), UDim2.fromOffset(140, 16), "")
	overheatLabel.TextColor3 = Color3.fromRGB(255, 90, 90)
	local heatBar = makeBar(humanPanel, "HeatBar", Color3.fromRGB(90, 170, 255), UDim2.fromOffset(8, 62), UDim2.fromOffset(264, 12))
	heatFill = heatBar:FindFirstChild("Fill") :: Frame

	poltergeistPanel = Instance.new("Frame")
	poltergeistPanel.Name = "PoltergeistPanel"
	poltergeistPanel.Size = UDim2.fromScale(1, 1)
	poltergeistPanel.BackgroundTransparency = 1
	poltergeistPanel.Visible = false
	poltergeistPanel.Parent = statusPanel
	makePanelLabel(poltergeistPanel, "EnergyLabel", UDim2.fromOffset(8, 6), UDim2.fromOffset(120, 16), "Energia")
	exposureLabel = makePanelLabel(poltergeistPanel, "Exposure", UDim2.fromOffset(130, 6), UDim2.fromOffset(140, 16), "")
	exposureLabel.TextXAlignment = Enum.TextXAlignment.Right
	local energyBar = makeBar(poltergeistPanel, "EnergyBar", Color3.fromRGB(190, 140, 255), UDim2.fromOffset(8, 24), UDim2.fromOffset(264, 12))
	energyFill = energyBar:FindFirstChild("Fill") :: Frame

	-- Fainted panic-countdown overlay.
	faintOverlay = Instance.new("Frame")
	faintOverlay.Name = "FaintOverlay"
	faintOverlay.Size = UDim2.fromScale(1, 1)
	faintOverlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	faintOverlay.BackgroundTransparency = 0.55
	faintOverlay.Visible = false
	faintOverlay.Parent = screen
	local faintTitle = Instance.new("TextLabel")
	faintTitle.Name = "FaintTitle"
	faintTitle.Size = UDim2.fromScale(1, 0.2)
	faintTitle.Position = UDim2.fromScale(0, 0.35)
	faintTitle.BackgroundTransparency = 1
	faintTitle.TextColor3 = Color3.fromRGB(255, 120, 120)
	faintTitle.Font = Enum.Font.GothamBold
	faintTitle.TextScaled = true
	faintTitle.Text = "DESMAIADO"
	faintTitle.Parent = faintOverlay
	faintTimerLabel = Instance.new("TextLabel")
	faintTimerLabel.Name = "FaintTimer"
	faintTimerLabel.Size = UDim2.fromScale(1, 0.15)
	faintTimerLabel.Position = UDim2.fromScale(0, 0.55)
	faintTimerLabel.BackgroundTransparency = 1
	faintTimerLabel.TextColor3 = Color3.new(1, 1, 1)
	faintTimerLabel.Font = Enum.Font.GothamBold
	faintTimerLabel.TextScaled = true
	faintTimerLabel.Text = ""
	faintTimerLabel.Parent = faintOverlay

	return screen
end

local function getString(instance: Instance, name: string, default: string): string
	local value = instance:GetAttribute(name)
	if typeof(value) == "string" then
		return value
	end
	return default
end

local function getNumber(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	if typeof(value) == "number" then
		return value
	end
	return default
end

local function updateStatus()
	local phase = getString(matchState, ATTR.Phase, "Lobby")
	local act = getNumber(matchState, ATTR.Act, 1)
	local time = getNumber(matchState, ATTR.TimeRemaining, 0)
	local done = getNumber(matchState, ATTR.StationsCompleted, 0)
	local required = getNumber(matchState, ATTR.StationsRequired, 3)

	phaseLabel.Text = string.format("%s · Act %d", phase, act)
	timerLabel.Text = formatTime(time)
	stationsLabel.Text = string.format("%d/%d", done, required)

	relicBar.Visible = phase == "Playing" and matchState:GetAttribute(ATTR.RelicUnlocked) == true
	local integrity = getNumber(matchState, ATTR.RelicIntegrity, GameConfig.Relic.MaxIntegrity)
	relicFill.Size = UDim2.fromScale(math.clamp(integrity / GameConfig.Relic.MaxIntegrity, 0, 1), 1)

	if seedLabel then
		local seed = getNumber(matchState, ATTR.Seed, 0)
		seedLabel.Text = "Seed " .. seed
	end
end

local function updateRoleBadge()
	local role = getString(player, ATTR.Role, "None")
	if role == "Poltergeist" then
		local state = getString(player, ATTR.PoltergeistState, "Ethereal")
		roleBadge.Text = "Poltergeist · " .. (POLY_STATE_LABELS[state] or state)
		roleBadge.TextColor3 = Color3.fromRGB(200, 150, 255)
	elseif role == "Human" then
		roleBadge.Text = ROLE_LABELS.Human
		roleBadge.TextColor3 = Color3.fromRGB(120, 220, 140)
	else
		roleBadge.Text = ROLE_LABELS.None
		roleBadge.TextColor3 = Color3.fromRGB(200, 200, 200)
	end
end

local function updatePanels()
	local role = getString(player, ATTR.Role, "None")
	local playerState = getString(player, ATTR.PlayerState, "Lobby")
	humanPanel.Visible = role == "Human"
	poltergeistPanel.Visible = role == "Poltergeist"
	statusPanel.Visible = role == "Human" or role == "Poltergeist"
	faintOverlay.Visible = role == "Human" and playerState == "Fainted"

	if role == "Human" then
		local fear = getNumber(player, ATTR.Fear, 0)
		fearFill.Size = UDim2.fromScale(math.clamp(fear / 100, 0, 1), 1)

		local tier = getString(player, ATTR.IsolationTier, "Group")
		isolationLabel.Text = ISOLATION_LABELS[tier] or tier
		isolationLabel.TextColor3 = if tier == "Isolated" then Color3.fromRGB(255, 110, 110) else Color3.fromRGB(180, 240, 180)

		local heat = getNumber(player, ATTR.WeaponHeat, 0)
		heatFill.Size = UDim2.fromScale(math.clamp(heat / 100, 0, 1), 1)
		overheatLabel.Text = if player:GetAttribute(ATTR.WeaponOverheated) == true then "SUPERAQUECIDO" else ""

		if playerState == "Fainted" then
			local panic = getNumber(player, ATTR.PanicTimeLeft, 0)
			faintTimerLabel.Text = string.format("Resgate em %.1fs", panic)
		end
	elseif role == "Poltergeist" then
		local energy = getNumber(player, ATTR.Energy, 0)
		energyFill.Size = UDim2.fromScale(math.clamp(energy / 100, 0, 1), 1)
		local state = getString(player, ATTR.PoltergeistState, "Ethereal")
		if state == "Stunned" then
			exposureLabel.Text = "ATORDOADO"
			exposureLabel.TextColor3 = Color3.fromRGB(255, 200, 90)
		elseif state == "Exposed" then
			local left = getNumber(player, ATTR.ExposureTimeLeft, 0)
			exposureLabel.Text = string.format("Exposto %.1fs", left)
			exposureLabel.TextColor3 = Color3.fromRGB(255, 140, 140)
		else
			exposureLabel.Text = ""
		end
	end
end

-- Local Poltergeist self-visibility while Ethereal. Client-side Transparency edits on
-- the local character do not replicate, so the owner sees a 0.6 silhouette while other
-- clients keep the server's Transparency = 1. Deferred so the server's replicated
-- Transparency lands first. HumanoidRootPart is left to the server (always invisible).
local function applySelfVisibility()
	local character = player.Character
	if not character then
		return
	end
	local role = getString(player, ATTR.Role, "None")
	local state = getString(player, ATTR.PoltergeistState, "Ethereal")
	local target = if role == "Poltergeist" and state == "Ethereal" then 0.6 else 0
	task.defer(function()
		if player.Character ~= character then
			return -- character changed; a later call handles it
		end
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				if part.Name ~= "HumanoidRootPart" then
					part.Transparency = target
				end
			elseif part:IsA("Decal") then
				part.Transparency = target
			end
		end
	end)
end

local function showBanner(text: string)
	bannerToken += 1
	local token = bannerToken
	banner.Text = text
	banner.Visible = true
	task.delay(3, function()
		if token == bannerToken then
			banner.Visible = false
		end
	end)
end

function HudController.Init()
	player = Players.LocalPlayer
	matchState = ReplicatedStorage:WaitForChild(NAMES.MatchState) :: Folder
	buildGui()
	updateStatus()
	updateRoleBadge()
	updatePanels()
end

function HudController.Start()
	local watched = { ATTR.Phase, ATTR.Act, ATTR.TimeRemaining, ATTR.StationsCompleted, ATTR.StationsRequired, ATTR.Seed, ATTR.RelicUnlocked, ATTR.RelicIntegrity }
	for _, name in watched do
		matchState:GetAttributeChangedSignal(name):Connect(updateStatus)
	end

	player:GetAttributeChangedSignal(ATTR.Role):Connect(function()
		updateRoleBadge()
		updatePanels()
		applySelfVisibility()
	end)
	player:GetAttributeChangedSignal(ATTR.PoltergeistState):Connect(function()
		updateRoleBadge()
		updatePanels()
		applySelfVisibility()
	end)

	local playerWatched = {
		ATTR.Fear,
		ATTR.FaintCount,
		ATTR.PanicTimeLeft,
		ATTR.IsolationTier,
		ATTR.WeaponHeat,
		ATTR.WeaponOverheated,
		ATTR.Energy,
		ATTR.ExposureTimeLeft,
		ATTR.PlayerState,
	}
	for _, name in playerWatched do
		player:GetAttributeChangedSignal(name):Connect(updatePanels)
	end

	player.CharacterAdded:Connect(applySelfVisibility)
	applySelfVisibility()

	Remotes.Get("RoundAnnouncement").OnClientEvent:Connect(function(payload)
		if typeof(payload) == "table" and payload.text then
			showBanner(payload.text)
		end
	end)
end

return HudController
