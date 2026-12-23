--!strict

-- Builds a generated MansionLayout into workspace.CurrentMansion as a color-coded
-- greybox (specs/MansionGeneration.md §5, §7, §8). Walls/doors are placed per shared
-- edge once to avoid duplicate geometry. Supports cloning ServerStorage/RoomTemplates
-- when present, but always falls back to a full programmatic greybox so Play Solo
-- works with zero asset setup.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared:WaitForChild("Constants"))
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local MansionLayout = require(script.Parent.MansionLayout)

local MANSION = GameConfig.Mansion
local CELL = MANSION.CellSize
local HEIGHT = MANSION.WallHeight
local THICK = MANSION.WallThickness
local DOOR_W = 6 -- doorway gap width (studs)
local DOOR_H = 9 -- doorway gap height (studs)
local ROOT_HEIGHT = 3 -- character-root offset above the floor for teleports

local CG = Constants.CollisionGroups
local TAGS = Constants.Tags
local ATTR = Constants.Attributes
local NAMES = Constants.Names

local DIRECTIONS = {
	{ x = 0, z = 1 },
	{ x = 0, z = -1 },
	{ x = 1, z = 0 },
	{ x = -1, z = 0 },
}

local THEME_COLORS: { [string]: Color3 } = {
	EntranceHall = Color3.fromRGB(100, 200, 120),
	RelicRoom = Color3.fromRGB(150, 80, 200),
	LivingRoom = Color3.fromRGB(220, 160, 80),
	Library = Color3.fromRGB(160, 120, 80),
	Kitchen = Color3.fromRGB(220, 200, 90),
	DiningRoom = Color3.fromRGB(200, 90, 90),
	Study = Color3.fromRGB(80, 160, 160),
	GuestBedroom = Color3.fromRGB(200, 140, 180),
	PortraitGallery = Color3.fromRGB(140, 140, 150),
	Conservatory = Color3.fromRGB(120, 200, 140),
}

-- Trap types allowed in each common room's TrapSlots (specs/MansionGeneration.md §4).
local THEME_ALLOWED_TRAPS: { [string]: string } = {
	RelicRoom = "LightSurge,PossessedProp,PowerOutage",
	LivingRoom = "HauntedTV,PowerOutage,PossessedProp",
	Library = "PossessedProp,PowerOutage,LightSurge",
	Kitchen = "PossessedProp,PowerOutage,OozeRug",
	DiningRoom = "LightSurge,PowerOutage,OozeRug",
	Study = "HauntedTV,PossessedProp,PowerOutage",
	GuestBedroom = "HauntedTV,LightSurge,PowerOutage",
	PortraitGallery = "PossessedProp,OozeRug,PowerOutage",
	Conservatory = "LightSurge,PowerOutage,PossessedProp",
}

local WALL_EXTERNAL_COLOR = Color3.fromRGB(70, 70, 80)
local WALL_INTERNAL_COLOR = Color3.fromRGB(130, 130, 140)
local DOOR_COLOR = Color3.fromRGB(101, 67, 33)
local RELIC_DOOR_COLOR = Color3.fromRGB(120, 50, 150)

-- Greybox colors for the 5 instanced trap types (SealedDoor lives on the door itself).
local TRAP_COLORS: { [string]: Color3 } = {
	HauntedTV = Color3.fromRGB(120, 180, 255),
	LightSurge = Color3.fromRGB(255, 230, 120),
	PossessedProp = Color3.fromRGB(255, 140, 80),
	PowerOutage = Color3.fromRGB(90, 90, 100),
	OozeRug = Color3.fromRGB(140, 255, 160),
}

local SCARE_TYPES = { "HauntedTV", "LightSurge", "PossessedProp" }

-- Runtime state for Anti-Stuck lookups, reset on ClearMansion.
local safeCenters: { { roomId: string, position: Vector3 } } = {}
local doorCounter = 0

local function key(pos: Types.GridPos): string
	return pos.x .. "," .. pos.z
end

local function edgeKey(a: Types.GridPos, b: Types.GridPos): string
	local ka, kb = key(a), key(b)
	if ka < kb then
		return ka .. "|" .. kb
	end
	return kb .. "|" .. ka
