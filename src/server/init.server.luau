--!strict

-- Server bootstrapper (runs in ServerScriptService). Registers PhysicsService
-- collision groups + matrix, creates Remotes, then boots Services in a deterministic
-- Init() -> Start() order.

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Constants = require(Shared:WaitForChild("Constants"))
local Remotes = require(Shared:WaitForChild("Remotes"))

-- Rojo's init convention: this Script IS the "Server" instance, with Services as a child.
local Services = script:WaitForChild("Services")
local MansionService = require(Services:WaitForChild("MansionService"))
local RoleService = require(Services:WaitForChild("RoleService"))
local FearService = require(Services:WaitForChild("FearService"))
local PoltergeistService = require(Services:WaitForChild("PoltergeistService"))
local TrapService = require(Services:WaitForChild("TrapService"))
local WeaponService = require(Services:WaitForChild("WeaponService"))
local MatchService = require(Services:WaitForChild("MatchService"))
local MinigameService = require(Services:WaitForChild("MinigameService"))

-- Collision groups + matrix (specs/MansionGeneration.md §6).
local function setupCollisionGroups()
	local CG = Constants.CollisionGroups
	local groups = {
		CG.Human,
		CG.PoltergeistEthereal,
		CG.PoltergeistExposed,
		CG.ExternalBoundary,
		CG.InternalWall,
		CG.Door,
		CG.RelicSeal,
		CG.RoomProp,
	}
	for _, group in groups do
		if not PhysicsService:IsCollisionGroupRegistered(group) then
			PhysicsService:RegisterCollisionGroup(group)
		end
	end

	-- Only the "pass through" pairs are disabled; every other pair collides by default.
	local function noCollide(a: string, b: string)
		PhysicsService:CollisionGroupSetCollidable(a, b, false)
	end

	noCollide(CG.Human, CG.Human) -- humans don't block each other in doorways
	noCollide(CG.Human, CG.PoltergeistEthereal) -- ethereal passes through humans
	noCollide(CG.Human, CG.PoltergeistExposed) -- ghost never collides with humans (§6)
	noCollide(CG.PoltergeistEthereal, CG.InternalWall)
	noCollide(CG.PoltergeistEthereal, CG.Door)
	noCollide(CG.PoltergeistEthereal, CG.RelicSeal)
	noCollide(CG.PoltergeistEthereal, CG.RoomProp)
end

setupCollisionGroups()
Remotes.InitServer()

local services = { MansionService, RoleService, FearService, PoltergeistService, TrapService, WeaponService, MinigameService, MatchService }
for _, service in services do
	service.Init()
end

-- MatchService owns the round lifecycle but must not require the M3 services (they
-- require MatchService for GetPhase/OnHumanStateChanged), so reset is wired here.
MatchService.RegisterRoundReset(function()
	FearService.ResetRound()
	PoltergeistService.ResetRound()
	TrapService.ResetRound()
	WeaponService.ResetRound()
	MinigameService.ResetRound()
end)

-- DevMode-only assert self-checks.
MansionService.RunSelfCheck() -- layout generator (20 seeds)
FearService.RunSelfCheck() -- fear formula + radar tiers
MinigameService.RunSelfCheck() -- station step/progress rules
WeaponService.RunSelfCheck() -- relic damage rates

for _, service in services do
	service.Start()
end

print(string.format("[%s Server] Booted successfully (v%s)", GameConfig.GameName, GameConfig.Version))
