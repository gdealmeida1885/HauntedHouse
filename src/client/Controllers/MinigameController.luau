--!strict

-- Investigation minigame UI (specs/Mechanics.md §6). Opened by the server's MinigameOpened;
-- each passed step is reported as MinigameAction and the server keeps the authoritative
-- progress. Moving, Close/Esc/ButtonB, leaving Active, walking away or the phase ending
-- cancels instantly (saved steps stay on the station).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ATTR = Constants.Attributes
local MG = GameConfig.Minigame
local ACTION_NAME = "MinigameAction"
local SEND_SPACING = MG.MinStepInterval + 0.05 -- keep steps above the server anti-cheat interval
local MOVE_GRACE = 0.4 -- seconds after opening before movement cancels (prompt may fire mid-walk)
local BREAKER_ZONE = 0.2
local BREAKER_SPEED = 0.8 -- track widths per second
local RADIO_BAND = 0.22
local GREEN = Color3.fromRGB(90, 230, 120)
local DARK = Color3.fromRGB(30, 30, 36)

local TITLES: { [string]: string } = {
	BreakerBox = "Religar Disjuntor",
	GhostRadio = "Sintonia Fantasmagórica",
	PortraitGear = "Alinhar Retrato",
}

type Session = {
	stationId: string,
	minigameType: string,
	step: number,
	total: number,
	station: BasePart?,
	openedAt: number,
}

local MinigameController = {}

local player: Player
local matchState: Folder
local minigameAction: RemoteEvent
local modal: Frame
local titleLabel: TextLabel
local progressLabel: TextLabel
local content: Frame
local actionButton: TextButton

local session: Session? = nil
local updateFn: ((dt: number) -> ())? = nil
local pressFn: ((began: boolean) -> ())? = nil
local nextSendTime = 0
local rng = Random.new()

