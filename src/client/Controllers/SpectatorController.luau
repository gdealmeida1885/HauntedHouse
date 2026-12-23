--!strict

-- Spectator camera (specs/Architecture.md §5): when PlayerState == "Eliminated",
-- follows remaining Active Humans (Q / E to cycle), restoring the normal camera on
-- return to Lobby.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))

local ATTR = Constants.Attributes

local SpectatorController = {}

local player: Player
local cycleButton: TextButton
local isSpectating = false
local spectateIndex = 0
local spectateTargets: { Player } = {}

local function getAliveHumans(): { Player }
	local result: { Player } = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute(ATTR.Role) == "Human" and other:GetAttribute(ATTR.PlayerState) == "Active" then
			table.insert(result, other)
		end
	end
	return result
end

local function setCameraSubject(subject: Player?)
	if subject and subject.Character then
		local humanoid = subject.Character:FindFirstChildOfClass("Humanoid")
		workspace.CurrentCamera.CameraSubject = humanoid
	end
end

local function refresh()
	if player:GetAttribute(ATTR.PlayerState) ~= "Eliminated" then
		if isSpectating then
			isSpectating = false
			setCameraSubject(player)
		end
		cycleButton.Visible = false
		return
	end

	isSpectating = true
	cycleButton.Visible = UserInputService.TouchEnabled
	spectateTargets = getAliveHumans()
	if #spectateTargets == 0 then
		return
	end
	if spectateIndex < 1 or spectateIndex > #spectateTargets then
		spectateIndex = 1
	end
	local target = spectateTargets[spectateIndex]
	if target:GetAttribute(ATTR.PlayerState) ~= "Active" then
		spectateIndex = (spectateIndex % #spectateTargets) + 1
		target = spectateTargets[spectateIndex]
	end
	setCameraSubject(target)
end

local function cycle(delta: number)
	if not isSpectating then
		return
	end
	spectateTargets = getAliveHumans()
	if #spectateTargets == 0 then
		return
	end
	spectateIndex = (spectateIndex + delta - 1) % #spectateTargets + 1
	setCameraSubject(spectateTargets[spectateIndex])
end

function SpectatorController.Init()
	player = Players.LocalPlayer

	local screen = Instance.new("ScreenGui")
	screen.Name = "SpectatorControls"
	screen.ResetOnSpawn = false
	screen.Parent = player:WaitForChild("PlayerGui")
	cycleButton = Instance.new("TextButton")
	cycleButton.Size = UDim2.fromOffset(120, 56)
	cycleButton.Position = UDim2.new(1, -132, 0, 110)
	cycleButton.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
	cycleButton.BackgroundTransparency = 0.35
	cycleButton.TextColor3 = Color3.new(1, 1, 1)
	cycleButton.Font = Enum.Font.GothamBold
	cycleButton.TextSize = 16
	cycleButton.Text = "PRÓXIMO"
	cycleButton.Visible = false
	cycleButton.Parent = screen
	cycleButton.MouseButton1Down:Connect(function()
		cycle(1)
	end)
end

function SpectatorController.Start()
	player:GetAttributeChangedSignal(ATTR.PlayerState):Connect(refresh)
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			cycle(-1)
		elseif input.KeyCode == Enum.KeyCode.E then
			cycle(1)
		end
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.5 then
			accumulator = 0
			refresh()
		end
	end)
end

return SpectatorController
