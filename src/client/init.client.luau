--!strict

-- Entry point for client-side game logic (runs in StarterPlayerScripts).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local localPlayer = Players.LocalPlayer
print(
	string.format(
		"[%s Client] Ready for player '%s' (v%s)",
		GameConfig.GameName,
		localPlayer.Name,
		GameConfig.Version
	)
)
