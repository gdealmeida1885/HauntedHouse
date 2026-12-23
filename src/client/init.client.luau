--!strict

-- Entry point for client-side game logic (runs in StarterPlayerScripts).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("GameConfig"))

-- Wait for server-provided infrastructure before booting controllers.
ReplicatedStorage:WaitForChild("Remotes")
ReplicatedStorage:WaitForChild("MatchState")

-- Rojo's init convention: this LocalScript IS the "Client" instance, Controllers a child.
local Controllers = script:WaitForChild("Controllers")
local HudController = require(Controllers:WaitForChild("HudController"))
local RadarController = require(Controllers:WaitForChild("RadarController"))
local WeaponController = require(Controllers:WaitForChild("WeaponController"))
local PoltergeistController = require(Controllers:WaitForChild("PoltergeistController"))
local VfxAudioController = require(Controllers:WaitForChild("VfxAudioController"))
local SpectatorController = require(Controllers:WaitForChild("SpectatorController"))
local MinigameController = require(Controllers:WaitForChild("MinigameController"))

local controllers = {
	HudController,
	RadarController,
	WeaponController,
	PoltergeistController,
	VfxAudioController,
	SpectatorController,
	MinigameController,
}
for _, controller in controllers do
	controller.Init()
end
for _, controller in controllers do
	controller.Start()
end

local localPlayer = Players.LocalPlayer
print(
	string.format(
		"[%s Client] Ready for player '%s' (v%s)",
		GameConfig.GameName,
		localPlayer.Name,
		GameConfig.Version
	)
)
