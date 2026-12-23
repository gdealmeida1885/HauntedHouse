--!strict

-- Server-authoritative execution of the 6 MVP traps (specs/Mechanics.md §5) plus the
-- cooldown/expiry bookkeeping. Runs a 0.25s (4 Hz) Heartbeat loop during Playing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local MansionService = require(script.Parent.MansionService)
local FearService = require(script.Parent.FearService)
local PoltergeistService = require(script.Parent.PoltergeistService)
local MatchService = require(script.Parent.MatchService)

local ATTR = Constants.Attributes
local TAGS = Constants.Tags
-- Frozen config is sealed/readonly to the type checker; widen to an indexable map.
local TRAPS: { [string]: Types.TrapConfig } = GameConfig.Traps :: any
local TICK = 0.25

-- OozeRug slow expiry + per-activation "first contact" fear tracking.
local slowUntil: { [Player]: number } = {}
local oozeContacts: { [string]: { [number]: boolean } } = {}

local trapTriggered: RemoteEvent
local activateTrap: RemoteEvent

local function getPlayerPosition(player: Player): Vector3?
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	return nil
end

local function setWalkSpeed(player: Player, speed: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = speed
	end
end

local function getTrapPosition(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	end
	if instance:IsA("Model") and instance.PrimaryPart then
		return instance.PrimaryPart.Position
	end
	return nil
end

-- Resolve a trapId against a TrapInstance (TrapId) or a SealableDoor (DoorId).
local function resolveTrap(trapId: string): (Instance?, string?)
	for _, instance in CollectionService:GetTagged(TAGS.TrapInstance) do
		if instance:GetAttribute(ATTR.TrapId) == trapId then
			local trapType = instance:GetAttribute(ATTR.TrapType)
			if typeof(trapType) == "string" and TRAPS[trapType] then
				return instance, trapType
			end
		end
	end
	for _, door in CollectionService:GetTagged(TAGS.SealableDoor) do
		if door:GetAttribute(ATTR.DoorId) == trapId then
			return door, "SealedDoor"
		end
	end
	return nil, nil
end

local function applyFearInRadius(baseFear: number, position: Vector3, radius: number)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) ~= "Human" or player:GetAttribute(ATTR.PlayerState) ~= "Active" then
			continue
		end
		local pos = getPlayerPosition(player)
		if pos and (pos - position).Magnitude <= radius then
			FearService.ApplyScare(player, baseFear)
		end
	end
end

local function applyFearInRoom(baseFear: number, roomId: string)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) ~= "Human" or player:GetAttribute(ATTR.PlayerState) ~= "Active" then
			continue
		end
		local pos = getPlayerPosition(player)
		if pos then
			local room = MansionService.GetRoomAtPosition(pos)
			if room and room:GetAttribute(ATTR.RoomId) == roomId then
				FearService.ApplyScare(player, baseFear)
			end
		end
	end
end

local function executeTrap(player: Player, instance: Instance, trapType: string, config: Types.TrapConfig, trapId: string)
	local now = workspace:GetServerTimeNow() -- replicated timestamps need the shared server epoch
	instance:SetAttribute(ATTR.CooldownEnd, now + config.Cooldown)
	local position = getTrapPosition(instance) or Vector3.zero

	local roomIdAttr = instance:GetAttribute(ATTR.RoomId)
	local roomId = if typeof(roomIdAttr) == "string" then roomIdAttr else ""
	if roomId == "" then
		local room = MansionService.GetRoomAtPosition(position)
		if room then
			local rid = room:GetAttribute(ATTR.RoomId)
			if typeof(rid) == "string" then
				roomId = rid
			end
		end
	end

	if trapType == "SealedDoor" then
		instance:SetAttribute(ATTR.IsSealed, true)
		instance:SetAttribute(ATTR.SealEnd, now + config.Duration)
		local door = instance :: BasePart
		door.CanCollide = true
		door.CanQuery = true -- weapon raycasts must hit the sealed door to break it
		door.Transparency = 0.25
		applyFearInRadius(config.BaseFear, position, config.Radius)
	elseif trapType == "PowerOutage" then
		instance:SetAttribute(ATTR.ActiveUntil, now + config.Duration)
		local room = MansionService.GetRoomById(roomId)
		if room then
			room:SetAttribute(ATTR.IsDark, true)
		end
		applyFearInRoom(config.BaseFear, roomId)
	elseif trapType == "OozeRug" then
		instance:SetAttribute(ATTR.ActiveUntil, now + config.Duration)
		oozeContacts[trapId] = {}
	else
		-- Scare traps: HauntedTV / LightSurge / PossessedProp.
		applyFearInRadius(config.BaseFear, position, config.Radius)
	end

	trapTriggered:FireAllClients({ trapId = trapId, trapType = trapType, roomId = roomId, position = position })
	PoltergeistService.Expose(player, config.Exposure)
end

