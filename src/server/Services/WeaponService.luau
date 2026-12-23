--!strict

-- Server-authoritative Non-Lethal Weapon: heat/overheat, raycast, Poltergeist stun
-- charge, SealedDoor break and Cursed Relic damage (specs/Mechanics.md §3.2, §7).
-- Runs a 0.1s (10 Hz) loop.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local PoltergeistService = require(script.Parent.PoltergeistService)
local TrapService = require(script.Parent.TrapService)
local MatchService = require(script.Parent.MatchService)

local ATTR = Constants.Attributes
local TAGS = Constants.Tags
local HUMAN = GameConfig.Human
local TICK = 0.1
local STUN_CHARGE_DECAY = 0.5 -- per second when no beam is on target

local firing: { [Player]: { aimDirection: Vector3 } } = {}
local weaponHeat: { [Player]: number } = {}
local overheatUntil: { [Player]: number } = {}
local stunCharge = 0
local doorBreak: { [BasePart]: number } = {}
local relicIntegrity = GameConfig.Relic.MaxIntegrity
local lastRelicAlertTime = 0
local lastRelicThreshold = GameConfig.Relic.MaxIntegrity

local weaponFireState: RemoteEvent
local beamVisualUpdate: RemoteEvent
local poltergeistAlert: RemoteEvent

-- Pure: Relic damage per second for N simultaneous attackers (capped at the last rate).
local function relicDamageRate(attackers: number): number
	local rates = GameConfig.Relic.DamageRateByAttackers
	return rates[math.min(attackers, #rates)]
end

-- Brief ectoplasmic sparks on the Relic (replicates to everyone).
local function pulseRelic(relic: BasePart)
	local sparkles = Instance.new("Sparkles")
	sparkles.SparkleColor = Color3.fromRGB(140, 255, 160)
	sparkles.Parent = relic
	task.delay(1, function()
		sparkles:Destroy()
	end)
end

local function damageRelic(relic: BasePart, attackers: number, now: number, dt: number, poltergeist: Player?)
	relicIntegrity = math.max(0, relicIntegrity - relicDamageRate(attackers) * dt)
	relic:SetAttribute(ATTR.Integrity, relicIntegrity)
	MatchService.OnRelicDamaged(relicIntegrity)

	if poltergeist and now - lastRelicAlertTime >= GameConfig.Relic.AlertThrottleSeconds then
		lastRelicAlertTime = now
		poltergeistAlert:FireClient(poltergeist, { position = relic.Position, reason = "RelicUnderAttack" })
	end
	while lastRelicThreshold > 25 and relicIntegrity <= lastRelicThreshold - 25 do
		lastRelicThreshold -= 25 -- 75, 50, 25 milestones
		pulseRelic(relic)
	end
	if relicIntegrity <= 0 then
		-- shortcut: greybox "explosion" just hides the Relic, upgrade to a smoke VFX with real assets.
		relic.Transparency = 1
		relic.CanCollide = false
		relic.CanQuery = false
	end
end

local function getBeamOrigin(character: Model?): Vector3?
	local head = character and character:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head.Position
	end
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position
	end
	return nil
end

local function findPoltergeist(): Player?
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) == "Poltergeist" then
			return player
		end
	end
	return nil
end

local function fireBeam(shooter: Player, active: boolean, hitPosition: Vector3?, targetType: Types.BeamTargetType)
	beamVisualUpdate:FireAllClients({
		shooterUserId = shooter.UserId,
		active = active,
		hitPosition = hitPosition,
		targetType = targetType,
	})
end

local function onWeaponFireState(player: Player, payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local isFiring = (payload :: { isFiring: unknown }).isFiring
	local aimDirection = (payload :: { aimDirection: unknown }).aimDirection
	if typeof(isFiring) ~= "boolean" or typeof(aimDirection) ~= "Vector3" then
		return
	end
	local mag = aimDirection.Magnitude
	if mag ~= mag or mag <= 0 or mag == math.huge then
		return -- NaN / zero / infinite direction
	end

	if MatchService.GetPhase() ~= "Playing" then
		return
	end
	if player:GetAttribute(ATTR.Role) ~= "Human" or player:GetAttribute(ATTR.PlayerState) ~= "Active" then
		return
	end

	if isFiring then
		firing[player] = { aimDirection = aimDirection.Unit }
	else
		firing[player] = nil
		fireBeam(player, false, nil, "None")
	end
end

local function updateHeat(player: Player, now: number, dt: number)
	local overUntil = overheatUntil[player]
	if overUntil then
		if now >= overUntil then
			overheatUntil[player] = nil
			weaponHeat[player] = 0
			player:SetAttribute(ATTR.WeaponHeat, 0)
			player:SetAttribute(ATTR.WeaponOverheated, false)
			fireBeam(player, false, nil, "None")
		end
		return
	end

	local heat = weaponHeat[player] or 0
	if firing[player] then
		heat = math.min(100, heat + 25 * dt)
		if heat >= 100 then
			overheatUntil[player] = now + HUMAN.WeaponOverheatCooldown
			player:SetAttribute(ATTR.WeaponOverheated, true)
			fireBeam(player, false, nil, "None")
		end
	else
		heat = math.max(0, heat - 35 * dt)
	end
	weaponHeat[player] = heat
	player:SetAttribute(ATTR.WeaponHeat, heat)
end

local function buildExcludeList(poltergeist: Player?): { Instance }
	local list: { Instance } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character then
			-- Only the Exposed poltergeist is hittable; every other character is ignored.
			local isExposedPoltergeist = player == poltergeist and player:GetAttribute(ATTR.PoltergeistState) == "Exposed"
			if not isExposedPoltergeist then
				table.insert(list, character)
			end
		end
	end
	return list
end

local function tick()
	if MatchService.GetPhase() ~= "Playing" then
		return
	end
	local now = os.clock()
	local dt = TICK
	local poltergeist = findPoltergeist()

	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) ~= "Human" then
			continue
		end
		if player:GetAttribute(ATTR.PlayerState) ~= "Active" then
			-- Fainted/eliminated while holding fire: drop the beam + firing state.
			if firing[player] then
				firing[player] = nil
				fireBeam(player, false, nil, "None")
			end
			continue
		end
		updateHeat(player, now, dt)
	end

	local excludeList = buildExcludeList(poltergeist)
	local hitPoltergeistThisTick = false
	local relicAttackers = 0
	local relicHit: BasePart? = nil

	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) ~= "Human" or player:GetAttribute(ATTR.PlayerState) ~= "Active" then
			continue
		end
		local aim = firing[player]
		if not aim or overheatUntil[player] ~= nil then
			continue
		end

		local origin = getBeamOrigin(player.Character)
		if not origin then
			continue
		end

		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = excludeList
		local result = workspace:Raycast(origin, aim.aimDirection * HUMAN.WeaponRange, rayParams)

		local hitPosition = if result then result.Position else (origin + aim.aimDirection * HUMAN.WeaponRange)
		local targetType: Types.BeamTargetType = "None"

		if result and result.Instance then
			if poltergeist and poltergeist.Character and result.Instance:IsDescendantOf(poltergeist.Character) then
				targetType = "Poltergeist"
				hitPoltergeistThisTick = true
				stunCharge += 0.1
			elseif result.Instance:IsA("BasePart")
				and CollectionService:HasTag(result.Instance, TAGS.SealableDoor)
				and result.Instance:GetAttribute(ATTR.IsSealed) == true
			then
				targetType = "SealedDoor"
				local door = result.Instance :: BasePart
				doorBreak[door] = (doorBreak[door] or 0) + 0.1
				if doorBreak[door] >= HUMAN.WeaponDoorBreakSeconds then
					doorBreak[door] = nil
					TrapService.BreakDoorSeal(door)
				end
			elseif result.Instance:IsA("BasePart")
				and CollectionService:HasTag(result.Instance, TAGS.CursedRelic)
				and result.Instance:GetAttribute(ATTR.IsUnlocked) == true
				and (hitPosition - origin).Magnitude <= GameConfig.Relic.DamageRange
			then
				targetType = "Relic"
				relicAttackers += 1
				relicHit = result.Instance :: BasePart
			end
		end

		fireBeam(player, true, hitPosition, targetType)
	end

	-- Drop break progress on doors no longer sealed (natural expiry or break).
	for door in doorBreak do
		if door.Parent == nil or door:GetAttribute(ATTR.IsSealed) ~= true then
			doorBreak[door] = nil
		end
	end

	if relicHit and relicIntegrity > 0 then
		damageRelic(relicHit, relicAttackers, now, dt, poltergeist)
	end

	if not hitPoltergeistThisTick then
		stunCharge = math.max(0, stunCharge - STUN_CHARGE_DECAY * dt)
	end
	if stunCharge >= HUMAN.WeaponStunChargeRequired and poltergeist then
		PoltergeistService.ApplyStun(poltergeist)
		stunCharge = 0
	end