end

local function newPart(name: string, size: Vector3, position: Vector3, color: Color3, collisionGroup: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Anchored = true
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.CollisionGroup = collisionGroup
	part.Parent = parent
	return part
end

local function newMarker(name: string, position: Vector3, color: Color3, parent: Instance): Part
	local marker = newPart(name, Vector3.new(2, 2, 2), position, color, "Default", parent)
	marker.CanCollide = false
	marker.CanQuery = false
	marker.CanTouch = false
	marker.Transparency = 0.4
	return marker
end

local function cellCenter(pos: Types.GridPos): Vector3
	return Vector3.new((pos.x - 1) * CELL + CELL / 2, 0, (pos.z - 1) * CELL + CELL / 2)
end

local function themeColor(theme: string): Color3
	return THEME_COLORS[theme] or Color3.fromRGB(150, 150, 150)
end

-- Build a solid wall (ExternalBoundary or InternalWall) on a single face.
local function buildWall(parent: Instance, pos: Types.GridPos, dir: Types.GridPos, collisionGroup: string)
	local name = if collisionGroup == CG.ExternalBoundary then "Wall_External" else "Wall_Internal"
	local color = if collisionGroup == CG.ExternalBoundary then WALL_EXTERNAL_COLOR else WALL_INTERNAL_COLOR
	if dir.x ~= 0 then
		local wx = if dir.x == 1 then pos.x * CELL else (pos.x - 1) * CELL
		local wz = (pos.z - 1) * CELL + CELL / 2
		newPart(name, Vector3.new(THICK, HEIGHT, CELL), Vector3.new(wx, HEIGHT / 2, wz), color, collisionGroup, parent)
	else
		local wx = (pos.x - 1) * CELL + CELL / 2
		local wz = if dir.z == 1 then pos.z * CELL else (pos.z - 1) * CELL
		newPart(name, Vector3.new(CELL, HEIGHT, THICK), Vector3.new(wx, HEIGHT / 2, wz), color, collisionGroup, parent)
	end
end

-- Build a doorway (frame in InternalWall + a Door/RelicSeal leaf tagged SealableDoor).
local function buildDoorway(parent: Instance, pos: Types.GridPos, dir: Types.GridPos, isRelic: boolean)
	local frameName = if isRelic then "Wall_RelicDoorway" else "Wall_Doorway"
	local doorName = if isRelic then "RelicSealDoor" else "Door"
	local doorGroup = if isRelic then CG.RelicSeal else CG.Door

	doorCounter += 1
	local doorId = "door_" .. doorCounter

	local wx, wz: number
	local pillarSize, lintelSize, doorSize: Vector3
	local pillarSpan = (CELL - DOOR_W) / 2 -- 13 studs each side
	if dir.x ~= 0 then
		wx = if dir.x == 1 then pos.x * CELL else (pos.x - 1) * CELL
		wz = (pos.z - 1) * CELL + CELL / 2
		pillarSize = Vector3.new(THICK, HEIGHT, pillarSpan)
		lintelSize = Vector3.new(THICK, HEIGHT - DOOR_H, DOOR_W)
		doorSize = Vector3.new(THICK, DOOR_H, DOOR_W)
	else
		wx = (pos.x - 1) * CELL + CELL / 2
		wz = if dir.z == 1 then pos.z * CELL else (pos.z - 1) * CELL
		pillarSize = Vector3.new(pillarSpan, HEIGHT, THICK)
		lintelSize = Vector3.new(DOOR_W, HEIGHT - DOOR_H, THICK)
		doorSize = Vector3.new(DOOR_W, DOOR_H, THICK)
	end

	local halfGap = DOOR_W / 2
	local halfSpan = pillarSpan / 2
	local lintelY = DOOR_H + (HEIGHT - DOOR_H) / 2

	if dir.x ~= 0 then
		newPart(frameName .. "_Left", pillarSize, Vector3.new(wx, HEIGHT / 2, wz - halfGap - halfSpan), WALL_INTERNAL_COLOR, CG.InternalWall, parent)
		newPart(frameName .. "_Right", pillarSize, Vector3.new(wx, HEIGHT / 2, wz + halfGap + halfSpan), WALL_INTERNAL_COLOR, CG.InternalWall, parent)
		newPart(frameName .. "_Lintel", lintelSize, Vector3.new(wx, lintelY, wz), WALL_INTERNAL_COLOR, CG.InternalWall, parent)
	else
		newPart(frameName .. "_Left", pillarSize, Vector3.new(wx - halfGap - halfSpan, HEIGHT / 2, wz), WALL_INTERNAL_COLOR, CG.InternalWall, parent)
		newPart(frameName .. "_Right", pillarSize, Vector3.new(wx + halfGap + halfSpan, HEIGHT / 2, wz), WALL_INTERNAL_COLOR, CG.InternalWall, parent)
		newPart(frameName .. "_Lintel", lintelSize, Vector3.new(wx, lintelY, wz), WALL_INTERNAL_COLOR, CG.InternalWall, parent)
	end

	local door = newPart(doorName, doorSize, Vector3.new(wx, DOOR_H / 2, wz), if isRelic then RELIC_DOOR_COLOR else DOOR_COLOR, doorGroup, parent)
	if isRelic then
		-- Relic door starts sealed: solid for humans/Exposed, but Ethereal passes through.
		door.CanCollide = true
		door.Transparency = 0.35
		CollectionService:AddTag(door, TAGS.RelicSealDoor)
	else
		-- Common doors start open/passable (and non-queryable so weapon beams pass through).
		door.CanCollide = false
		door.CanQuery = false
		door.Transparency = 0.8
		CollectionService:AddTag(door, TAGS.SealableDoor)
	end
	door:SetAttribute(ATTR.DoorId, doorId)
	door:SetAttribute(ATTR.IsSealed, isRelic) -- relic door starts sealed
	door:SetAttribute(ATTR.SealEnd, 0)
	door:SetAttribute(ATTR.CooldownEnd, 0)
end

-- Evaluate every shared edge once and place external walls / internal walls / doorways.
local function buildWallsAndDoors(parent: Instance, layout: Types.MansionLayout)
	local rooms = layout.Rooms
	local roomSet: { [string]: boolean } = {}
	for k in rooms do
		roomSet[k] = true
	end

	local doorSet: { [string]: boolean } = {}
	local relicDoorSet: { [string]: boolean } = {}
	for _, d in layout.Doors do
		local ek = edgeKey(d.A, d.B)
		if d.IsRelicDoor then
			relicDoorSet[ek] = true
		else
			doorSet[ek] = true
		end
	end

	local seen: { [string]: boolean } = {}
	for _, room in rooms do
		for _, dir in DIRECTIONS do
			local neighbor: Types.GridPos = { x = room.Pos.x + dir.x, z = room.Pos.z + dir.z }
			if roomSet[key(neighbor)] then
				local ek = edgeKey(room.Pos, neighbor)
				if not seen[ek] then
					seen[ek] = true
					if relicDoorSet[ek] then
						buildDoorway(parent, room.Pos, dir, true)
					elseif doorSet[ek] then
						buildDoorway(parent, room.Pos, dir, false)
					else
						buildWall(parent, room.Pos, dir, CG.InternalWall)
					end
				end
			else
				buildWall(parent, room.Pos, dir, CG.ExternalBoundary)
			end
		end
	end
end

-- Try to load a ServerStorage/RoomTemplates template; returns the cloned model or nil.
local function tryLoadTemplate(theme: string, position: Vector3): Model?
	local serverStorage = game:GetService("ServerStorage")
	local templates = serverStorage:FindFirstChild(NAMES.RoomTemplates)
	local template = templates and templates:FindFirstChild(theme)
	if not template or not template:IsA("Model") then
		return nil
	end
	local clone = template:Clone()
	clone:PivotTo(CFrame.new(position))
	return clone
end

-- Build one room's interior (greybox or template) and return its gameplay markers.
-- Returned positions are character-root height (floor + ROOT_HEIGHT) for teleports.
local function buildRoom(roomsFolder: Instance, room: Types.RoomNode)
	: (Vector3, { Vector3 }?, Vector3?)
	local center = cellCenter(room.Pos)
	local safeCenterPos = center + Vector3.new(0, ROOT_HEIGHT, 0)

	local model = tryLoadTemplate(room.Theme, center)
	if not model then
		model = Instance.new("Model")
		model.Name = room.Theme

		-- Floor + ceiling (ExternalBoundary, fully closed volume).
		local floor = newPart("Floor", Vector3.new(CELL, 1, CELL), center + Vector3.new(0, -0.5, 0), themeColor(room.Theme), CG.ExternalBoundary, model)
		floor.TopSurface = Enum.SurfaceType.Smooth
		local ceiling = newPart("Ceiling", Vector3.new(CELL, 1, CELL), center + Vector3.new(0, HEIGHT + 0.5, 0), WALL_EXTERNAL_COLOR, CG.ExternalBoundary, model)
		ceiling.Transparency = 0.6 -- greybox: keep rooms visible from a 3rd-person camera
	end
	model = model :: Model -- non-nil: loaded a template or built the greybox above
	model.Name = room.Theme
	model.Parent = roomsFolder

	-- SafeCenter (invisible, non-collidable) for Anti-Stuck.
	if not model:FindFirstChild("SafeCenter") then
		local safeCenter = newPart("SafeCenter", Vector3.new(2, 2, 2), center + Vector3.new(0, 1, 0), Color3.new(1, 1, 1), "Default", model)
		safeCenter.CanCollide = false
		safeCenter.CanQuery = false
		safeCenter.CanTouch = false
		safeCenter.Transparency = 1
	end

	-- Room name label.
	local labelPart = model:FindFirstChild("SafeCenter") :: Part
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(240, 28)
	gui.AlwaysOnTop = true
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.Parent = labelPart
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = room.Theme
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = gui

	local spawnPoints: { Vector3 }? = nil
	local poltergeistSpawn: Vector3? = nil

	if room.IsEntranceHall then
		spawnPoints = {}
		for i = 0, 2 do
			local markerPos = center + Vector3.new((i - 1) * 8, 0, -8)
			newMarker("SpawnPoint_" .. (i + 1), markerPos, Color3.fromRGB(90, 220, 90), model)
			table.insert(spawnPoints, markerPos + Vector3.new(0, ROOT_HEIGHT, 0))
		end
	elseif room.IsRelicRoom then
		local polyMarker = center + Vector3.new(0, 0, 8)
		newMarker("PoltergeistSpawn", polyMarker, Color3.fromRGB(200, 90, 220), model)
		poltergeistSpawn = polyMarker + Vector3.new(0, ROOT_HEIGHT, 0)

		local relicPosition = center + Vector3.new(0, 1.5, 0)
		newMarker("RelicSlot", center + Vector3.new(0, 0.5, 0), Color3.fromRGB(120, 50, 150), model)

		local relic = newPart("CursedRelic", Vector3.new(3, 3, 3), relicPosition, Color3.fromRGB(150, 60, 200), CG.RoomProp, model)
		CollectionService:AddTag(relic, TAGS.CursedRelic)
		relic:SetAttribute(ATTR.Integrity, GameConfig.Relic.MaxIntegrity)
		relic:SetAttribute(ATTR.IsUnlocked, false)
	end

	-- TrapSlots: future trap positions (EntranceHall has none per §4). Guard so a
	-- loaded RoomTemplate's own TrapSlots aren't duplicated. RelicRoom and common
	-- rooms both get slots so M3 can seed 1-2 scare traps per room (§7.2).
	if not room.IsEntranceHall and not model:FindFirstChild("TrapSlots") then
		local trapSlots = Instance.new("Folder")
		trapSlots.Name = "TrapSlots"
		trapSlots.Parent = model
		local allowed = THEME_ALLOWED_TRAPS[room.Theme] or "PossessedProp"
		local slot1 = newMarker("TrapSlot_1", center + Vector3.new(-8, 0, 8), Color3.fromRGB(230, 120, 60), trapSlots)
		slot1:SetAttribute(ATTR.AllowedTypes, allowed)
		local slot2 = newMarker("TrapSlot_2", center + Vector3.new(8, 0, 8), Color3.fromRGB(230, 120, 60), trapSlots)
		slot2:SetAttribute(ATTR.AllowedTypes, allowed)
	end

	return safeCenterPos, spawnPoints, poltergeistSpawn
end

-- Scare-trap types present in an AllowedTypes comma string ("HauntedTV,PowerOutage,...").
local function getScareTypes(allowed: unknown): { string }
	local result: { string } = {}
	if typeof(allowed) == "string" then
		for t in string.gmatch(allowed, "[^,]+") do
			local trimmed = string.gsub(t, "%s+", "")
			for _, scare in SCARE_TYPES do
				if trimmed == scare then
					table.insert(result, trimmed)
					break
				end
			end
		end
	end
	return result
end

-- Instantiate a tagged, attributed TrapInstance greybox part (specs/MansionGeneration.md §7.2).
local function createTrapInstance(trapType: string, position: Vector3, roomId: string, parent: Instance, trapId: string): Part
	local part = Instance.new("Part")
	part.Name = trapType .. "_" .. trapId
	part.Size = Vector3.new(2, 2, 2)
	part.Position = position + Vector3.new(0, 1, 0)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 0.3
	part.Color = TRAP_COLORS[trapType] or Color3.fromRGB(200, 200, 200)
	part.Material = Enum.Material.Neon
	part.Parent = parent
	CollectionService:AddTag(part, TAGS.TrapInstance)
	part:SetAttribute(ATTR.TrapId, trapId)
	part:SetAttribute(ATTR.TrapType, trapType)
	part:SetAttribute(ATTR.RoomId, roomId)
	part:SetAttribute(ATTR.CooldownEnd, 0)
	part:SetAttribute(ATTR.ActiveUntil, 0)
	return part
end

-- Distribute M3 traps (specs/MansionGeneration.md §7.2): 1 PowerOutage per room
-- (except EntranceHall), 1-2 scare traps per common/relic room via TrapSlots, and
-- 2-3 OozeRug in high-traffic rooms (degree >= 2). Deterministic per layout.Seed.
local function buildTraps(layout: Types.MansionLayout, roomsFolder: Instance, trapsFolder: Instance)
	local rng = Random.new(layout.Seed)

	-- Graph degree per room (doors incident to the cell).
	local degree: { [string]: number } = {}
	for _, d in layout.Doors do
		local ka, kb = key(d.A), key(d.B)
		degree[ka] = (degree[ka] or 0) + 1
		degree[kb] = (degree[kb] or 0) + 1
	end

	local roomKeys: { string } = {}
	for k in layout.Rooms do
		table.insert(roomKeys, k)
	end
	table.sort(roomKeys)

	local trapCounter = 0
	local function nextId(): string
		trapCounter += 1
		return "trap_" .. trapCounter
	end

	local scareExtraCandidates: { string } = {}
	local oozeCandidates: { { pos: Vector3, roomId: string } } = {}

	for _, k in roomKeys do
		local room = layout.Rooms[k]
		local theme = room.Theme
		if theme == "EntranceHall" then
			continue
		end

		local center = cellCenter(room.Pos)
		local roomModel = roomsFolder:FindFirstChild(theme)

		-- 1 PowerOutage controller per room (except EntranceHall).
		createTrapInstance("PowerOutage", center + Vector3.new(0, 0, -10), theme, trapsFolder, nextId())

		-- 1 scare trap per room from TrapSlot_1 (guaranteed) + a second from TrapSlot_2
		-- for 3 random rooms (total 12 scare traps, within the 10-14 target).
		if roomModel and roomModel:IsA("Model") then
			local trapSlots = roomModel:FindFirstChild("TrapSlots")
			if trapSlots then
				local slot1 = trapSlots:FindFirstChild("TrapSlot_1")
				if slot1 and slot1:IsA("BasePart") then
					local scareTypes = getScareTypes(slot1:GetAttribute(ATTR.AllowedTypes))
					if #scareTypes > 0 then
						createTrapInstance(scareTypes[rng:NextInteger(1, #scareTypes)], slot1.Position, theme, trapsFolder, nextId())
						table.insert(scareExtraCandidates, theme)
					end
				end
			end
		end

		-- OozeRug candidates: high-traffic common rooms (degree >= 2, not relic).
		if theme ~= "RelicRoom" and (degree[k] or 0) >= 2 then
			table.insert(oozeCandidates, { pos = center, roomId = theme })
		end
	end

	-- 3 extra scare traps in random rooms that have a 2nd slot.
	for i = #scareExtraCandidates, 2, -1 do
		local j = rng:NextInteger(1, i)
		scareExtraCandidates[i], scareExtraCandidates[j] = scareExtraCandidates[j], scareExtraCandidates[i]
	end
	local extraCount = math.min(3, #scareExtraCandidates)
	for i = 1, extraCount do
		local theme = scareExtraCandidates[i]
		local roomModel = roomsFolder:FindFirstChild(theme)
		if roomModel and roomModel:IsA("Model") then
			local trapSlots = roomModel:FindFirstChild("TrapSlots")
			local slot2 = trapSlots and trapSlots:FindFirstChild("TrapSlot_2")
			if slot2 and slot2:IsA("BasePart") then
				local scareTypes = getScareTypes(slot2:GetAttribute(ATTR.AllowedTypes))
				if #scareTypes > 0 then
					createTrapInstance(scareTypes[rng:NextInteger(1, #scareTypes)], slot2.Position, theme, trapsFolder, nextId())
				end
			end
		end
	end

	-- 2-3 OozeRug in the highest-traffic rooms (randomized then capped).
	for i = #oozeCandidates, 2, -1 do
		local j = rng:NextInteger(1, i)
		oozeCandidates[i], oozeCandidates[j] = oozeCandidates[j], oozeCandidates[i]
	end
	local oozeCount = rng:NextInteger(2, 3)
	for i = 1, math.min(oozeCount, #oozeCandidates) do
		local c = oozeCandidates[i]
		createTrapInstance("OozeRug", c.pos + Vector3.new(0, 0, 6), c.roomId, trapsFolder, nextId())
	end
end

local MansionService = {}

function MansionService.Init() end

function MansionService.Start() end

function MansionService.GenerateLayout(seed: number): Types.MansionLayout
	return MansionLayout.GenerateLayout(seed)
end

function MansionService.BuildMansion(layout: Types.MansionLayout): Types.MansionBuildResult
	MansionService.ClearMansion()
	doorCounter = 0
	safeCenters = {}

	local mansion = Instance.new("Model")
	mansion.Name = NAMES.CurrentMansion
	mansion.Parent = workspace

	local roomsFolder = Instance.new("Folder")
	roomsFolder.Name = NAMES.Rooms
	roomsFolder.Parent = mansion

	local wallsFolder = Instance.new("Folder")
	wallsFolder.Name = NAMES.WallsAndDoors
	wallsFolder.Parent = mansion

	local stationsFolder = Instance.new("Folder")
	stationsFolder.Name = NAMES.Stations
	stationsFolder.Parent = mansion

	local trapsFolder = Instance.new("Folder")
	trapsFolder.Name = NAMES.Traps
	trapsFolder.Parent = mansion

	local spawnPoints: { Vector3 } = {}
	local poltergeistSpawn = Vector3.zero
	local relicPosition = Vector3.zero

	for _, room in layout.Rooms do
		local safePos, roomSpawns, polySpawn = buildRoom(roomsFolder, room)
		table.insert(safeCenters, { roomId = room.Theme, position = safePos })

		local model = roomsFolder:FindFirstChild(room.Theme)
		if model and model:IsA("Model") then
			CollectionService:AddTag(model, TAGS.MansionRoom)
			model:SetAttribute(ATTR.RoomId, room.Theme)
			model:SetAttribute(ATTR.GridX, room.Pos.x)
			model:SetAttribute(ATTR.GridZ, room.Pos.z)
			model:SetAttribute(ATTR.Depth, room.Depth)
			model:SetAttribute(ATTR.IsDark, false)
		end

		if roomSpawns then
			for _, p in roomSpawns do
				table.insert(spawnPoints, p)
			end
		end
		if polySpawn then
			poltergeistSpawn = polySpawn
		end
	end

	buildWallsAndDoors(wallsFolder, layout)

	-- Three investigation station placeholders (tagged) at the chosen rooms.
	local stationId = 1
	for _, assignment in layout.Stations do
		local pos = cellCenter(assignment.Room) + Vector3.new(0, 1.5, -8)
		local station = newPart(assignment.MinigameType, Vector3.new(3, 3, 3), pos, Color3.fromRGB(90, 180, 240), CG.RoomProp, stationsFolder)
		CollectionService:AddTag(station, TAGS.InvestigationStation)
		station:SetAttribute(ATTR.StationId, "station_" .. stationId)
		station:SetAttribute(ATTR.MinigameType, assignment.MinigameType)
		station:SetAttribute(ATTR.Completed, false)
		stationId += 1
	end

	-- Relic position for the build result (relic room marker).
	local relicRoom = layout.Rooms[key(layout.RelicRoom)]
	if relicRoom then
		relicPosition = cellCenter(relicRoom.Pos) + Vector3.new(0, 1.5, 0)
	end

	-- M3 traps (specs/MansionGeneration.md §7.2).
	buildTraps(layout, roomsFolder, trapsFolder)

	return {
		SpawnPoints = spawnPoints,
		PoltergeistSpawn = poltergeistSpawn,
		RelicPosition = relicPosition,
	}
end

function MansionService.ClearMansion()
	local mansion = workspace:FindFirstChild(NAMES.CurrentMansion)
	if mansion then
		mansion:Destroy()
	end
	safeCenters = {}
	doorCounter = 0
end

function MansionService.FindNearestSafeCenter(position: Vector3): Vector3?
	local best: Vector3? = nil
	local bestDist = math.huge
	for _, entry in safeCenters do
		local d = (entry.position - position).Magnitude
		if d < bestDist then
			bestDist = d
			best = entry.position
		end
	end
	return best
end

-- Room containing a world position, by grid bounds (rooms are CELL x CELL cells).
function MansionService.GetRoomAtPosition(position: Vector3): Model?
	for _, room in CollectionService:GetTagged(TAGS.MansionRoom) do
		local gx = room:GetAttribute(ATTR.GridX)
		local gz = room:GetAttribute(ATTR.GridZ)
		if typeof(gx) == "number" and typeof(gz) == "number" then
			local minX = (gx - 1) * CELL
			local minZ = (gz - 1) * CELL
			if position.X >= minX and position.X < minX + CELL and position.Z >= minZ and position.Z < minZ + CELL then
				return room :: Model
			end
		end
	end
	return nil
end

function MansionService.GetRoomById(roomId: string): Model?
	for _, room in CollectionService:GetTagged(TAGS.MansionRoom) do
		if room:GetAttribute(ATTR.RoomId) == roomId then
			return room :: Model
		end
	end
	return nil
end

function MansionService.IsPositionInDarkRoom(position: Vector3): boolean
	local room = MansionService.GetRoomAtPosition(position)
	return room ~= nil and room:GetAttribute(ATTR.IsDark) == true
end

-- Act 2: open the relic seal (passable + beam passes through) and arm the Relic for damage.
function MansionService.UnlockRelicDoor()
	for _, door in CollectionService:GetTagged(TAGS.RelicSealDoor) do
		if door:IsA("BasePart") then
			door.CanCollide = false
			door.CanQuery = false -- otherwise the open seal still blocks WeaponService raycasts
			door.Transparency = 0.85
			door:SetAttribute(ATTR.IsSealed, false)
		end
	end
	for _, relic in CollectionService:GetTagged(TAGS.CursedRelic) do
		if relic:IsA("BasePart") then
			relic.CanQuery = true
			relic:SetAttribute(ATTR.IsUnlocked, true)
		end
	end
end

-- DevMode-only assert-based self-check of the layout generator (20 seeds).
function MansionService.RunSelfCheck()
	if not GameConfig.DevMode.Enabled then
		return
	end
	local ok, err = pcall(function()
		MansionLayout.SelfCheck()
	end)
	if ok then
		print("[MansionService] Layout self-check passed (20 seeds).")
	else
		warn("[MansionService] Layout self-check FAILED: " .. tostring(err))
	end
end

return MansionService
