--!strict

-- Single source of truth for CollisionGroups, CollectionService tags, instance
-- attributes and folder/instance names used across Server and Client.

local CollisionGroups = table.freeze({
	Human = "Human",
	PoltergeistEthereal = "PoltergeistEthereal",
	PoltergeistExposed = "PoltergeistExposed",
	ExternalBoundary = "ExternalBoundary",
	InternalWall = "InternalWall",
	Door = "Door",
	RelicSeal = "RelicSeal",
	RoomProp = "RoomProp",
})

local Tags = table.freeze({
	MansionRoom = "MansionRoom",
	TrapInstance = "TrapInstance",
	SealableDoor = "SealableDoor",
	RelicSealDoor = "RelicSealDoor",
	InvestigationStation = "InvestigationStation",
	CursedRelic = "CursedRelic",
})

local Attributes = table.freeze({
	-- ReplicatedStorage.MatchState
	Phase = "Phase",
	Act = "Act",
	TimeRemaining = "TimeRemaining",
	StationsCompleted = "StationsCompleted",
	StationsRequired = "StationsRequired",
	RelicIntegrity = "RelicIntegrity",
	RelicUnlocked = "RelicUnlocked",
	RelicPosition = "RelicPosition", -- set only once RelicUnlocked == true
	Winner = "Winner",
	Seed = "Seed",

	-- Player (server-managed)
	Role = "Role",
	PlayerState = "PlayerState",
	PoltergeistState = "PoltergeistState",
	Fear = "Fear", -- Human 0..100
	FaintCount = "FaintCount", -- Human 0,1,2
	PanicTimeLeft = "PanicTimeLeft", -- Human countdown while Fainted
	IsolationTier = "IsolationTier", -- Human "Group"|"Near"|"Isolated"
	RadarLevel = "RadarLevel", -- Human 0..3
	WeaponHeat = "WeaponHeat", -- Human 0..100
	WeaponOverheated = "WeaponOverheated", -- Human boolean
	Energy = "Energy", -- Poltergeist 0..100
	ExposureTimeLeft = "ExposureTimeLeft", -- Poltergeist seconds remaining exposed

	-- TrapInstance
	TrapId = "TrapId",
	TrapType = "TrapType",
	CooldownEnd = "CooldownEnd",
	ActiveUntil = "ActiveUntil",

	-- MansionRoom
	RoomId = "RoomId",
	GridX = "GridX",
	GridZ = "GridZ",
	Depth = "Depth",
	IsDark = "IsDark",

	-- SealableDoor
	DoorId = "DoorId",
	IsSealed = "IsSealed",
	SealEnd = "SealEnd",

	-- InvestigationStation
	StationId = "StationId",
	MinigameType = "MinigameType",
	Completed = "Completed",
	StationProgress = "StationProgress",

	-- CursedRelic
	Integrity = "Integrity",
	IsUnlocked = "IsUnlocked",

	-- TrapSlots (greybox markers, used by M3 TrapService)
	AllowedTypes = "AllowedTypes",
})

local Names = table.freeze({
	Remotes = "Remotes",
	MatchState = "MatchState",
	Lobby = "Lobby",
	CurrentMansion = "CurrentMansion",
	RoomTemplates = "RoomTemplates",
	Rooms = "Rooms",
	WallsAndDoors = "WallsAndDoors",
	Stations = "Stations",
	Traps = "Traps",
})

return table.freeze({
	CollisionGroups = CollisionGroups,
	Tags = Tags,
	Attributes = Attributes,
	Names = Names,
})
