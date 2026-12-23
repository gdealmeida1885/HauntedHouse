--!strict

-- Shared configuration accessible by both Server and Client via ReplicatedStorage.Shared.
-- All balance values are centralised here (specs/Mechanics.md, specs/MansionGeneration.md,
-- specs/Architecture.md) so they can be tuned during playtest without touching gameplay code.
local GameConfig = {
	GameName = "HauntedHouse",
	Version = "0.1.0",

	Match = table.freeze({
		MaxDurationSeconds = 300, -- 5 minutes
		RequiredStations = 3, -- minigames to unlock the Relic
		HumanCount = 3,
		PoltergeistCount = 1,
		LobbyCountdownSeconds = 10,
		IntroSeconds = 5,
		RoundOverSeconds = 8,
	}),

	-- specs/Mechanics.md §8
	Fear = table.freeze({
		MaxFear = 100,
		GroupRadius = 18, -- studs
		NearRadius = 40, -- studs
		GroupMultiplier = 0.6,
		NearMultiplier = 1.0,
		IsolatedMultiplier = 1.5,
		DarknessMultiplier = 1.25,
		CalmDelaySeconds = 8,
		CalmDecayPerSecond = 2,
		FaintedPanicTimer = 35, -- seconds until elimination if not rescued
		ReviveDuration = 3.5, -- seconds holding the interaction
		ReviveFearLevel = 40, -- fear after being revived
		ReviveImmunitySeconds = 3.0,
		MaxFaintsBeforeElimination = 2,
	}),

	-- specs/Mechanics.md §5 — the 6 MVP traps. Non-applicable fields are 0 so a
	-- single TrapConfig shape covers every trap (Radius=0 for room-wide PowerOutage).
	Traps = table.freeze({
		HauntedTV = table.freeze({ Cost = 25, Cooldown = 18, Radius = 18, BaseFear = 25, Exposure = 3.5, Duration = 0, SlowWalkSpeed = 0, SlowDuration = 0 }),
		LightSurge = table.freeze({ Cost = 30, Cooldown = 20, Radius = 24, BaseFear = 22, Exposure = 4.0, Duration = 0, SlowWalkSpeed = 0, SlowDuration = 0 }),
		PossessedProp = table.freeze({ Cost = 35, Cooldown = 22, Radius = 14, BaseFear = 35, Exposure = 4.5, Duration = 0, SlowWalkSpeed = 0, SlowDuration = 0 }),
		SealedDoor = table.freeze({ Cost = 20, Cooldown = 15, Radius = 12, BaseFear = 5, Exposure = 3.0, Duration = 8, SlowWalkSpeed = 0, SlowDuration = 0 }),
		PowerOutage = table.freeze({ Cost = 30, Cooldown = 25, Radius = 0, BaseFear = 8, Exposure = 3.5, Duration = 12, SlowWalkSpeed = 0, SlowDuration = 0 }),
		OozeRug = table.freeze({ Cost = 20, Cooldown = 16, Radius = 7, BaseFear = 5, Exposure = 3.0, Duration = 6, SlowWalkSpeed = 8.8, SlowDuration = 2.5 }),
	}),

	Mansion = table.freeze({
		CellSize = 32, -- studs per room
		WallHeight = 16, -- interior ceiling height
		WallThickness = 2,
		GridSize = 5, -- 5x5 grid
		TargetRooms = 10,
		MinRooms = 9,
		MaxRooms = 11,
		MinRelicDepth = 4, -- BFS depth from EntranceHall
		MaxSeedAttempts = 10,
		GrowingTreeNewestChance = 0.65,
		MaxExtraLoops = 2, -- Scooby-Doo chase loops
	}),

	Human = table.freeze({
		WalkSpeed = 16,
		WeaponRange = 28,
		WeaponMaxFireSeconds = 4.0,
		WeaponOverheatCooldown = 2.5,
		WeaponStunChargeRequired = 1.2,
		WeaponDoorBreakSeconds = 2.0,
		RadarFarRange = 45,
		RadarMidRange = 25,
		RadarCloseRange = 12,
	}),

	Poltergeist = table.freeze({
		InvisibleWalkSpeed = 19,
		VisibleWalkSpeed = 15,
		StunnedWalkSpeed = 4,
		MaxEnergy = 100,
		StartingEnergy = 60,
		EnergyRegenInvisible = 8,
		EnergyRegenVisible = 4,
		ClimaxRegenMultiplier = 1.25,
		TrapActivationRange = 35,
		StunDuration = 2.5,
		StunEnergyPenalty = 15,
		PostStunImmunitySeconds = 1.5,
	}),

	-- specs/Mechanics.md §7
	Relic = table.freeze({
		MaxIntegrity = 100,
		DamageRange = 24, -- studs
		DamageRateByAttackers = table.freeze({ 5.5, 10.0, 14.5 }), -- pts/s for 1, 2, 3 humans
		AlertThrottleSeconds = 2.0,
	}),

	-- specs/Mechanics.md §6, specs/Architecture.md §5
	Minigame = table.freeze({
		MaxInteractDistance = 12, -- studs
		MinStepInterval = 0.25, -- anti-cheat seconds between steps
		BreakerSteps = 3,
		RadioSteps = 4,
		RadioHoldSeconds = 3.5, -- total in-band time across the 4 steps
		PortraitSteps = 3,
	}),

	DevMode = table.freeze({
		Enabled = true, -- allows MinPlayers = 1 for Play Solo
		MinPlayers = 1,
		ForcedRole = nil, -- nil | "Human" | "Poltergeist"
	}),
}

return table.freeze(GameConfig)