local function newFrame(parent: Instance, size: UDim2, position: UDim2, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function newLabel(parent: Instance, size: UDim2, position: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = size
	label.Position = position
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.Parent = parent
	return label
end

-- Spaces step actions so quick successive steps never trip the server's interval check.
-- Cancel is not rate-limited on the server, so send it immediately.
local function sendAction(action: string, stationId: string)
	if action == "Cancel" then
		minigameAction:FireServer({ action = action, stationId = stationId })
		return
	end
	local now = os.clock()
	local delay = math.max(0, nextSendTime - now)
	nextSendTime = now + delay + SEND_SPACING
	task.delay(delay, function()
		minigameAction:FireServer({ action = action, stationId = stationId })
	end)
end

local function refreshProgress(s: Session)
	progressLabel.Text = if s.step >= s.total then "Concluído!" else string.format("Passo %d / %d", s.step, s.total)
end

local function closeUi(sendCancel: boolean)
	local s = session
	if not s then
		return
	end
	if sendCancel then
		sendAction("Cancel", s.stationId)
	end
	session = nil
	updateFn = nil
	pressFn = nil
	modal.Visible = false
	content:ClearAllChildren()
	ContextActionService:UnbindAction(ACTION_NAME)
end

local function stepSuccess(s: Session)
	s.step += 1
	refreshProgress(s)
	sendAction("StepSuccess", s.stationId)
	if s.step >= s.total then
		updateFn = nil
		pressFn = nil
		task.delay(0.6, function()
			if session == s then
				closeUi(false) -- server already closed the completed session
			end
		end)
	end
end

local function flashFail(frame: Frame, s: Session)
	local original = frame.BackgroundColor3
	frame.BackgroundColor3 = Color3.fromRGB(230, 70, 70)
	task.delay(0.25, function()
		frame.BackgroundColor3 = original
	end)
	sendAction("StepFail", s.stationId)
end

-- 1. Skill check: press while the moving cursor is inside the green zone.
local function buildBreaker(s: Session)
	local track = newFrame(content, UDim2.new(1, 0, 0, 28), UDim2.new(0, 0, 0.5, -14), DARK)
	local zone = newFrame(track, UDim2.fromScale(BREAKER_ZONE, 1), UDim2.fromScale(0, 0), GREEN)
	local cursor = newFrame(track, UDim2.new(0, 6, 1, 10), UDim2.fromScale(0, 0.5), Color3.new(1, 1, 1))
	cursor.AnchorPoint = Vector2.new(0.5, 0.5)
	cursor.ZIndex = 2
	local zoneStart = 0
	local function placeZone()
		zoneStart = rng:NextNumber(0.05, 0.95 - BREAKER_ZONE)
		zone.Position = UDim2.fromScale(zoneStart, 0)
	end
	placeZone()
	local x: number, dir: number = 0, 1
	updateFn = function(dt: number)
		x += dir * BREAKER_SPEED * dt
		if x >= 1 then
			x, dir = 1, -1
		elseif x <= 0 then
			x, dir = 0, 1
		end
		cursor.Position = UDim2.fromScale(x, 0.5)
	end
	pressFn = function(began: boolean)
		if not began then
			return
		end
		if x >= zoneStart and x <= zoneStart + BREAKER_ZONE then
			stepSuccess(s)
			placeZone()
		else
			flashFail(track, s)
		end
	end
	actionButton.Text = "RELIGAR [Espaço]"
	actionButton.Visible = true
end

-- 2. Hold to raise the needle, release to let it fall; time inside the band accumulates.
-- Partial time is never wiped, so drifting out only pauses progress.
local function buildRadio(s: Session)
	local bar = newFrame(content, UDim2.new(1, 0, 0, 28), UDim2.new(0, 0, 0.5, -14), DARK)
	local bandStart = rng:NextNumber(0.35, 0.95 - RADIO_BAND)
	newFrame(bar, UDim2.fromScale(RADIO_BAND, 1), UDim2.fromScale(bandStart, 0), GREEN)
	local needleFrame = newFrame(bar, UDim2.new(0, 6, 1, 10), UDim2.fromScale(0, 0.5), Color3.new(1, 1, 1))
	needleFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	needleFrame.ZIndex = 2
	local perStep = MG.RadioHoldSeconds / MG.RadioSteps
	local needle: number, holding: boolean, acc: number = 0, false, 0
	updateFn = function(dt: number)
		needle = math.clamp(needle + (if holding then 0.7 else -0.5) * dt, 0, 1)
		needleFrame.Position = UDim2.fromScale(needle, 0.5)
		if needle >= bandStart and needle <= bandStart + RADIO_BAND then
			acc += dt
			if acc >= perStep then
				acc = 0
				stepSuccess(s)
			end
		end
	end
	pressFn = function(began: boolean)
		holding = began
	end
	actionButton.Text = "SINTONIZAR [Segure Espaço]"
	actionButton.Visible = true
end

-- 3. Three misaligned dials; each click turns one 90° clockwise, locking at 0°.
local function buildPortrait(s: Session)
	local dials: { TextButton } = {}
	local rotations: { number } = {}
	local function lock(dial: TextButton)
		dial.Active = false
		dial.AutoButtonColor = false
		dial.BackgroundColor3 = GREEN
	end
	local function turn(i: number)
		if rotations[i] == 0 or pressFn == nil then
			return
		end
		rotations[i] = (rotations[i] + 90) % 360
		dials[i].Rotation = rotations[i]
		if rotations[i] == 0 then
			lock(dials[i])
			stepSuccess(s)
		end
	end
	for i = 1, 3 do
		rotations[i] = if i <= s.step then 0 else i * 90 -- saved steps stay aligned
		local dial = Instance.new("TextButton")
		dial.Size = UDim2.fromOffset(72, 72)
		dial.Position = UDim2.new((i - 1) / 3 + 1 / 6, -36, 0.5, -36)
		dial.BackgroundColor3 = Color3.fromRGB(70, 60, 90)
		dial.TextColor3 = Color3.new(1, 1, 1)
		dial.Font = Enum.Font.GothamBold
		dial.TextSize = 34
		dial.Text = "▲"
		dial.Rotation = rotations[i]
		dial.Parent = content
		dials[i] = dial
		if rotations[i] == 0 then
			lock(dial)
		end
		dial.Activated:Connect(function()
			turn(i)
		end)
	end
	-- Keyboard/gamepad: Space/ButtonA turns the first unaligned dial.
	pressFn = function(began: boolean)
		if not began then
			return
		end
		for i = 1, 3 do
			if rotations[i] ~= 0 then
				turn(i)
				return
			end
		end
	end
	actionButton.Visible = false
end

local function onActionInput(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult
	if pressFn and (state == Enum.UserInputState.Begin or state == Enum.UserInputState.End) then
		pressFn(state == Enum.UserInputState.Begin)
	end
	return Enum.ContextActionResult.Sink -- also stops Space from jumping
end

local function findStation(stationId: string): BasePart?
	for _, station in CollectionService:GetTagged(Constants.Tags.InvestigationStation) do
		if station:IsA("BasePart") and station:GetAttribute(ATTR.StationId) == stationId then
			return station
		end
	end
	return nil
end

local function onMinigameOpened(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local p = payload :: { stationId: unknown, minigameType: unknown, currentStep: unknown, totalSteps: unknown }
	local stationId, minigameType, currentStep, totalSteps = p.stationId, p.minigameType, p.currentStep, p.totalSteps
	if typeof(stationId) ~= "string" or typeof(minigameType) ~= "string" or typeof(currentStep) ~= "number" or typeof(totalSteps) ~= "number" then
		return
	end
	closeUi(false)

	local s: Session = {
		stationId = stationId,
		minigameType = minigameType,
		step = currentStep,
		total = totalSteps,
		station = findStation(stationId),
		openedAt = os.clock(),
	}
	session = s
	titleLabel.Text = TITLES[minigameType] or minigameType
	refreshProgress(s)
	if minigameType == "BreakerBox" then
		buildBreaker(s)
	elseif minigameType == "GhostRadio" then
		buildRadio(s)
	elseif minigameType == "PortraitGear" then
		buildPortrait(s)
	else
		closeUi(true)
		return
	end
	ContextActionService:BindActionAtPriority(
		ACTION_NAME,
		onActionInput,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA
	)
	modal.Visible = true
end

local function shouldCancel(s: Session): boolean
	if s.step >= s.total then
		return false -- final step already sent; don't cancel while the completion banner fades
	end
	if matchState:GetAttribute(ATTR.Phase) ~= "Playing" or player:GetAttribute(ATTR.PlayerState) ~= "Active" then
		return true
	end
	local character = player.Character
	local hrp = character and character:FindFirstChild("HumanoidRootPart")
	if s.station and hrp and hrp:IsA("BasePart") and (hrp.Position - s.station.Position).Magnitude > MG.MaxInteractDistance then
		return true
	end
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and os.clock() - s.openedAt > MOVE_GRACE and humanoid.MoveDirection.Magnitude > 0
end

local function buildGui()
	local screen = Instance.new("ScreenGui")
	screen.Name = "Minigame"
	screen.ResetOnSpawn = false
	screen.Parent = player:WaitForChild("PlayerGui")

	modal = newFrame(screen, UDim2.fromScale(0.9, 0.6), UDim2.fromScale(0.5, 0.5), Color3.fromRGB(16, 16, 22))
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.BackgroundTransparency = 0.1
	modal.Visible = false
	local corner = Instance.new("UICorner")
	corner.Parent = modal
	local sizeLimit = Instance.new("UISizeConstraint") -- shrink on small phone screens
	sizeLimit.MaxSize = Vector2.new(420, 240)
	sizeLimit.Parent = modal

	titleLabel = newLabel(modal, UDim2.new(1, -60, 0, 30), UDim2.fromOffset(16, 8), 18)
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	progressLabel = newLabel(modal, UDim2.new(1, -32, 0, 20), UDim2.fromOffset(16, 36), 14)
	progressLabel.TextXAlignment = Enum.TextXAlignment.Left
	progressLabel.TextColor3 = Color3.fromRGB(180, 240, 180)

	local closeButton = Instance.new("TextButton")
	closeButton.Size = UDim2.fromOffset(36, 36)
	closeButton.Position = UDim2.new(1, -44, 0, 8)
	closeButton.BackgroundColor3 = Color3.fromRGB(150, 50, 50)
	closeButton.TextColor3 = Color3.new(1, 1, 1)
	closeButton.Font = Enum.Font.GothamBold
	closeButton.TextSize = 18
	closeButton.Text = "X"
	closeButton.Modal = true -- frees a locked mouse (first person / shift lock) while open
	closeButton.Parent = modal
	closeButton.Activated:Connect(function()
		closeUi(true)
	end)

	content = newFrame(modal, UDim2.new(1, -32, 1, -128), UDim2.fromOffset(16, 62), DARK)
	content.BackgroundTransparency = 1

	actionButton = Instance.new("TextButton")
	actionButton.Size = UDim2.new(1, -32, 0, 44)
	actionButton.Position = UDim2.new(0, 16, 1, -56)
	actionButton.BackgroundColor3 = Color3.fromRGB(60, 120, 200)
	actionButton.TextColor3 = Color3.new(1, 1, 1)
	actionButton.Font = Enum.Font.GothamBold
	actionButton.TextSize = 16
	actionButton.Parent = modal
	-- Down/Up (not Activated) so GhostRadio can hold; also fires for touch.
	actionButton.MouseButton1Down:Connect(function()
		if pressFn then
			pressFn(true)
		end
	end)
	local function release()
		if pressFn then
			pressFn(false)
		end
	end
	actionButton.MouseButton1Up:Connect(release)
	actionButton.MouseLeave:Connect(release) -- finger/mouse slid off while holding

end

function MinigameController.Init()
	player = Players.LocalPlayer
	matchState = ReplicatedStorage:WaitForChild(Constants.Names.MatchState) :: Folder
	minigameAction = Remotes.Get("MinigameAction")
	buildGui()
end

function MinigameController.Start()
	Remotes.Get("MinigameOpened").OnClientEvent:Connect(onMinigameOpened)

	UserInputService.InputBegan:Connect(function(input)
		if session and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB) then
			closeUi(true)
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local s = session
		if not s then
			return
		end
		if shouldCancel(s) then
			closeUi(true)
		elseif updateFn then
			updateFn(dt)
		end
	end)
end

return MinigameController
