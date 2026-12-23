--!strict

-- Investigation stations (specs/Mechanics.md §6, specs/Architecture.md §5). A server-side
-- ProximityPrompt opens a session for one Human; the client plays the minigame and reports
-- MinigameAction steps, which the server validates (session, distance, anti-cheat interval)
-- before saving per-station progress. 3/3 completed stations unlock the Relic (Act 2).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local MatchService = require(script.Parent.MatchService)

local ATTR = Constants.Attributes
local TAGS = Constants.Tags
local MG = GameConfig.Minigame
local WATCHDOG_TICK = 0.25
local COMPLETED_COLOR = Color3.fromRGB(90, 230, 120)

local TOTAL_STEPS: { [string]: number } = {
	BreakerBox = MG.BreakerSteps,
	GhostRadio = MG.RadioSteps,
	PortraitGear = MG.PortraitSteps,
}

local STATION_NAMES: { [string]: string } = {
	BreakerBox = "Disjuntor",
	GhostRadio = "Rádio Fantasmagórico",
	PortraitGear = "Retrato Antigo",
}

type Session = {
	player: Player,
	station: BasePart,
	stationId: string,
	minigameType: string,
	lastStepTime: number,
}

local sessions: { [Player]: Session } = {}

local minigameOpened: RemoteEvent
local poltergeistAlert: RemoteEvent

-- Pure: progress after an action. Only StepSuccess advances; fail/cancel keep saved steps.
local function nextProgress(progress: number, total: number, action: string): (number, boolean)
	if action == "StepSuccess" then
		local p = math.min(progress + 1, total)
		return p, p >= total
	end
	return progress, false
end

local function getProgress(station: BasePart): number
	local value = station:GetAttribute(ATTR.StationProgress)
	return if typeof(value) == "number" then value else 0
end

local function distanceTo(player: Player, station: BasePart): number
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return (hrp.Position - station.Position).Magnitude
	end
	return math.huge
end

local function isActiveHuman(player: Player): boolean
	return MatchService.GetPhase() == "Playing"
		and player:GetAttribute(ATTR.Role) == "Human"
		and player:GetAttribute(ATTR.PlayerState) == "Active"
end

local function alertPoltergeist(position: Vector3, reason: string)
	for _, player in Players:GetPlayers() do
		if player:GetAttribute(ATTR.Role) == "Poltergeist" then
			poltergeistAlert:FireClient(player, { position = position, reason = reason })
		end
	end
end

local function countCompleted(): number
	local count = 0
	for _, station in CollectionService:GetTagged(TAGS.InvestigationStation) do
		if station:GetAttribute(ATTR.Completed) == true then
			count += 1
		end
	end
	return count
end

local function onPromptTriggered(player: Player, station: BasePart)
	if not isActiveHuman(player) or sessions[player] or station:GetAttribute(ATTR.Completed) == true then
		return
	end
	for _, session in sessions do
		if session.station == station then
			return -- occupied by another human
		end
	end
	local stationId = station:GetAttribute(ATTR.StationId)
	local minigameType = station:GetAttribute(ATTR.MinigameType)
	if typeof(stationId) ~= "string" or typeof(minigameType) ~= "string" or TOTAL_STEPS[minigameType] == nil then
		return
	end

	sessions[player] = {
		player = player,
		station = station,
		stationId = stationId,
		minigameType = minigameType,
		lastStepTime = 0,
	}
	minigameOpened:FireClient(player, {
		stationId = stationId,
		minigameType = minigameType,
		currentStep = getProgress(station),
		totalSteps = TOTAL_STEPS[minigameType],
	})
end

