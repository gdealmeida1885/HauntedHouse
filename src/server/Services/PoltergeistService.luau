--!strict

-- Poltergeist energy, temporary exposure, stun and post-stun immunity
-- (specs/Mechanics.md §4). Runs a 0.1s (10 Hz) Heartbeat loop during Playing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local RoleService = require(script.Parent.RoleService)
local MatchService = require(script.Parent.MatchService)

local ATTR = Constants.Attributes
local POLY = GameConfig.Poltergeist
local TICK = 0.1

local energy: { [Player]: number } = {}
local exposureUntil: { [Player]: number } = {}
local stunUntil: { [Player]: number } = {}
local immunityUntil: { [Player]: number } = {}

local function getState(player: Player): Types.PoltergeistState
	local value = player:GetAttribute(ATTR.PoltergeistState)
	if value == "Ethereal" or value == "Exposed" or value == "Stunned" then
		return value
	end
	return "Ethereal"
end

local function setEnergy(player: Player, value: number)
	energy[player] = math.clamp(value, 0, POLY.MaxEnergy)
	player:SetAttribute(ATTR.Energy, energy[player])
end

local function regenRate(state: Types.PoltergeistState): number
	if state == "Ethereal" then
		return POLY.EnergyRegenInvisible
	elseif state == "Exposed" then
		return POLY.EnergyRegenVisible
	end
	return 0
end

local function tick()
	if MatchService.GetPhase() ~= "Playing" then
		return
	end
	local now = os.clock()
	local dt = TICK
	local actMultiplier = if MatchService.GetAct() == 3 then POLY.ClimaxRegenMultiplier else 1.0

	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) ~= "Poltergeist" then
			continue
		end
		local state = getState(player)

		setEnergy(player, (energy[player] or POLY.StartingEnergy) + regenRate(state) * dt * actMultiplier)

		if state == "Exposed" then
			local left = (exposureUntil[player] or now) - now
			player:SetAttribute(ATTR.ExposureTimeLeft, math.max(0, left))
			if left <= 0 then
				exposureUntil[player] = nil
				player:SetAttribute(ATTR.ExposureTimeLeft, 0)
				RoleService.SetPoltergeistState(player, "Ethereal")
			end
		elseif state == "Stunned" then
			local left = (stunUntil[player] or now) - now
			if left <= 0 then
				stunUntil[player] = nil
				immunityUntil[player] = now + POLY.PostStunImmunitySeconds
				RoleService.SetPoltergeistState(player, "Ethereal")
			end
		end
	end
end

local PoltergeistService = {}

function PoltergeistService.Init()
	Players.PlayerRemoving:Connect(function(player)
		energy[player] = nil
		exposureUntil[player] = nil
		stunUntil[player] = nil
		immunityUntil[player] = nil
	end)
end

function PoltergeistService.Start()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= TICK then
			accumulator -= TICK
			tick()
		end
	end)
end

function PoltergeistService.TrySpendEnergy(player: Player, cost: number): boolean
	local current = energy[player] or POLY.StartingEnergy
	if current < cost then
		return false
	end
	energy[player] = current - cost
	player:SetAttribute(ATTR.Energy, energy[player])
	return true
end

-- Make the poltergeist visible for `duration` seconds (resets the timer if already
-- exposed). RoleService.SetPoltergeistState runs the Anti-Stuck routine internally.
function PoltergeistService.Expose(player: Player, duration: number)
	exposureUntil[player] = os.clock() + duration
	player:SetAttribute(ATTR.ExposureTimeLeft, duration)
	if getState(player) ~= "Exposed" then
		RoleService.SetPoltergeistState(player, "Exposed")
	end
end

function PoltergeistService.ApplyStun(player: Player): boolean
	local now = os.clock()
	if now < (immunityUntil[player] or 0) then
		return false
	end
	local state = getState(player)
	if state == "Stunned" or state ~= "Exposed" then
		return false
	end

	energy[player] = math.max(0, (energy[player] or POLY.StartingEnergy) - POLY.StunEnergyPenalty)
	player:SetAttribute(ATTR.Energy, energy[player])
	stunUntil[player] = now + POLY.StunDuration
	RoleService.SetPoltergeistState(player, "Stunned")
	return true
end

function PoltergeistService.ResetRound()
	for _, player in Players:GetPlayers() do
		energy[player] = nil
		exposureUntil[player] = nil
		stunUntil[player] = nil
		immunityUntil[player] = nil
		player:SetAttribute(ATTR.Energy, 0)
		player:SetAttribute(ATTR.ExposureTimeLeft, 0)
	end
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) == "Poltergeist" then
			energy[player] = POLY.StartingEnergy
			player:SetAttribute(ATTR.Energy, POLY.StartingEnergy)
		end
	end
end

return PoltergeistService
