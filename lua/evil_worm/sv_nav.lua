local Nav = { jobs = {} }
EvilWorm.Nav = Nav

local BUDGET, LIMIT = 240, 260
local DIRS, PROBE = {}, { Vector(0, 0, -1), Vector(0, 0, 1), Vector(1, 0, 0), Vector(-1, 0, 0), Vector(0, 1, 0), Vector(0, -1, 0) }
for x = -1, 1 do
	for y = -1, 1 do
		for z = -1, 1 do
			local sum = math.abs(x) + math.abs(y) + math.abs(z)
			if sum == 1 or (sum == 2 and z >= 0) then
				DIRS[#DIRS + 1] = { x, y, z }
			end
		end
	end
end

local used = 0
local function Pay(n)
	used = used + n
	if used >= BUDGET then coroutine.yield() end
end

local function World(e) return e:IsWorld() end

local function Clear(a, b, size)
	Pay(1)
	local h = Vector(size, size, size)
	local tr = util.TraceHull({ start = a, endpos = b, mins = -h, maxs = h, mask = MASK_SOLID_BRUSHONLY })
	return not tr.Hit and not tr.StartSolid
end

local function Surface(pos, reach)
	Pay(1)
	local h = Vector(reach, reach, reach)
	if not util.TraceHull({ start = pos, endpos = pos, mins = -h, maxs = h, mask = MASK_SOLID, filter = World }).StartSolid then return end
	for _, dir in ipairs(PROBE) do
		Pay(1)
		local tr = util.TraceLine({ start = pos, endpos = pos + dir * reach, mask = MASK_SOLID, filter = World })
		if tr.Hit and not tr.StartSolid and not tr.HitSky then return tr.HitNormal end
	end
end

local function Corner(from, to, normal, size)
	if not normal then return end
	local mid = from + normal * (size * 3)
	if Clear(from, mid, size) and Clear(mid, to, size) then return mid end
	local bend = Vector(to.x, to.y, from.z)
	if Clear(from, bend, size) and Clear(bend, to, size) then return bend end
end

local function Search(start, goal, size)
	local step = start:Distance(goal) > 900 and 80 or 48
	local function key(x, y, z) return x .. " " .. y .. " " .. z end
	local first = { x = 0, y = 0, z = 0, pos = start, g = 0, h = start:Distance(goal), normal = Vector(0, 0, 1) }
	local open, seen, best = { first }, { [key(0, 0, 0)] = first }, first

	for _ = 1, LIMIT do
		local at, cost = nil, nil
		for i, node in ipairs(open) do
			local f = node.g + node.h * 1.2
			if not cost or f < cost then at, cost = i, f end
		end
		if not at then break end
		local node = table.remove(open, at)
		if node.h < best.h then best = node end
		if node.h < step * 1.5 and Clear(node.pos, goal, size * 0.5) then
			best = node
			break
		end
		for _, d in ipairs(DIRS) do
			local x, y, z = node.x + d[1], node.y + d[2], node.z + d[3]
			local k = key(x, y, z)
			if not seen[k] then
				local pos = start + Vector(x, y, z) * step
				local normal = Surface(pos, step * 0.9)
				if normal then
					local via
					local ok = Clear(node.pos, pos, size)
					if not ok then
						via = Corner(node.pos, pos, node.normal, size)
						ok = via ~= nil
					end
					if ok then
						local child = { x = x, y = y, z = z, pos = pos, normal = normal, parent = node, via = via,
							g = node.g + node.pos:Distance(pos), h = pos:Distance(goal) }
						seen[k] = child
						open[#open + 1] = child
					end
				end
			end
		end
		Pay(2)
	end

	local path = {}
	local node = best
	while node and node.parent do
		table.insert(path, 1, node.pos)
		if node.via then table.insert(path, 1, node.via) end
		node = node.parent
	end
	if best.h < step * 2 then path[#path + 1] = goal end
	return path
end

function Nav.Request(worm, goal)
	if worm.PathJob then return end
	local start = Vector(worm.Chain.x[1])
	local size = math.max(EvilWorm.Setting("radius") * 0.6, 4)
	local job = { worm = worm, co = coroutine.create(function() return Search(start, Vector(goal), size) end) }
	worm.PathJob = job
	Nav.jobs[#Nav.jobs + 1] = job
end

function Nav.Probes(head, goal)
	local best, score
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		for _, rise in ipairs({ 0, 0.8 }) do
			local dir = Vector(math.cos(a), math.sin(a), rise):GetNormalized()
			local tr = util.TraceLine({ start = head, endpos = head + dir * 220, mask = MASK_SOLID_BRUSHONLY })
			local value = tr.HitPos:Distance(goal) - tr.Fraction * 160
			if not score or value < score then best, score = tr.HitPos - dir * 16, value end
		end
	end
	return best
end

hook.Add("Tick", "EvilWormNav", function()
	used = 0
	local job = Nav.jobs[1]
	while job and used < BUDGET do
		if not IsValid(job.worm) then
			table.remove(Nav.jobs, 1)
		else
			local ok, result = coroutine.resume(job.co)
			if coroutine.status(job.co) == "dead" then
				table.remove(Nav.jobs, 1)
				job.worm.PathJob = nil
				if ok then
					job.worm.Path = result
				else
					ErrorNoHalt("[Evil Worm] path: " .. tostring(result) .. "\n")
				end
			else
				break
			end
		end
		job = Nav.jobs[1]
	end
end)