local function onMinigameAction(player: Player, payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local action = (payload :: { action: unknown }).action
	local stationId = (payload :: { stationId: unknown }).stationId
	if typeof(action) ~= "string" or typeof(stationId) ~= "string" then
		return
	end
	if action ~= "StepSuccess" and action ~= "StepFail" and action ~= "Cancel" then
		return
	end
	local session = sessions[player]
	if not session or session.stationId ~= stationId then
		return
	end
	if action == "Cancel" then
		sessions[player] = nil -- saved StationProgress stays on the station
		return
	end
	local station = session.station
	if not isActiveHuman(player) or distanceTo(player, station) > MG.MaxInteractDistance then
		return
	end
	local now = os.clock()
	if now - session.lastStepTime < MG.MinStepInterval then
		return -- anti-cheat; also rate-limits StepFail alert spam
	end
	session.lastStepTime = now

	if action == "StepFail" then
		alertPoltergeist(station.Position, "MinigameFail")
		return
	end

	local progress, completed = nextProgress(getProgress(station), TOTAL_STEPS[session.minigameType], action)
	station:SetAttribute(ATTR.StationProgress, progress)
	if not completed then
		return
	end

	station:SetAttribute(ATTR.Completed, true)
	station.Color = COMPLETED_COLOR
	local prompt = station:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt:Destroy()
	end
	sessions[player] = nil
	alertPoltergeist(station.Position, "StationComplete")
	MatchService.OnStationCompleted(countCompleted())
end

local function attachPrompt(station: BasePart)
	local minigameType = station:GetAttribute(ATTR.MinigameType)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Investigar"
	prompt.ObjectText = if typeof(minigameType) == "string" then STATION_NAMES[minigameType] or minigameType else ""
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Triggered:Connect(function(player: Player)
		onPromptTriggered(player, station)
	end)
	prompt.Parent = station
end

local function watchdog()
	if MatchService.GetPhase() ~= "Playing" then
		table.clear(sessions)
		return
	end
	for player, session in sessions do
		if
			player:GetAttribute(ATTR.PlayerState) ~= "Active"
			or session.station.Parent == nil
			or distanceTo(player, session.station) > MG.MaxInteractDistance
		then
			sessions[player] = nil
		end
	end
end

local MinigameService = {}

function MinigameService.Init()
	minigameOpened = Remotes.Get("MinigameOpened")
	poltergeistAlert = Remotes.Get("PoltergeistAlert")
	Remotes.Get("MinigameAction").OnServerEvent:Connect(onMinigameAction)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)
end

function MinigameService.Start()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= WATCHDOG_TICK then
			accumulator -= WATCHDOG_TICK
			watchdog()
		end
	end)
end

-- Round start (right after BuildMansion) and cleanup. Prompts are only attached while
-- Generating, so the cleanup call doesn't decorate the mansion that's about to be cleared.
function MinigameService.ResetRound()
	table.clear(sessions)
	if MatchService.GetPhase() ~= "Generating" then
		return
	end
	for _, station in CollectionService:GetTagged(TAGS.InvestigationStation) do
		if station:IsA("BasePart") and station:IsDescendantOf(workspace) then
			station:SetAttribute(ATTR.StationProgress, 0)
			attachPrompt(station)
		end
	end
end

-- DevMode-only assert self-check of the pure step/progress rules.
function MinigameService.RunSelfCheck()
	if not GameConfig.DevMode.Enabled then
		return
	end
	local ok, err = pcall(function()
		assert(TOTAL_STEPS.BreakerBox == 3 and TOTAL_STEPS.GhostRadio == 4 and TOTAL_STEPS.PortraitGear == 3, "step counts")
		local p, done = nextProgress(0, 3, "StepSuccess")
		assert(p == 1 and not done, "first step")
		p, done = nextProgress(2, 3, "StepSuccess")
		assert(p == 3 and done, "completion threshold")
		p, done = nextProgress(3, 3, "StepSuccess")
		assert(p == 3 and done, "clamped at total")
		p, done = nextProgress(2, 3, "StepFail")
		assert(p == 2 and not done, "fail preserves steps")
		p, done = nextProgress(3, 4, "Cancel")
		assert(p == 3 and not done, "cancel preserves steps")
	end)
	if ok then
		print("[MinigameService] Self-check passed.")
	else
		warn("[MinigameService] Self-check FAILED: " .. tostring(err))
	end
end

return MinigameService
