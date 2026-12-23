--!strict

-- Per-player role setup: WalkSpeed, CollisionGroup (CharacterAdded + DescendantAdded),
-- Poltergeist visibility (Ethereal invisible / Exposed visible) and the Anti-Stuck
-- routine when leaving Ethereal. Also owns teleporting to mansion spawns and the Lobby.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local MansionService = require(script.Parent.MansionService)

local CG = Constants.CollisionGroups
local ATTR = Constants.Attributes
local NAMES = Constants.Names

local LOBBY_POSITION = Vector3.new(200, 0, 0) -- far from the 160x160 mansion footprint

local playerStates: { [Player]: { role: Types.PlayerRole, poltergeistState: Types.PoltergeistState } } = {}
local teleportTokens: { [Player]: number } = {}

local function getCollisionGroup(role: Types.PlayerRole, polState: Types.PoltergeistState): string
	if role == "Poltergeist" then
		if polState == "Ethereal" then
			return CG.PoltergeistEthereal
		end
		return CG.PoltergeistExposed
	end
	return CG.Human
end

local function getWalkSpeed(role: Types.PlayerRole, polState: Types.PoltergeistState): number
	if role == "Poltergeist" then
		if polState == "Ethereal" then
			return GameConfig.Poltergeist.InvisibleWalkSpeed
		end
		if polState == "Stunned" then
			return GameConfig.Poltergeist.StunnedWalkSpeed
		end
		return GameConfig.Poltergeist.VisibleWalkSpeed
	end
	return GameConfig.Human.WalkSpeed
end

local function getVisibility(role: Types.PlayerRole, polState: Types.PoltergeistState): number
	if role == "Poltergeist" and polState == "Ethereal" then
		return 1 -- invisible to everyone (radar interference only)
	end
	return 0
end

-- Apply current role/state (group, speed, visibility) to the character if present.
local function applyToCharacter(player: Player)
	local state = playerStates[player]
	if not state then
		return
	end
	local group = getCollisionGroup(state.role, state.poltergeistState)
	local speed = getWalkSpeed(state.role, state.poltergeistState)
	local visibility = getVisibility(state.role, state.poltergeistState)

	local character = player.Character
	if character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = speed
		end
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				part.CollisionGroup = group
				-- HumanoidRootPart stays invisible (its box would otherwise render).
				part.Transparency = if part.Name == "HumanoidRootPart" then 1 else visibility
			elseif part:IsA("Decal") then
				part.Transparency = visibility -- hide the Head face while Ethereal
			end
		end
	end
end

local function bindPlayer(player: Player)
	playerStates[player] = { role = "None", poltergeistState = "Ethereal" }
	player:SetAttribute(ATTR.Role, "None")
	player:SetAttribute(ATTR.PlayerState, "Lobby")
	player:SetAttribute(ATTR.PoltergeistState, "Ethereal")

	player.CharacterAdded:Connect(function(character)
		applyToCharacter(player)
		character.DescendantAdded:Connect(function(descendant)
			local state = playerStates[player]
			if not state then
				return
			end
			local visibility = getVisibility(state.role, state.poltergeistState)
			if descendant:IsA("BasePart") then
				descendant.CollisionGroup = getCollisionGroup(state.role, state.poltergeistState)
				descendant.Transparency = if descendant.Name == "HumanoidRootPart" then 1 else visibility
			elseif descendant:IsA("Decal") then
				descendant.Transparency = visibility
			end
		end)
	end)

	if player.Character then
		applyToCharacter(player)
	end
end

local function getLobbySpawn(): Vector3
	local lobby = workspace:FindFirstChild(NAMES.Lobby)
	if lobby then
		local spawn = lobby:FindFirstChildOfClass("SpawnLocation")
		if spawn then
			return spawn.Position
		end
		local part = lobby:FindFirstChildWhichIsA("BasePart")
		if part then
			return (part :: BasePart).Position + Vector3.new(0, 3, 0)
		end
	end

	-- Fallback Lobby platform away from the mansion.
	local model = Instance.new("Model")
	model.Name = NAMES.Lobby
	local platform = Instance.new("Part")
	platform.Name = "Platform"
	platform.Size = Vector3.new(40, 1, 40)
	platform.Position = LOBBY_POSITION
	platform.Anchored = true
	platform.Color = Color3.fromRGB(60, 60, 70)
	platform.Material = Enum.Material.SmoothPlastic
	platform.Parent = model
	model.Parent = workspace
	return LOBBY_POSITION + Vector3.new(0, 3, 0)
