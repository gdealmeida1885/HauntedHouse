--!strict

-- Match state machine: Lobby -> Generating -> Intro -> Playing -> RoundOver -> Lobby
-- (specs/Architecture.md §3). Owns fair 3v1 role rotation, the 1 Hz round timer,
-- win conditions on disconnect/timeout, and ReplicatedStorage.MatchState attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local MansionService = require(script.Parent.MansionService)
local RoleService = require(script.Parent.RoleService)

local ATTR = Constants.Attributes
local NAMES = Constants.Names

local matchState: Folder
local roundAnnouncement: RemoteEvent

local currentPhase: Types.MatchPhase = "Lobby"
local currentAct = 1
local roundRoles: { [Player]: Types.PlayerRole } = {}
local roundContext: { winner: string?, reason: string } = { winner = nil, reason = "" }
local currentRelicPosition: Vector3? = nil
local poltergeistWeights: { [number]: number } = {}
local roundResetCallbacks: { () -> () } = {}

local rng = Random.new()

local function setState(name: string, value: string | number | boolean)
	matchState:SetAttribute(name, value)
end

local function setPhase(phase: Types.MatchPhase)
	currentPhase = phase
	setState(ATTR.Phase, phase)
end

local function setAct(act: number)
	currentAct = act
	setState(ATTR.Act, act)
end

local function fireRoundReset()
	for _, callback in roundResetCallbacks do
		callback()
	end
end

local function broadcast(kind: string, text: string)
	roundAnnouncement:FireAllClients({ kind = kind, text = text })
end

local function minPlayers(): number
	if GameConfig.DevMode.Enabled then
		return GameConfig.DevMode.MinPlayers
	end
	return GameConfig.Match.HumanCount + GameConfig.Match.PoltergeistCount
end

