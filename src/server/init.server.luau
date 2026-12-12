--!strict

-- Entry point for server-side game logic (runs in ServerScriptService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

print(string.format("[%s Server] Booted successfully (v%s)", GameConfig.GameName, GameConfig.Version))
