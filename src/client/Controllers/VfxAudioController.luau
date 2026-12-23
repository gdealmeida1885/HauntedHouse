--!strict

-- Cartoony Scooby-Doo / Poltergeist greybox feedback (specs/Architecture.md §5):
-- screen flash + camera shake on scares, trap-specific flashes (TV, lights, prop,
-- seal glow, room darkening, ooze puddle) and Poltergeist alert pings. No audio
-- assets in greybox, so "SFX" is visual-only.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local ALERT_TEXT: { [string]: string } = {
	MinigameFail = "FALHA NO MINIGAME!",
	StationComplete = "ESTAÇÃO CONCLUÍDA!",
	RelicUnderAttack = "RELÍQUIA SOB ATAQUE!",
}

local VfxAudioController = {}

local player: Player
local flashOverlay: Frame
local flashToken = 0
local shakeToken = 0

local function createFlash(position: Vector3, color: Color3, size: number, duration: number)
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(size, size, size)
	part.Position = position
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.15
	part.Parent = workspace
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = 8
	light.Range = size
	light.Parent = part
	task.delay(duration, function()
		part:Destroy()
	end)
end

local function screenFlash(color: Color3, duration: number)
	flashToken += 1
	local token = flashToken
	flashOverlay.BackgroundColor3 = color
	flashOverlay.BackgroundTransparency = 0.5
	flashOverlay.Visible = true
	local tween = TweenService:Create(flashOverlay, TweenInfo.new(duration), { BackgroundTransparency = 1 })
	tween:Play()
	tween.Completed:Connect(function()
		if token == flashToken then
			flashOverlay.Visible = false
		end
	end)
end

local function cameraShake(duration: number, magnitude: number)
	shakeToken += 1
	local token = shakeToken
	task.spawn(function()
		local start = os.clock()
		while os.clock() - start < duration do
			if shakeToken ~= token then
				return
			end
			local camera = workspace.CurrentCamera
			if not camera then
				return
			end
			camera.CFrame = camera.CFrame
				* CFrame.new(Vector3.new((math.random() - 0.5) * magnitude, (math.random() - 0.5) * magnitude, 0))
			task.wait(0.05)
		end
	end)
end

local function createOozePuddle(position: Vector3)
	local puddle = Instance.new("Part")
	puddle.Shape = Enum.PartType.Cylinder
	-- Cylinder length runs along X; rotate 90° about Z to lay it flat on the floor.
	puddle.Size = Vector3.new(0.2, 14, 14)
	puddle.CFrame = CFrame.new(position.X, 0.1, position.Z) * CFrame.Angles(0, 0, math.rad(90))
	puddle.Anchored = true
	puddle.CanCollide = false
	puddle.CanQuery = false
	puddle.CanTouch = false
	puddle.Material = Enum.Material.Neon
	puddle.Color = Color3.fromRGB(140, 255, 160)
	puddle.Transparency = 0.3
	puddle.Parent = workspace
	task.delay(6, function()
		puddle:Destroy()
	end)
end

local function onTrapTriggered(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local trapType = (payload :: { trapType: unknown }).trapType
	local position = (payload :: { position: unknown }).position
	if typeof(trapType) ~= "string" or typeof(position) ~= "Vector3" then
		return
	end

	if trapType == "HauntedTV" then
		createFlash(position, Color3.fromRGB(120, 180, 255), 10, 0.5)
	elseif trapType == "LightSurge" then
		createFlash(position, Color3.fromRGB(255, 240, 150), 16, 0.6)
		screenFlash(Color3.fromRGB(255, 255, 220), 0.3)
	elseif trapType == "PossessedProp" then
		createFlash(position, Color3.fromRGB(255, 140, 80), 12, 0.5)
		cameraShake(0.35, 0.4)
	elseif trapType == "SealedDoor" then
		createFlash(position, Color3.fromRGB(150, 80, 220), 8, 0.5)
	elseif trapType == "PowerOutage" then
		screenFlash(Color3.fromRGB(0, 0, 0), 0.5)
		createFlash(position, Color3.fromRGB(60, 60, 80), 14, 0.4)
	elseif trapType == "OozeRug" then
		createOozePuddle(position)
	end
end

local function onHumanScared(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local targetUserId = (payload :: { targetUserId: unknown }).targetUserId
	if typeof(targetUserId) == "number" and targetUserId == player.UserId then
		screenFlash(Color3.fromRGB(255, 60, 60), 0.35)
		cameraShake(0.35, 0.5)
	end
end

local function onPoltergeistAlert(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local position = (payload :: { position: unknown }).position
	local reason = (payload :: { reason: unknown }).reason
	if typeof(position) ~= "Vector3" then
		return
	end
	createFlash(position, Color3.fromRGB(255, 100, 100), 10, 0.6)

	-- 3s through-walls ping anchored to an invisible part at the alert position.
	local anchor = Instance.new("Part")
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = position
	anchor.Parent = workspace
	local billboard = Instance.new("BillboardGui")
	billboard.AlwaysOnTop = true
	billboard.Size = UDim2.fromOffset(180, 50)
	billboard.StudsOffset = Vector3.new(0, 4, 0)
	billboard.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(255, 90, 90)
	label.TextStrokeTransparency = 0
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = "! " .. (if typeof(reason) == "string" then ALERT_TEXT[reason] or "" else "")
	label.Parent = billboard
	task.delay(3, function()
		anchor:Destroy()
	end)
end

function VfxAudioController.Init()
	player = Players.LocalPlayer

	local screen = Instance.new("ScreenGui")
	screen.Name = "VfxOverlay"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.Parent = player:WaitForChild("PlayerGui")

	flashOverlay = Instance.new("Frame")
	flashOverlay.Size = UDim2.fromScale(1, 1)
	flashOverlay.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	flashOverlay.BackgroundTransparency = 1
	flashOverlay.Visible = false
	flashOverlay.Parent = screen
end

function VfxAudioController.Start()
	Remotes.Get("TrapTriggered").OnClientEvent:Connect(onTrapTriggered)
	Remotes.Get("HumanScared").OnClientEvent:Connect(onHumanScared)
	Remotes.Get("PoltergeistAlert").OnClientEvent:Connect(onPoltergeistAlert)
end

return VfxAudioController
