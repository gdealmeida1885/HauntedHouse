--!strict

-- Pure, deterministic 5x5 mansion layout generator (specs/MansionGeneration.md §3).
-- No workspace/instances here: only the layout graph is produced, so it can be
-- asserted against directly (SelfCheck). MansionService builds it into the workspace.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("GameConfig"))

local MANSION = GameConfig.Mansion

local ENTRANCE = { x = 3, z = 1 } -- fixed at (3, 1), depth 0

local DIRECTIONS = {
	{ x = 0, z = 1 }, -- north
	{ x = 0, z = -1 }, -- south
	{ x = 1, z = 0 }, -- east
	{ x = -1, z = 0 }, -- west
}

-- 8 common Victorian themes (EntranceHall + RelicRoom are fixed; see §4 pool).
local COMMON_THEMES = {
	"LivingRoom",
	"Library",
	"Kitchen",
	"DiningRoom",
	"Study",
	"GuestBedroom",
	"PortraitGallery",
	"Conservatory",
}

local MINIGAME_TYPES: { Types.MinigameType } = { "BreakerBox", "GhostRadio", "PortraitGear" }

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

local function inGrid(x: number, z: number): boolean
	return x >= 1 and x <= MANSION.GridSize and z >= 1 and z <= MANSION.GridSize
end

local function shuffle(rng: Random, list: { any }): { any }
	local result = {}
	for i, v in list do
		result[i] = v
	end
	for i = #result, 2, -1 do
		local j = rng:NextInteger(1, i)
		result[i], result[j] = result[j], result[i]
	end
	return result
end

local function countRooms(rooms: { [string]: Types.GridPos }): number
	local n = 0
	for _ in rooms do
		n += 1
	end
	return n
end

local function buildAdjacency(doors: { Types.DoorEdge }): { [string]: { string } }
	local adj: { [string]: { string } } = {}
	for _, d in doors do
		local ka, kb = key(d.A), key(d.B)
		adj[ka] = adj[ka] or {}
		adj[kb] = adj[kb] or {}
		table.insert(adj[ka], kb)
		table.insert(adj[kb], ka)
	end
	return adj
end

local function computeDepths(rooms: { [string]: Types.GridPos }, doors: { Types.DoorEdge })
	: ({ [string]: number }, number)
	local adj = buildAdjacency(doors)
	local depth: { [string]: number } = { [key(ENTRANCE)] = 0 }
	local queue = { key(ENTRANCE) }
	local head = 1
	local maxDepth = 0
	while head <= #queue do
		local cur = queue[head]
		head += 1
		for _, nb in adj[cur] or {} do
			if depth[nb] == nil then
				depth[nb] = depth[cur] + 1
				if depth[nb] > maxDepth then
					maxDepth = depth[nb]
				end
				table.insert(queue, nb)
			end
		end
	end
	return depth, maxDepth
end

local function computeDegrees(doors: { Types.DoorEdge }): { [string]: number }
	local deg: { [string]: number } = {}
	for _, d in doors do
		local ka, kb = key(d.A), key(d.B)
		deg[ka] = (deg[ka] or 0) + 1
		deg[kb] = (deg[kb] or 0) + 1
	end
	return deg
end

local function bfsDistances(adj: { [string]: { string } }, startKey: string): { [string]: number }
	local dist: { [string]: number } = { [startKey] = 0 }
	local queue = { startKey }
	local head = 1
	while head <= #queue do
		local cur = queue[head]
		head += 1
		for _, nb in adj[cur] or {} do
			if dist[nb] == nil then
				dist[nb] = dist[cur] + 1
				table.insert(queue, nb)
			end
		end
	end
	return dist
end

