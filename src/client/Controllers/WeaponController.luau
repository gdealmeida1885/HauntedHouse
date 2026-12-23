--!strict

-- Human Non-Lethal Weapon input + beam rendering (specs/Mechanics.md §3.2). Sends
-- WeaponFireState (immediately on start/stop, throttled ~10 Hz while firing) and
-- renders ghostbuster-style beams from the server's authoritative BeamVisualUpdate.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ATTR = Constants.Attributes
local SEND_INTERVAL = 0.1

local BEAM_COLOR = Color3.fromRGB(255, 170, 60)
local TARGET_COLORS: { [string]: Color3 } = {
	Poltergeist = Color3.fromRGB(90, 230, 255),
	SealedDoor = Color3.fromRGB(90, 230, 255),
	Relic = Color3.fromRGB(200, 120, 255),
}

local WeaponController = {}

local player: Player
local weaponFireState: RemoteEvent
local beamVisualUpdate: RemoteEvent
local mobileButton: TextButton

local isFiring = false
local sendAccumulator = 0
local beams: { [number]: Part } = {}

local function canFire(): boolean
	return player:GetAttribute(ATTR.Role) == "Human" and player:GetAttribute(ATTR.PlayerState) == "Active"
end

local function getAimDirection(): Vector3?
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return nil
	end
	local camera = workspace.CurrentCamera
	local ray = camera:ViewportPointToRay(camera.ViewportSize.X / 2, camera.ViewportSize.Y / 2)
	return ray.Direction
end

local function send(isFiringNow: boolean, aimDirection: Vector3?)
	weaponFireState:FireServer({ isFiring = isFiringNow, aimDirection = aimDirection or Vector3.new(0, 0, -1) })
end

local function startFiring()
	if not canFire() then
		return
	end
	isFiring = true
	send(true, getAimDirection())
end

local function stopFiring()
	isFiring = false
	send(false, nil)
end

local function updateMobileButton()
	local allowed = canFire()
	mobileButton.Visible = UserInputService.TouchEnabled and allowed
	if not allowed and isFiring then
		stopFiring()
	end
end

local function renderBeam(shooterUserId: number, active: boolean, hitPosition: Vector3?, targetType: string)
	if not active then
		local existing = beams[shooterUserId]
		if existing then
			existing:Destroy()
			beams[shooterUserId] = nil
		end
		return
	end
	if not hitPosition then
		return
	end

	local shooter = Players:GetPlayerByUserId(shooterUserId)
	local character = shooter and shooter.Character
	local head = character and character:FindFirstChild("Head")
	local origin: Vector3?
	if head and head:IsA("BasePart") then
		origin = head.Position
	elseif character and character.PrimaryPart then
		origin = character.PrimaryPart.Position
	end
	if not origin then
		return
	end

	local direction = hitPosition - origin
	local distance = direction.Magnitude
	if distance < 0.01 then
		return
	end

	local beam = beams[shooterUserId]
	if not beam then
		beam = Instance.new("Part")
		beam.Name = "Beam_" .. shooterUserId
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.Material = Enum.Material.Neon
		beam.Parent = workspace
		beams[shooterUserId] = beam
	end
	beam.Color = TARGET_COLORS[targetType] or BEAM_COLOR
	beam.Size = Vector3.new(0.2, 0.2, distance)
	beam.CFrame = CFrame.lookAt(origin + direction / 2, hitPosition)
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
		startFiring()
	end
end

local function onInputEnded(input: InputObject)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.ButtonR2 then
		stopFiring()
	end
end

function WeaponController.Init()
	player = Players.LocalPlayer
	weaponFireState = Remotes.Get("WeaponFireState")
	beamVisualUpdate = Remotes.Get("BeamVisualUpdate")

	-- On-screen mobile fire button.
	local screen = Instance.new("ScreenGui")
	screen.Name = "WeaponControls"
	screen.ResetOnSpawn = false
	screen.Parent = player:WaitForChild("PlayerGui")
	mobileButton = Instance.new("TextButton")
	mobileButton.Size = UDim2.fromOffset(96, 96)
	mobileButton.Position = UDim2.new(1, -120, 1, -120)
	mobileButton.BackgroundColor3 = Color3.fromRGB(255, 120, 60)
	mobileButton.BackgroundTransparency = 0.35
	mobileButton.TextColor3 = Color3.new(1, 1, 1)
	mobileButton.Font = Enum.Font.GothamBold
	mobileButton.TextSize = 18
	mobileButton.Text = "ATIRAR"
	mobileButton.Parent = screen
	mobileButton.MouseButton1Down:Connect(startFiring)
	mobileButton.MouseButton1Up:Connect(stopFiring)
	updateMobileButton()
end

function WeaponController.Start()
	player:GetAttributeChangedSignal(ATTR.Role):Connect(updateMobileButton)
	player:GetAttributeChangedSignal(ATTR.PlayerState):Connect(updateMobileButton)
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)

	RunService.Heartbeat:Connect(function(dt)
		if not isFiring then
			return
		end
		sendAccumulator += dt
		if sendAccumulator >= SEND_INTERVAL then
			sendAccumulator -= SEND_INTERVAL
			send(true, getAimDirection())
		end
	end)

	beamVisualUpdate.OnClientEvent:Connect(function(payload)
		if typeof(payload) ~= "table" then
			return
		end
		local shooterUserId = (payload :: { shooterUserId: unknown }).shooterUserId
		if typeof(shooterUserId) ~= "number" then
			return
		end
		local active = (payload :: { active: unknown }).active == true
		local hitPosition = (payload :: { hitPosition: unknown }).hitPosition
		local targetType = (payload :: { targetType: unknown }).targetType
		renderBeam(
			shooterUserId,
			active,
			if typeof(hitPosition) == "Vector3" then hitPosition else nil,
			if typeof(targetType) == "string" then targetType else "None"
		)
	end)

	Players.PlayerRemoving:Connect(function(left: Player)
		local beam = beams[left.UserId]
		if beam then
			beam:Destroy()
			beams[left.UserId] = nil
		end
	end)
end

return WeaponController