-- Highest PoltergeistWeight becomes the poltergeist (tie broken randomly).
local function pickPoltergeist(players: { Player }): Player?
	local bestWeight = -1
	for _, player in players do
		local w = poltergeistWeights[player.UserId] or 0
		if w > bestWeight then
			bestWeight = w
		end
	end
	local tied: { Player } = {}
	for _, player in players do
		if (poltergeistWeights[player.UserId] or 0) == bestWeight then
			table.insert(tied, player)
		end
	end
	if #tied == 0 then
		return nil
	end
	return tied[math.random(1, #tied)]
end

local function selectRoles(players: { Player }): { [Player]: Types.PlayerRole }
	local roles: { [Player]: Types.PlayerRole } = {}
	local cfg = GameConfig

	-- DevMode.ForcedRole: force the first player; everyone else human.
	if cfg.DevMode.Enabled and cfg.DevMode.ForcedRole ~= nil then
		for i, player in players do
			if i == 1 and cfg.DevMode.ForcedRole == "Poltergeist" then
				roles[player] = "Poltergeist"
			else
				roles[player] = "Human"
			end
		end
		return roles
	end

	-- Normal 3v1 rotation: one poltergeist when >= 2 players, otherwise all human.
	local poltergeist: Player? = nil
	if #players >= 2 then
		poltergeist = pickPoltergeist(players)
	end
	for _, player in players do
		if player == poltergeist then
			roles[player] = "Poltergeist"
		else
			roles[player] = "Human"
		end
	end

	for _, player in players do
		if player == poltergeist then
			poltergeistWeights[player.UserId] = 0
		else
			poltergeistWeights[player.UserId] = (poltergeistWeights[player.UserId] or 0) + 1
		end
	end

	return roles
end

local function onPlayerAdded(player: Player)
	poltergeistWeights[player.UserId] = 0
	-- New joiner starts in the Lobby; a joiner mid-round spectates from there.
	RoleService.ResetToLobby(player)
end

local function onPlayerRemoving(player: Player)
	poltergeistWeights[player.UserId] = nil
	local role = roundRoles[player]
	roundRoles[player] = nil

	if currentPhase ~= "Playing" and currentPhase ~= "Intro" or role == nil then
		return
	end
	if role == "Poltergeist" then
		roundContext.winner = "Humans"
		roundContext.reason = "The Poltergeist abandoned the mansion!"
	elseif role == "Human" then
		local remaining = 0
		for _, p in Players:GetPlayers() do
			if p ~= player and roundRoles[p] == "Human" then
				remaining += 1
			end
		end
		if remaining == 0 then
			roundContext.winner = "Poltergeist"
			roundContext.reason = "All humans fled the mansion!"
		end
	end
end

local function runRound()
	-- Generating
	setPhase("Generating")
	broadcast("Generating", "Generating the mansion...")
	local seed = rng:NextInteger(1, 2147483647)
	local layout = MansionService.GenerateLayout(seed)
	local buildResult = MansionService.BuildMansion(layout)
	setState(ATTR.Seed, layout.Seed)
	setAct(1)
	setState(ATTR.StationsCompleted, 0)
	setState(ATTR.StationsRequired, GameConfig.Match.RequiredStations)
	setState(ATTR.RelicIntegrity, GameConfig.Relic.MaxIntegrity)
	setState(ATTR.RelicUnlocked, false)
	matchState:SetAttribute(ATTR.RelicPosition, nil) -- never leak the Relic in Act 1
	currentRelicPosition = buildResult.RelicPosition
	setState(ATTR.Winner, "")
	roundRoles = selectRoles(Players:GetPlayers())
	roundContext = { winner = nil, reason = "" } -- reset before Intro so disconnects can end it
	RoleService.SetupRound(roundRoles, buildResult)
	fireRoundReset()

	-- Intro (1s ticks so TimeRemaining updates; a disconnect ends it early).
	setPhase("Intro")
	broadcast("RoleReveal", "Your roles have been assigned!")
	for i = GameConfig.Match.IntroSeconds, 1, -1 do
		if roundContext.winner then
			break
		end
		setState(ATTR.TimeRemaining, i)
		task.wait(1)
	end

	-- Playing (Act 1)
	setPhase("Playing")
	broadcast("ActStart", "Act 1: Investigate the mansion!")
	local timeLeft = GameConfig.Match.MaxDurationSeconds
	while timeLeft > 0 and not roundContext.winner do
		setState(ATTR.TimeRemaining, timeLeft)
		task.wait(1)
		timeLeft -= 1
	end
	if roundContext.winner == nil then
		roundContext = { winner = "Poltergeist", reason = "Time ran out — the Poltergeist won!" }
	end

	-- RoundOver
	setPhase("RoundOver")
	setState(ATTR.Winner, roundContext.winner or "")
	broadcast("RoundOver", roundContext.reason)
	task.wait(GameConfig.Match.RoundOverSeconds)

	-- Cleanup -> Lobby
	fireRoundReset()
	MansionService.ClearMansion()
	for _, player in Players:GetPlayers() do
		RoleService.ResetToLobby(player)
	end
	setState(ATTR.Winner, "")
	setState(ATTR.Seed, 0)
	setState(ATTR.RelicUnlocked, false)
	matchState:SetAttribute(ATTR.RelicPosition, nil)
	currentRelicPosition = nil
	roundRoles = {}
end

local function runMatchLoop()
	while true do
		-- Lobby: wait for enough players, then countdown (aborting if players leave).
		setPhase("Lobby")
		setState(ATTR.TimeRemaining, 0)
		while #Players:GetPlayers() < minPlayers() do
			task.wait(0.5)
		end
		broadcast("LobbyCountdown", "Round starting...")
		local ready = true
		for i = GameConfig.Match.LobbyCountdownSeconds, 1, -1 do
			if #Players:GetPlayers() < minPlayers() then
				ready = false
				break
			end
			setState(ATTR.TimeRemaining, i)
			task.wait(1)
		end
		if ready then
			runRound()
		else
			setState(ATTR.TimeRemaining, 0)
		end
	end
end

local MatchService = {}

function MatchService.Init()
	local found = ReplicatedStorage:FindFirstChild(NAMES.MatchState)
	if found and found:IsA("Folder") then
		matchState = found
	else
		matchState = Instance.new("Folder")
		matchState.Name = NAMES.MatchState
		matchState.Parent = ReplicatedStorage
	end

	setState(ATTR.Phase, "Lobby")
	setAct(1)
	setState(ATTR.TimeRemaining, 0)
	setState(ATTR.StationsCompleted, 0)
	setState(ATTR.StationsRequired, GameConfig.Match.RequiredStations)
	setState(ATTR.RelicIntegrity, GameConfig.Relic.MaxIntegrity)
	setState(ATTR.RelicUnlocked, false)
	setState(ATTR.Winner, "")
	setState(ATTR.Seed, 0)

	roundAnnouncement = Remotes.Get("RoundAnnouncement")

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

function MatchService.Start()
	task.spawn(runMatchLoop)
end

function MatchService.GetPhase(): Types.MatchPhase
	return currentPhase
end

function MatchService.GetAct(): number
	return currentAct
end

function MatchService.RegisterRoundReset(callback: () -> ())
	table.insert(roundResetCallbacks, callback)
end

-- Called by FearService when a human faints, revives or is eliminated. Ends the
-- round immediately once no Active humans remain (all fainted or eliminated with
-- no active teammate left to rescue), guarded so a round that never had humans
-- (solo Poltergeist DevMode) never auto-wins on frame 1.
function MatchService.OnHumanStateChanged()
	if currentPhase ~= "Playing" or roundContext.winner ~= nil then
		return
	end
	local humansAssigned = 0
	local activeHumans = 0
	for _, player in Players:GetPlayers() do
		if roundRoles[player] == "Human" then
			humansAssigned += 1
			if player:GetAttribute(ATTR.PlayerState) == "Active" then
				activeHumans += 1
			end
		end
	end
	if humansAssigned == 0 then
		return
	end
	if activeHumans == 0 then
		roundContext = { winner = "Poltergeist", reason = "All humans have been scared away!" }
	end
end

-- Called by MinigameService after each station completes; opens Act 2 at 3/3.
function MatchService.OnStationCompleted(completedCount: number)
	if currentPhase ~= "Playing" then
		return
	end
	setState(ATTR.StationsCompleted, completedCount)
	if completedCount >= GameConfig.Match.RequiredStations and matchState:GetAttribute(ATTR.RelicUnlocked) ~= true then
		setState(ATTR.RelicUnlocked, true)
		matchState:SetAttribute(ATTR.RelicPosition, currentRelicPosition)
		MansionService.UnlockRelicDoor()
		setAct(2)
		broadcast("Act2", "Ato 2: O selo da Relíquia Amaldiçoada foi quebrado! Siga o Radar!")
	end
end

-- Called by WeaponService every tick the Relic takes damage; first hit starts Act 3.
function MatchService.OnRelicDamaged(newIntegrity: number)
	if currentPhase ~= "Playing" then
		return
	end
	setState(ATTR.RelicIntegrity, newIntegrity)
	if currentAct < 3 then
		setAct(3)
		broadcast("Act3", "Ato 3: Clímax! A Relíquia Amaldiçoada está sob ataque!")
	end
	if newIntegrity <= 0 and roundContext.winner == nil then
		roundContext = { winner = "Humans", reason = "A Relíquia Amaldiçoada foi destruída! Os Removedores de Pragas venceram!" }
	end
end

return MatchService