-- One full layout attempt for a given seed. Returns nil only if the growing tree
-- stalls before MinRooms (rare on a 25-cell grid).
local function generateOnce(seed: number): Types.MansionLayout?
	local rng = Random.new(seed)

	-- 1. Growing Tree from (3, 1).
	local rooms: { [string]: Types.GridPos } = {}
	local frontier: { Types.GridPos } = {}
	local doors: { Types.DoorEdge } = {}

	rooms[key(ENTRANCE)] = { x = ENTRANCE.x, z = ENTRANCE.z }
	table.insert(frontier, { x = ENTRANCE.x, z = ENTRANCE.z })

	while countRooms(rooms) < MANSION.TargetRooms and #frontier > 0 do
		-- 65% newest / 35% random frontier cell.
		local cell: Types.GridPos
		if rng:NextNumber() < MANSION.GrowingTreeNewestChance then
			cell = frontier[#frontier]
		else
			cell = frontier[rng:NextInteger(1, #frontier)]
		end

		local free: { Types.GridPos } = {}
		for _, dir in DIRECTIONS do
			local nx, nz = cell.x + dir.x, cell.z + dir.z
			if inGrid(nx, nz) and not rooms[key({ x = nx, z = nz })] then
				table.insert(free, { x = nx, z = nz })
			end
		end

		if #free == 0 then
			for i, f in frontier do
				if f == cell then
					table.remove(frontier, i)
					break
				end
			end
		else
			local next: Types.GridPos = free[rng:NextInteger(1, #free)]
			rooms[key(next)] = next
			table.insert(doors, { A = { x = cell.x, z = cell.z }, B = next, IsRelicDoor = false })
			table.insert(frontier, next)
		end
	end

	-- Deterministic iteration order: Luau hash iteration is not ordered, so sort the
	-- room keys once and iterate in sorted order for every subsequent RNG decision.
	local roomKeys: { string } = {}
	for k in rooms do
		table.insert(roomKeys, k)
	end
	table.sort(roomKeys)

	local roomCount = #roomKeys
	if roomCount < MANSION.MinRooms or roomCount > MANSION.MaxRooms then
		return nil
	end

	-- 4. BFS depth from (3, 1).
	local depth, maxDepth = computeDepths(rooms, doors)

	-- 5. RelicRoom: a max-depth cell, preferring a leaf (degree 1).
	local deg = computeDegrees(doors)
	local maxCells: { string } = {}
	for _, k in roomKeys do
		if depth[k] == maxDepth then
			table.insert(maxCells, k)
		end
	end
	local leaves: { string } = {}
	for _, k in maxCells do
		if (deg[k] or 0) == 1 then
			table.insert(leaves, k)
		end
	end
	local relicKey: string
	if #leaves > 0 then
		relicKey = leaves[rng:NextInteger(1, #leaves)]
	else
		relicKey = maxCells[rng:NextInteger(1, #maxCells)]
	end
	for _, d in doors do
		if key(d.A) == relicKey or key(d.B) == relicKey then
			d.IsRelicDoor = true
			break -- a max-depth cell in a tree is a leaf (single door)
		end
	end

	-- 6. Scooby-Doo loops between adjacent rooms without doors (never RelicRoom).
	local doorSet: { [string]: boolean } = {}
	for _, d in doors do
		doorSet[edgeKey(d.A, d.B)] = true
	end
	local seen: { [string]: boolean } = {}
	local candidates: { Types.DoorEdge } = {}
	for _, k in roomKeys do
		local roomA = rooms[k]
		for _, dir in DIRECTIONS do
			local nx, nz = roomA.x + dir.x, roomA.z + dir.z
			local nb = rooms[key({ x = nx, z = nz })]
			if nb then
				local ek = edgeKey(roomA, nb)
				if not doorSet[ek] and not seen[ek] then
					seen[ek] = true
					if k ~= relicKey and key(nb) ~= relicKey then
						table.insert(candidates, { A = { x = roomA.x, z = roomA.z }, B = nb, IsRelicDoor = false })
					end
				end
			end
		end
	end
	local loopCandidates = shuffle(rng, candidates)
	for i = 1, math.min(MANSION.MaxExtraLoops, #loopCandidates) do
		table.insert(doors, loopCandidates[i])
	end

	-- 7. Assign unique Victorian themes.
	local themes: { [string]: string } = {}
	themes[key(ENTRANCE)] = "EntranceHall"
	themes[relicKey] = "RelicRoom"
	local pool = shuffle(rng, table.clone(COMMON_THEMES))
	local pi = 1
	for _, k in roomKeys do
		if not themes[k] then
			themes[k] = pool[pi]
			pi += 1
		end
	end

	-- 7.1 Investigation stations: 3 distinct common rooms maximising min distance.
	local finalAdj = buildAdjacency(doors)
	local candidateKeys: { string } = {}
	for _, k in roomKeys do
		if themes[k] ~= "EntranceHall" and themes[k] ~= "RelicRoom" and (depth[k] or 0) >= 1 then
			table.insert(candidateKeys, k)
		end
	end
	local stations: { string } = {}
	local first = candidateKeys[rng:NextInteger(1, #candidateKeys)]
	table.insert(stations, first)
	while #stations < 3 do
		local best: string? = nil
		local bestScore = -1
		for _, c in candidateKeys do
			local already = false
			for _, s in stations do
				if s == c then
					already = true
					break
				end
			end
			if not already then
				local dist = bfsDistances(finalAdj, c)
				local minDist = math.huge
				for _, s in stations do
					local d = dist[s] or 0
					if d < minDist then
						minDist = d
					end
				end
				if minDist > bestScore then
					bestScore = minDist
					best = c
				end
			end
		end
		table.insert(stations, best :: string)
	end

	local minigameTypes = shuffle(rng, MINIGAME_TYPES)
	local stationAssignments: { Types.StationAssignment } = {}
	for i, s in stations do
		table.insert(stationAssignments, {
			Room = rooms[s],
			MinigameType = minigameTypes[i] :: Types.MinigameType,
		})
	end

	-- Assemble the layout.
	local roomNodes: { [string]: Types.RoomNode } = {}
	for k, pos in rooms do
		roomNodes[k] = {
			Pos = pos,
			Depth = depth[k] or 0,
			Theme = themes[k],
			IsEntranceHall = themes[k] == "EntranceHall",
			IsRelicRoom = themes[k] == "RelicRoom",
		}
	end

	return {
		Seed = seed,
		Rooms = roomNodes,
		Doors = doors,
		EntranceHall = { x = ENTRANCE.x, z = ENTRANCE.z },
		RelicRoom = rooms[relicKey],
		MaxDepth = maxDepth,
		Stations = stationAssignments,
	}
end

local MansionLayout = {}

-- Retry up to MaxSeedAttempts seeds until maxDepth >= MinRelicDepth; fall back to the best.
function MansionLayout.GenerateLayout(seed: number): Types.MansionLayout
	local best: Types.MansionLayout? = nil
	for attempt = 1, MANSION.MaxSeedAttempts do
		local layout = generateOnce(seed + attempt - 1)
		if layout and layout.MaxDepth >= MANSION.MinRelicDepth then
			return layout
		end
		if layout and (not best or layout.MaxDepth > best.MaxDepth) then
			best = layout
		end
	end
	if best then
		warn(string.format("[MansionLayout] Seed %d: no layout reached depth %d; using best depth %d", seed, MANSION.MinRelicDepth, best.MaxDepth))
		return best
	end
	error("[MansionLayout] Failed to generate a valid mansion layout for seed " .. seed)
end

-- Assert-based invariant check across 20 seeds. Returns true on success.
function MansionLayout.SelfCheck(): boolean
	for seed = 1, 20 do
		local layout = MansionLayout.GenerateLayout(seed * 7919)
		local rooms = layout.Rooms

		local roomCount = 0
		for _ in rooms do
			roomCount += 1
		end
		assert(roomCount >= MANSION.MinRooms and roomCount <= MANSION.MaxRooms, "room count")

		local entrance = rooms[key(ENTRANCE)]
		assert(entrance ~= nil and entrance.IsEntranceHall, "entrance at (3,1)")
		assert(entrance.Depth == 0, "entrance depth 0")

		assert(layout.MaxDepth >= MANSION.MinRelicDepth, "max depth")

		local relic = rooms[key(layout.RelicRoom)]
		assert(relic ~= nil and relic.IsRelicRoom, "relic room valid")
		assert(relic.Depth == layout.MaxDepth, "relic room at max depth")

		-- Connected graph: BFS from entrance reaches every room.
		local adj = buildAdjacency(layout.Doors)
		local reachable = bfsDistances(adj, key(ENTRANCE))
		for k in rooms do
			assert(reachable[k] ~= nil, "room connected: " .. k)
		end

		-- No duplicate edges.
		local edgeSet: { [string]: boolean } = {}
		for _, d in layout.Doors do
			local ek = edgeKey(d.A, d.B)
			assert(not edgeSet[ek], "duplicate edge")
			edgeSet[ek] = true
		end

		-- Exactly 3 distinct stations, not entrance/relic, all 3 minigame types.
		assert(#layout.Stations == 3, "3 stations")
		local stationSet: { [string]: boolean } = {}
		local typeSet: { [string]: boolean } = {}
		for _, s in layout.Stations do
			local sk = key(s.Room)
			assert(rooms[sk] ~= nil, "station in room")
			assert(not rooms[sk].IsEntranceHall, "station not entrance")
			assert(not rooms[sk].IsRelicRoom, "station not relic")
			stationSet[sk] = true
			typeSet[s.MinigameType] = true
		end
		local distinct = 0
		for _ in stationSet do
			distinct += 1
		end
		assert(distinct == 3, "distinct stations")
		assert(typeSet.BreakerBox and typeSet.GhostRadio and typeSet.PortraitGear, "all minigame types")

		-- Determinism: same seed yields identical rooms, themes, doors, relic and stations.
		local again = MansionLayout.GenerateLayout(seed * 7919)
		assert(key(layout.RelicRoom) == key(again.RelicRoom), "determinism: relic room")
		assert(#layout.Doors == #again.Doors, "determinism: door count")
		for i, d in layout.Doors do
			local d2 = again.Doors[i]
			assert(key(d2.A) == key(d.A) and key(d2.B) == key(d.B) and d2.IsRelicDoor == d.IsRelicDoor, "determinism: door " .. i)
		end
		for k, room in layout.Rooms do
			local r2 = again.Rooms[k]
			assert(r2 ~= nil, "determinism: room missing " .. k)
			assert(r2.Theme == room.Theme, "determinism: theme " .. k)
			assert(r2.Depth == room.Depth, "determinism: depth " .. k)
		end
		for i, s in layout.Stations do
			local s2 = again.Stations[i]
			assert(key(s2.Room) == key(s.Room) and s2.MinigameType == s.MinigameType, "determinism: station " .. i)
		end
	end
	return true
end

return MansionLayout