end

local RoleService = {}

function RoleService.Init()
	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end
	Players.PlayerAdded:Connect(bindPlayer)
	Players.PlayerRemoving:Connect(function(player)
		playerStates[player] = nil
		teleportTokens[player] = nil
	end)
end

function RoleService.Start() end

function RoleService.SetRole(player: Player, role: Types.PlayerRole)
	local state = playerStates[player] or { role = "None", poltergeistState = "Ethereal" }
	state.role = role
	if role == "Poltergeist" then
		state.poltergeistState = "Ethereal"
	end
	playerStates[player] = state
	player:SetAttribute(ATTR.Role, role)
	if role == "Poltergeist" then
		player:SetAttribute(ATTR.PoltergeistState, "Ethereal")
	end
	applyToCharacter(player)
end

function RoleService.SetPoltergeistState(player: Player, state: Types.PoltergeistState)
	local ps = playerStates[player]
	if not ps or ps.role ~= "Poltergeist" then
		return
	end
	ps.poltergeistState = state
	player:SetAttribute(ATTR.PoltergeistState, state)

	-- Anti-Stuck: leaving Ethereal may leave the poltergeist inside a wall/door/prop.
	if state ~= "Ethereal" then
		local character = player.Character
		if character then
			local hrp = character:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				local overlap = OverlapParams.new()
				overlap.FilterType = Enum.RaycastFilterType.Exclude
				overlap.FilterDescendantsInstances = { character }
				local stuck = false
				for _, part in workspace:GetPartsInPart(hrp, overlap) do
					local group = part.CollisionGroup
					if group == CG.InternalWall or group == CG.RelicSeal or (group == CG.Door and part.CanCollide) or group == CG.RoomProp then
						stuck = true
						break
					end
				end
				if stuck then
					local target = MansionService.FindNearestSafeCenter(hrp.Position)
					if target then
						character:PivotTo(CFrame.new(target))
					end
				end
			end
		end
	end

	applyToCharacter(player)
end

function RoleService.Teleport(player: Player, position: Vector3)
	teleportTokens[player] = (teleportTokens[player] or 0) + 1
	local token = teleportTokens[player]

	local function tryApply(): boolean
		if teleportTokens[player] ~= token then
			return true -- a newer teleport superseded this one; stop
		end
		local character = player.Character
		if character and character.PrimaryPart then
			character:PivotTo(CFrame.new(position))
			return true
		end
		return false
	end

	if tryApply() then
		return
	end

	-- Character not ready yet: wait non-blocking (never stalls boot / round start).
	task.spawn(function()
		local deadline = os.clock() + 5
		while os.clock() < deadline do
			task.wait(0.1)
			if tryApply() then
				return
			end
		end
	end)
end

function RoleService.SetupRound(roles: { [Player]: Types.PlayerRole }, buildResult: Types.MansionBuildResult)
	local humanIndex = 1
	for player, role in roles do
		RoleService.SetRole(player, role)
		player:SetAttribute(ATTR.PlayerState, "Active")
		if role == "Poltergeist" then
			RoleService.Teleport(player, buildResult.PoltergeistSpawn)
		else
			local pos = buildResult.SpawnPoints[humanIndex] or buildResult.SpawnPoints[1]
			if pos then
				RoleService.Teleport(player, pos)
			end
			humanIndex += 1
		end
	end
end

-- Teleport a player to the Lobby without touching Role/PlayerState (used to park
-- eliminated humans out of play while they spectate).
function RoleService.TeleportToLobby(player: Player)
	RoleService.Teleport(player, getLobbySpawn())
end

function RoleService.ResetToLobby(player: Player)
	local state = playerStates[player] or { role = "None", poltergeistState = "Ethereal" }
	state.role = "None"
	state.poltergeistState = "Ethereal"
	playerStates[player] = state
	player:SetAttribute(ATTR.Role, "None")
	player:SetAttribute(ATTR.PlayerState, "Lobby")
	player:SetAttribute(ATTR.PoltergeistState, "Ethereal")
	applyToCharacter(player)
	RoleService.Teleport(player, getLobbySpawn())
end

return RoleService