end

local WeaponService = {}

function WeaponService.Init()
	weaponFireState = Remotes.Get("WeaponFireState")
	beamVisualUpdate = Remotes.Get("BeamVisualUpdate")
	poltergeistAlert = Remotes.Get("PoltergeistAlert")
	weaponFireState.OnServerEvent:Connect(onWeaponFireState)
	Players.PlayerRemoving:Connect(function(player)
		if firing[player] then
			fireBeam(player, false, nil, "None")
		end
		firing[player] = nil
		weaponHeat[player] = nil
		overheatUntil[player] = nil
	end)
end

function WeaponService.Start()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= TICK then
			accumulator -= TICK
			tick()
		end
	end)
end

function WeaponService.ResetRound()
	for player in firing do
		fireBeam(player, false, nil, "None")
	end
	firing = {}
	weaponHeat = {}
	overheatUntil = {}
	stunCharge = 0
	doorBreak = {}
	relicIntegrity = GameConfig.Relic.MaxIntegrity
	lastRelicAlertTime = 0
	lastRelicThreshold = GameConfig.Relic.MaxIntegrity
	for _, player in Players:GetPlayers() do
		player:SetAttribute(ATTR.WeaponHeat, 0)
		player:SetAttribute(ATTR.WeaponOverheated, false)
	end
end

-- DevMode-only assert self-check of the Relic damage rate table.
function WeaponService.RunSelfCheck()
	if not GameConfig.DevMode.Enabled then
		return
	end
	local ok, err = pcall(function()
		assert(relicDamageRate(1) == 5.5, "1 attacker")
		assert(relicDamageRate(2) == 10.0, "2 attackers")
		assert(relicDamageRate(3) == 14.5, "3 attackers")
		assert(relicDamageRate(4) == 14.5, "4 attackers capped")
	end)
	if ok then
		print("[WeaponService] Relic self-check passed.")
	else
		warn("[WeaponService] Relic self-check FAILED: " .. tostring(err))
	end
end

return WeaponService
