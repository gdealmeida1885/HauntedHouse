--!strict

-- Shared configuration accessible by both Server and Client via ReplicatedStorage.Shared.
local GameConfig = {
	GameName = "HauntedHouse",
	Version = "0.1.0",
}

return table.freeze(GameConfig)