local function onActivateTrap(player: Player, payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local trapId = (payload :: { trapId: unknown }).trapId
	if typeof(trapId) ~= "string" then
		return
	end

	if MatchService.GetPhase() ~= "Playing" then
		return
	end
	if player:GetAttribute(ATTR.Role) ~= "Poltergeist" then
		return
	end
	if player:GetAttribute(ATTR.PoltergeistState) == "Stunned" then
		return
	end

	local instance, trapType = resolveTrap(trapId)
	if not instance or not trapType then
		return
	end
	local config = TRAPS[trapType]
	if not config then
		return
	end

	local cooldownEnd = instance:GetAttribute(ATTR.CooldownEnd)
	if typeof(cooldownEnd) == "number" and workspace:GetServerTimeNow() < cooldownEnd then
		return
	end

	local polPos = getPlayerPosition(player)
	local trapPos = getTrapPosition(instance)
	if not polPos or not trapPos then
		return
	end
	if (trapPos - polPos).Magnitude > GameConfig.Poltergeist.TrapActivationRange then
		return
	end

	if not PoltergeistService.TrySpendEnergy(player, config.Cost) then
		return
	end

	executeTrap(player, instance, trapType, config, trapId)
end

local function applyOoze(trap: Instance, now: number)
	local trapId = trap:GetAttribute(ATTR.TrapId)
	local position = getTrapPosition(trap)
	if typeof(trapId) ~= "string" or not position then
		return
	end
	local config = TRAPS.OozeRug

	local contacts = oozeContacts[trapId]
	if not contacts then
		contacts = {}
		oozeContacts[trapId] = contacts
	end

	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) ~= "Human" or player:GetAttribute(ATTR.PlayerState) ~= "Active" then
			continue
		end
		local pos = getPlayerPosition(player)
		if pos and (pos - position).Magnitude <= config.Radius then
			if not contacts[player.UserId] then
				contacts[player.UserId] = true
				FearService.ApplyScare(player, config.BaseFear)
			end
			setWalkSpeed(player, config.SlowWalkSpeed)
			slowUntil[player] = now + config.SlowDuration
		end
	end
end

local function tick()
	if MatchService.GetPhase() ~= "Playing" then
		return
	end
	local now = workspace:GetServerTimeNow() -- replicated attribute timestamps (shared epoch)
	local nowOs = os.clock() -- internal slow-expiry clock

	-- Expire SealedDoor seals.
	for _, door in CollectionService:GetTagged(TAGS.SealableDoor) do
		if door:GetAttribute(ATTR.IsSealed) == true then
			local sealEnd = door:GetAttribute(ATTR.SealEnd)
			if typeof(sealEnd) == "number" and now >= sealEnd then
				door:SetAttribute(ATTR.IsSealed, false)
				door:SetAttribute(ATTR.SealEnd, 0)
				local part = door :: BasePart
				part.CanCollide = false
				part.CanQuery = false
				part.Transparency = 0.8
			end
		end
	end

	-- Expire PowerOutage / run OozeRug.
	for _, trap in CollectionService:GetTagged(TAGS.TrapInstance) do
		local trapType = trap:GetAttribute(ATTR.TrapType)
		if trapType == "PowerOutage" then
			local activeUntil = trap:GetAttribute(ATTR.ActiveUntil)
			if typeof(activeUntil) == "number" and activeUntil > 0 and now >= activeUntil then
				local roomId = trap:GetAttribute(ATTR.RoomId)
				local room = typeof(roomId) == "string" and MansionService.GetRoomById(roomId) or nil
				if room then
					room:SetAttribute(ATTR.IsDark, false)
				end
				trap:SetAttribute(ATTR.ActiveUntil, 0)
			end
		elseif trapType == "OozeRug" then
			local activeUntil = trap:GetAttribute(ATTR.ActiveUntil)
			if typeof(activeUntil) == "number" and activeUntil > now then
				applyOoze(trap, nowOs)
			end
		end
	end

	-- Restore WalkSpeed when the OozeRug slow expires (Fainted stays 0).
	for _, player in Players:GetPlayers() do
		local slowExpiry = slowUntil[player]
		if slowExpiry and nowOs >= slowExpiry then
			slowUntil[player] = nil
			if player:GetAttribute(ATTR.PlayerState) == "Active" then
				setWalkSpeed(player, GameConfig.Human.WalkSpeed)
			end
		end
	end
end

local TrapService = {}

function TrapService.Init()
	trapTriggered = Remotes.Get("TrapTriggered")
	activateTrap = Remotes.Get("ActivateTrap")
	activateTrap.OnServerEvent:Connect(onActivateTrap)
	Players.PlayerRemoving:Connect(function(player)
		slowUntil[player] = nil
	end)
end

function TrapService.Start()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= TICK then
			accumulator -= TICK
			tick()
		end
	end)
end

-- Forced seal removal by the Human weapon (specs/Mechanics.md §3.2).
function TrapService.BreakDoorSeal(door: BasePart)
	door:SetAttribute(ATTR.IsSealed, false)
	door:SetAttribute(ATTR.SealEnd, 0)
	door.CanCollide = false
	door.CanQuery = false
	door.Transparency = 0.8
end

function TrapService.ResetRound()
	slowUntil = {}
	oozeContacts = {}
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) == "Human" and player:GetAttribute(ATTR.PlayerState) == "Active" then
			setWalkSpeed(player, GameConfig.Human.WalkSpeed)
		end
	end
end

return TrapService
