--!strict

-- Fear, isolation, calm recovery, fainting, cooperative rescue and elimination
-- (specs/Mechanics.md §2). Runs a 0.25s (4 Hz) Heartbeat loop during Playing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local MansionService = require(script.Parent.MansionService)
local RoleService = require(script.Parent.RoleService)
local MatchService = require(script.Parent.MatchService)

local ATTR = Constants.Attributes
local FEAR = GameConfig.Fear
local FEAR_TICK = 0.25

-- Per-player runtime state (cleared on ResetRound / PlayerRemoving).
local scareTimestamps: { [Player]: number } = {}
local faintPrompts: { [Player]: ProximityPrompt } = {}
local reviveImmunityUntil: { [Player]: number } = {}

local roundAnnouncement: RemoteEvent
local humanScared: RemoteEvent

-- Pure helpers (asserted by SelfCheck).

local function isolationMultiplier(tier: Types.IsolationTier): number
	if tier == "Group" then
		return FEAR.GroupMultiplier
	elseif tier == "Near" then
		return FEAR.NearMultiplier
	end
	return FEAR.IsolatedMultiplier
end

local function computeIsolationTier(distance: number): Types.IsolationTier
	if distance <= FEAR.GroupRadius then
		return "Group"
	elseif distance <= FEAR.NearRadius then
		return "Near"
	end
	return "Isolated"
end

local function computeFearDelta(baseFear: number, tier: Types.IsolationTier, isDark: boolean): number
	return baseFear * isolationMultiplier(tier) * (if isDark then FEAR.DarknessMultiplier else 1.0)
end

local function computeRadarLevel(distance: number): number
	if distance <= GameConfig.Human.RadarCloseRange then
		return 3
	elseif distance <= GameConfig.Human.RadarMidRange then
		return 2
	elseif distance <= GameConfig.Human.RadarFarRange then
		return 1
	end
	return 0
end

-- Small instance/attribute helpers.

local function getNumber(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function getFear(player: Player): number
	return getNumber(player, ATTR.Fear, 0)
end

local function setFear(player: Player, value: number)
	player:SetAttribute(ATTR.Fear, math.clamp(value, 0, FEAR.MaxFear))
end

local function getIsolationTier(player: Player): Types.IsolationTier
	local value = player:GetAttribute(ATTR.IsolationTier)
	if value == "Group" or value == "Near" or value == "Isolated" then
		return value
	end
	return "Near"
end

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

local function broadcast(kind: string, text: string)
	roundAnnouncement:FireAllClients({ kind = kind, text = text })
end

local function findPoltergeist(): (Player?, Vector3?)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) == "Poltergeist" then
			local pos = getPlayerPosition(player)
			if pos then
				return player, pos
			end
		end
	end
	return nil, nil
end

-- Distance to the nearest other Active human (nil if there is none).
local function nearestAllyDistance(player: Player, pos: Vector3): number?
	local minDist: number? = nil
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute(ATTR.Role) == "Human" and other:GetAttribute(ATTR.PlayerState) == "Active" then
			local otherPos = getPlayerPosition(other)
			if otherPos then
				local d = (otherPos - pos).Magnitude
				if minDist == nil or d < minDist then
					minDist = d
				end
			end
		end
	end
	return minDist
end

local function removeRescuePrompt(player: Player)
	local prompt = faintPrompts[player]
	if prompt then
		faintPrompts[player] = nil
		prompt:Destroy()
	end
end

