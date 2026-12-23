--!strict

-- Poltergeist trap highlighting + activation (specs/Architecture.md §5). Highlights
-- TrapInstance parts and SealableDoor doors within TrapActivationRange through walls,
-- shows name/cost/cooldown, and activates the nearest ready trap on E / Left Click.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ATTR = Constants.Attributes
local TAGS = Constants.Tags

-- Frozen config is sealed/readonly; widen so dynamic trap-type lookup type-checks.
local TRAPS: { [string]: { Cost: number } } = GameConfig.Traps :: any

local TRAP_LABELS: { [string]: string } = {
	HauntedTV = "TV Assombrada",
	LightSurge = "Surto de Luzes",
	PossessedProp = "Móvel Possuído",
	SealedDoor = "Porta Selada",
	PowerOutage = "Apagão",
	OozeRug = "Poça",
}

local READY_COLOR = Color3.fromRGB(120, 255, 140)
local COOLDOWN_COLOR = Color3.fromRGB(255, 120, 120)
local UPDATE_INTERVAL = 0.15

type TrapEntry = { instance: Instance, trapId: string, trapType: string, position: Vector3 }
type Visual = { highlight: Highlight, billboard: BillboardGui, textLabel: TextLabel }

local PoltergeistController = {}

local player: Player
local activateTrap: RemoteEvent
local mobileButton: TextButton
local visuals: { [Instance]: Visual } = {}

local function getPoltergeistPosition(): Vector3?
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	return nil
end

local function getTrapEntries(): { TrapEntry }
	local entries: { TrapEntry } = {}
	for _, instance in CollectionService:GetTagged(TAGS.TrapInstance) do
		local trapId = instance:GetAttribute(ATTR.TrapId)
		local trapType = instance:GetAttribute(ATTR.TrapType)
		if typeof(trapId) == "string" and typeof(trapType) == "string" and instance:IsA("BasePart") then
			table.insert(entries, { instance = instance, trapId = trapId, trapType = trapType, position = instance.Position })
		end
	end
	for _, door in CollectionService:GetTagged(TAGS.SealableDoor) do
		local doorId = door:GetAttribute(ATTR.DoorId)
		if typeof(doorId) == "string" and door:IsA("BasePart") then
			table.insert(entries, { instance = door, trapId = doorId, trapType = "SealedDoor", position = door.Position })
		end
	end
	return entries
end

local function isReady(instance: Instance, now: number): boolean
	local cooldownEnd = instance:GetAttribute(ATTR.CooldownEnd)
	return typeof(cooldownEnd) ~= "number" or now >= cooldownEnd
end

local function ensureVisual(instance: Instance): Visual
	local existing = visuals[instance]
	if existing then
		return existing
	end

	local highlight = Instance.new("Highlight")
	highlight.Adornee = instance
	highlight.FillTransparency = 0.7
	highlight.OutlineTransparency = 0
	highlight.Parent = instance

	local billboard = Instance.new("BillboardGui")
	billboard.Adornee = instance
	billboard.Size = UDim2.fromOffset(180, 40)
	billboard.StudsOffset = Vector3.new(0, 2.5, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = instance

	local textLabel = Instance.new("TextLabel")
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	textLabel.BackgroundTransparency = 0.55
	textLabel.TextColor3 = Color3.new(1, 1, 1)
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextScaled = true
	textLabel.Parent = billboard

	local visual = { highlight = highlight, billboard = billboard, textLabel = textLabel }
	visuals[instance] = visual
	return visual
end

local function clearAll()
	for _, visual in visuals do
		visual.highlight:Destroy()
		visual.billboard:Destroy()
	end
	visuals = {}
end

local function update()
	if player:GetAttribute(ATTR.Role) ~= "Poltergeist" then
		clearAll()
		return
	end
	local pos = getPoltergeistPosition()
	if not pos then
		clearAll()
		return
	end

	local now = workspace:GetServerTimeNow() -- matches the server-replicated CooldownEnd epoch
	local range = GameConfig.Poltergeist.TrapActivationRange
	local seen: { [Instance]: boolean } = {}

	for _, entry in getTrapEntries() do
		if (entry.position - pos).Magnitude <= range then
			seen[entry.instance] = true
			local visual = ensureVisual(entry.instance)
			if isReady(entry.instance, now) then
				visual.highlight.OutlineColor = READY_COLOR
				visual.highlight.FillColor = READY_COLOR
				local config = TRAPS[entry.trapType]
				local cost = config and config.Cost or 0
				visual.textLabel.Text = string.format("%s (%d)", TRAP_LABELS[entry.trapType] or entry.trapType, cost)
			else
				visual.highlight.OutlineColor = COOLDOWN_COLOR
				visual.highlight.FillColor = COOLDOWN_COLOR
				local cooldownEnd = entry.instance:GetAttribute(ATTR.CooldownEnd)
				local remaining = typeof(cooldownEnd) == "number" and math.max(0, cooldownEnd - now) or 0
				visual.textLabel.Text = string.format("%s %.1fs", TRAP_LABELS[entry.trapType] or entry.trapType, remaining)
			end
		end
	end

	for instance, visual in visuals do
		if not seen[instance] then
			visual.highlight:Destroy()
			visual.billboard:Destroy()
			visuals[instance] = nil
		end
	end
end

local function activateNearestReady()
	if player:GetAttribute(ATTR.Role) ~= "Poltergeist" then
		return
	end
	if player:GetAttribute(ATTR.PoltergeistState) == "Stunned" then
		return
	end
	local pos = getPoltergeistPosition()
	if not pos then
		return
	end

	local now = workspace:GetServerTimeNow()
	local range = GameConfig.Poltergeist.TrapActivationRange
	local bestTrapId: string? = nil
	local bestDist = math.huge

	for _, entry in getTrapEntries() do
		local distance = (entry.position - pos).Magnitude
		if distance <= range and isReady(entry.instance, now) and distance < bestDist then
			bestDist = distance
			bestTrapId = entry.trapId
		end
	end

	if bestTrapId then
		activateTrap:FireServer({ trapId = bestTrapId })
	end
end

local function updateButton()
	mobileButton.Visible = UserInputService.TouchEnabled and player:GetAttribute(ATTR.Role) == "Poltergeist"
end

function PoltergeistController.Init()
	player = Players.LocalPlayer
	activateTrap = Remotes.Get("ActivateTrap")

	local screen = Instance.new("ScreenGui")
	screen.Name = "PoltergeistControls"
	screen.ResetOnSpawn = false
	screen.Parent = player:WaitForChild("PlayerGui")
	mobileButton = Instance.new("TextButton")
	mobileButton.Size = UDim2.fromOffset(110, 56)
	mobileButton.Position = UDim2.new(1, -130, 0, 50)
	mobileButton.BackgroundColor3 = Color3.fromRGB(150, 90, 200)
	mobileButton.BackgroundTransparency = 0.35
	mobileButton.TextColor3 = Color3.new(1, 1, 1)
	mobileButton.Font = Enum.Font.GothamBold
	mobileButton.TextSize = 16
	mobileButton.Text = "ATIVAR"
	mobileButton.Parent = screen
	mobileButton.MouseButton1Down:Connect(activateNearestReady)
	updateButton()
end

function PoltergeistController.Start()
	player:GetAttributeChangedSignal(ATTR.Role):Connect(updateButton)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.E or input.UserInputType == Enum.UserInputType.MouseButton1 then
			activateNearestReady()
		end
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= UPDATE_INTERVAL then
			accumulator -= UPDATE_INTERVAL
			update()
		end
	end)
end

return PoltergeistController
