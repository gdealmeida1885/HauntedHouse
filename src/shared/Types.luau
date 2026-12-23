--!strict

-- Shared Luau types used across Server and Client.

export type MatchPhase = "Lobby" | "Generating" | "Intro" | "Playing" | "RoundOver"
export type PlayerRole = "None" | "Human" | "Poltergeist"
export type PlayerState = "Lobby" | "Active" | "Fainted" | "Eliminated"
export type PoltergeistState = "Ethereal" | "Exposed" | "Stunned"
export type MinigameType = "BreakerBox" | "GhostRadio" | "PortraitGear"
export type TrapType = "HauntedTV" | "LightSurge" | "PossessedProp" | "SealedDoor" | "PowerOutage" | "OozeRug"
export type IsolationTier = "Group" | "Near" | "Isolated"
export type BeamTargetType = "None" | "Poltergeist" | "SealedDoor" | "Relic"
export type PoltergeistAlertReason = "MinigameFail" | "RelicUnderAttack" | "StationComplete"

export type TrapConfig = {
	Cost: number,
	Cooldown: number,
	Radius: number,
	BaseFear: number,
	Exposure: number,
	Duration: number,
	SlowWalkSpeed: number,
	SlowDuration: number,
}

export type GridPos = {
	x: number,
	z: number,
}

export type RoomNode = {
	Pos: GridPos,
	Depth: number,
	Theme: string,
	IsEntranceHall: boolean,
	IsRelicRoom: boolean,
}

export type DoorEdge = {
	A: GridPos,
	B: GridPos,
	IsRelicDoor: boolean,
}

export type StationAssignment = {
	Room: GridPos,
	MinigameType: MinigameType,
}

export type MansionLayout = {
	Seed: number,
	Rooms: { [string]: RoomNode },
	Doors: { DoorEdge },
	EntranceHall: GridPos,
	RelicRoom: GridPos,
	MaxDepth: number,
	Stations: { StationAssignment },
}

export type MansionBuildResult = {
	SpawnPoints: { Vector3 },
	PoltergeistSpawn: Vector3,
	RelicPosition: Vector3,
}

return {}