local function onRescue(rescuer: Player, target: Player)
	if MatchService.GetPhase() ~= "Playing" then
		return
	end
	-- rescuer arrives from ProximityPrompt.Triggered; re-validate server-side.
	if rescuer == target then
		return
	end
	if rescuer:GetAttribute(ATTR.Role) ~= "Human" or rescuer:GetAttribute(ATTR.PlayerState) ~= "Active" then
		return
	end
	if target:GetAttribute(ATTR.PlayerState) ~= "Fainted" then
		return
	end

	removeRescuePrompt(target)
	target:SetAttribute(ATTR.PlayerState, "Active")
	target:SetAttribute(ATTR.Fear, FEAR.ReviveFearLevel)
	target:SetAttribute(ATTR.PanicTimeLeft, 0)
	reviveImmunityUntil[target] = os.clock() + FEAR.ReviveImmunitySeconds
	setWalkSpeed(target, GameConfig.Human.WalkSpeed)
	broadcast("Revive", target.Name .. " was revived!")
end

local function attachRescuePrompt(player: Player)
	removeRescuePrompt(player)
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		-- Character not ready yet; retry while still fainted.
		task.delay(0.5, function()
			if player:GetAttribute(ATTR.PlayerState) == "Fainted" then
				attachRescuePrompt(player)
			end
		end)
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Acalmar"
	prompt.ObjectText = player.Name
	prompt.HoldDuration = FEAR.ReviveDuration
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = hrp
	faintPrompts[player] = prompt
	prompt.Triggered:Connect(function(rescuer: Player)
		onRescue(rescuer, player)
	end)
end

local function eliminate(player: Player)
	removeRescuePrompt(player)
	player:SetAttribute(ATTR.PlayerState, "Eliminated")
	player:SetAttribute(ATTR.PanicTimeLeft, 0)
	setWalkSpeed(player, 0)
	RoleService.TeleportToLobby(player) -- park out of play without touching Role/PlayerState
	broadcast("Eliminated", player.Name .. " fled the mansion in terror!")
	MatchService.OnHumanStateChanged()
end

local function faint(player: Player)
	local faintCount = getNumber(player, ATTR.FaintCount, 0) + 1
	player:SetAttribute(ATTR.FaintCount, faintCount)

	if faintCount < FEAR.MaxFaintsBeforeElimination then
		-- 1st faint: incapacitated and rescuable.
		player:SetAttribute(ATTR.PlayerState, "Fainted")
		player:SetAttribute(ATTR.PanicTimeLeft, FEAR.FaintedPanicTimer)
		setWalkSpeed(player, 0)
		attachRescuePrompt(player)
		broadcast("Faint", player.Name .. " fainted — revive them!")
	else
		eliminate(player)
	end
	MatchService.OnHumanStateChanged()
end

local function tick()
	if MatchService.GetPhase() ~= "Playing" then
		return
	end
	local now = os.clock()
	local dt = FEAR_TICK

	local _, poltergeistPos = findPoltergeist()

	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) ~= "Human" then
			continue
		end
		local state = player:GetAttribute(ATTR.PlayerState)
		local pos = getPlayerPosition(player)
		if not pos then
			continue
		end

		if state == "Active" then
			-- Isolation tier from nearest other active human (Isolated when alone).
			local allyDist = nearestAllyDistance(player, pos)
			local tier: Types.IsolationTier = if allyDist then computeIsolationTier(allyDist) else "Isolated"
			player:SetAttribute(ATTR.IsolationTier, tier)

			-- Calm recovery: after 8s, only in Group AND lit.
			local lastScare = scareTimestamps[player]
			if lastScare and (now - lastScare) >= FEAR.CalmDelaySeconds and tier == "Group" and not MansionService.IsPositionInDarkRoom(pos) then
				setFear(player, getFear(player) - FEAR.CalmDecayPerSecond * dt)
			end

			-- Radar level (never the Poltergeist's exact position).
			local level = if poltergeistPos then computeRadarLevel((poltergeistPos - pos).Magnitude) else 0
			player:SetAttribute(ATTR.RadarLevel, level)
		elseif state == "Fainted" then
			local panic = getNumber(player, ATTR.PanicTimeLeft, 0)
			panic = math.max(0, panic - dt)
			player:SetAttribute(ATTR.PanicTimeLeft, panic)
			if panic <= 0 then
				eliminate(player)
			end
		end
	end
end

local FearService = {}

function FearService.Init()
	roundAnnouncement = Remotes.Get("RoundAnnouncement")
	humanScared = Remotes.Get("HumanScared")
	Players.PlayerRemoving:Connect(function(player)
		removeRescuePrompt(player)
		scareTimestamps[player] = nil
		reviveImmunityUntil[player] = nil
	end)
end

function FearService.Start()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= FEAR_TICK then
			accumulator -= FEAR_TICK
			tick()
		end
	end)
