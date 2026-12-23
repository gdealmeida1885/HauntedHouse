--!strict

-- Single typed registry of RemoteEvents. The server creates them under
-- ReplicatedStorage.Remotes (InitServer); clients and services resolve them by name (Get).
-- Add future remote names here so the interface stays ready without dead handlers.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REMOTE_NAMES: { [string]: string } = {
	-- Server -> Client
	RoundAnnouncement = "RoundAnnouncement",
	TrapTriggered = "TrapTriggered",
	HumanScared = "HumanScared",
	BeamVisualUpdate = "BeamVisualUpdate",
	PoltergeistAlert = "PoltergeistAlert",
	MinigameOpened = "MinigameOpened",

	-- Client -> Server
	WeaponFireState = "WeaponFireState",
	ActivateTrap = "ActivateTrap",
	MinigameAction = "MinigameAction",
}

local Remotes = {}

-- Server: create the Remotes folder and every remote event.
function Remotes.InitServer()
	local folder = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	if not folder.Parent then
		folder.Name = "Remotes"
		folder.Parent = ReplicatedStorage
	end

	for _, name in REMOTE_NAMES do
		if not folder:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
	end
end

-- Resolve a remote by name (server or client).
function Remotes.Get(name: string): RemoteEvent
	local folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