end

function FearService.ApplyScare(player: Player, baseFear: number)
	if MatchService.GetPhase() ~= "Playing" then
		return
	end
	if player:GetAttribute(ATTR.Role) ~= "Human" or player:GetAttribute(ATTR.PlayerState) ~= "Active" then
		return
	end
	if os.clock() < (reviveImmunityUntil[player] or 0) then
		return
	end

	local pos = getPlayerPosition(player)
	if not pos then
		return
	end

	local tier = getIsolationTier(player)
	local isDark = MansionService.IsPositionInDarkRoom(pos)
	local delta = computeFearDelta(baseFear, tier, isDark)
	local oldFear = getFear(player)
	setFear(player, oldFear + delta)
	scareTimestamps[player] = os.clock()

	humanScared:FireAllClients({ targetUserId = player.UserId, fearDelta = delta, isIsolated = tier == "Isolated" })

	if getFear(player) >= FEAR.MaxFear then
		faint(player)
	end
end

function FearService.ResetRound()
	for _, player in Players:GetPlayers() do
		removeRescuePrompt(player)
		scareTimestamps[player] = nil
		reviveImmunityUntil[player] = nil
		player:SetAttribute(ATTR.Fear, 0)
		player:SetAttribute(ATTR.FaintCount, 0)
		player:SetAttribute(ATTR.PanicTimeLeft, 0)
		player:SetAttribute(ATTR.IsolationTier, "Group")
		player:SetAttribute(ATTR.RadarLevel, 0)
		if player:GetAttribute(ATTR.Role) == "Human" then
			setWalkSpeed(player, GameConfig.Human.WalkSpeed)
		end
	end
end

-- DevMode-only assert self-check of the fear formula + radar distance tiers.
function FearService.RunSelfCheck()
	if not GameConfig.DevMode.Enabled then
		return
	end
	local ok, err = pcall(function()
		assert(math.abs(computeFearDelta(25, "Group", false) - 15) < 0.001, "group light")
		assert(math.abs(computeFearDelta(25, "Near", false) - 25) < 0.001, "near light")
		assert(math.abs(computeFearDelta(25, "Isolated", false) - 37.5) < 0.001, "isolated light")
		assert(math.abs(computeFearDelta(25, "Group", true) - 18.75) < 0.001, "group dark")
		assert(math.abs(computeFearDelta(25, "Isolated", true) - 46.875) < 0.001, "isolated dark")

		assert(computeIsolationTier(18) == "Group", "tier group")
		assert(computeIsolationTier(19) == "Near", "tier near")
		assert(computeIsolationTier(40) == "Near", "tier near boundary")
		assert(computeIsolationTier(41) == "Isolated", "tier isolated")

		assert(computeRadarLevel(46) == 0, "radar far")
		assert(computeRadarLevel(45) == 1, "radar weak")
		assert(computeRadarLevel(26) == 1, "radar weak low")
		assert(computeRadarLevel(25) == 2, "radar mid")
		assert(computeRadarLevel(13) == 2, "radar mid low")
		assert(computeRadarLevel(12) == 3, "radar strong")
		assert(computeRadarLevel(0) == 3, "radar strong zero")
	end)
	if ok then
		print("[FearService] Self-check passed.")
	else
		warn("[FearService] Self-check FAILED: " .. tostring(err))
	end
end

return FearService
