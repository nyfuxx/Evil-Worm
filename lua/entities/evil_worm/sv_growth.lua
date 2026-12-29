
local S = function(name) return EvilWorm.Setting(name) end
local PATH = "evil_worm/" .. game.GetMap() .. "_growth.json"
local COUNTERS = { "slipped", "climbed", "outran", "eaten", "ambushed", "flanked" }
local CELL, MAX_PLACES = 256, 200

local world = file.Exists(PATH, "DATA") and util.JSONToTable(file.Read(PATH, "DATA") or "") or {}
world.minutes = world.minutes or 0
world.counters = world.counters or {}
world.places = world.places or {}
world.dirs = world.dirs or {}

local function Worms() return ents.FindByClass("evil_worm") end
local function Learning() return S("map_learning") == 1 end

local function Save()
	file.CreateDir("evil_worm")
	file.Write(PATH, util.TableToJSON(world))
end

-- 0 on a new map, 1 after an hour with a worm in it
local function Experience()
	return Learning() and math.min(world.minutes / 60, 1) or 0
end

local function Remember(pos)
	local key = "c" .. math.floor(pos.x / CELL) .. "_" .. math.floor(pos.y / CELL) .. "_" .. math.floor(pos.z / CELL)
	local place = world.places[key]
	if place then
		place[4] = math.min(place[4] + 1, 60)
	elseif table.Count(world.places) < MAX_PLACES then
		world.places[key] = { pos.x, pos.y, pos.z, 1 }
	end
end

local baseSharpen = ENT.Sharpen
function ENT:Sharpen()
	local m = self.Mind
	if m and Learning() then
		for _, k in ipairs(COUNTERS) do m[k] = math.max(m[k] or 0, world.counters[k] or 0) end
	end
	baseSharpen(self)
	local s, e = self.Sharp, Experience()
	if not s then return end
	s.speed = s.speed * (1 + 0.25 * e)
	s.smell = s.smell * (1 + 0.6 * e)
	s.hear = s.hear * (1 + 0.5 * e)
	s.lead = math.min(s.lead + 0.3 * e, 1)
	s.tactics = math.min(s.tactics + 0.5 * e, 1)
	if self.Chain and e >= 0.25 then self.Chain.ceilings = 1 end
end

-- with no fresh clue it patrols the places where players usually are
local baseHotspot = ENT.BestHotspot
function ENT:BestHotspot(from)
	local fresh = baseHotspot(self, from)
	if fresh or not Learning() then return fresh end
	local now = CurTime()
	if now < (self.PlaceUntil or 0) then return self.PlaceGoal end
	self.PlaceUntil, self.PlaceGoal = now + 20, nil
	local total = 0
	for _, p in pairs(world.places) do total = total + p[4] end
	local pick = math.random() * total
	for _, p in pairs(world.places) do
		pick = pick - p[4]
		if pick <= 0 then
			self.PlaceGoal = Vector(p[1], p[2], p[3])
			break
		end
	end
	return self.PlaceGoal
end

local nextTick, nextSave = 0, 0
hook.Add("Think", "EvilWormGrowth", function()
	local now = CurTime()
	if now < nextTick then return end
	nextTick = now + 5
	if not Learning() or GetConVar("ai_disabled"):GetBool() then return end
	local worms = Worms()
	if not worms[1] then return end
	world.minutes = world.minutes + 5 / 60

	local players = player.GetAll()
	for _, p in ipairs(players) do
		if p:Alive() and p:GetMoveType() ~= MOVETYPE_NOCLIP then Remember(p:GetPos()) end
	end
	for _, worm in ipairs(worms) do
		local m = worm.Mind
		if m then
			for _, k in ipairs(COUNTERS) do world.counters[k] = math.max(world.counters[k] or 0, m[k] or 0) end
			-- which way each player usually runs
			for _, p in ipairs(players) do
				local id = "p" .. (p:SteamID64() or p:Nick()) -- prefix keeps JSON from turning it into a number
				local habit, saved = m.habits[p], world.dirs[id]
				if habit and habit.lastEscapeDir:LengthSqr() > 0.1 then
					local d = habit.lastEscapeDir
					world.dirs[id] = { d.x, d.y, d.z }
				elseif not habit and saved then
					m.habits[p] = { slipped = 0, climbed = 0, outran = 0, hid = 0, encounters = 0,
						lastPos = p:GetPos(), lastEscapeDir = Vector(saved[1], saved[2], saved[3]) }
				end
			end
		end
		worm:Sharpen()
	end
	if now >= nextSave then
		nextSave = now + 30
		Save()
	end
end)

hook.Add("ShutDown", "EvilWormGrowth", Save)
hook.Add("EvilWormForget", "EvilWormGrowth", function()
	world = { minutes = 0, counters = {}, places = {}, dirs = {} }
	Save()
end)

concommand.Add("evil_worm_memory", function(ply)
	if IsValid(ply) and not ply:IsAdmin() then return end
	local text = string.format("[Evil Worm] %s: %d minutes of experience (%d%%), %d places known",
		game.GetMap(), world.minutes, math.min(world.minutes / 60, 1) * 100, table.Count(world.places))
	if IsValid(ply) then ply:ChatPrint(text) else print(text) end
end)

---------------------------------------------------------------- tongue
local TONGUE_OUT = 0.25 -- seconds to reach the prey
local TONGUE_MAX = 8    -- gives up after this long

local function Snap(worm)
	worm.Tongue = nil
	worm.NextTongue = CurTime() + S("tongue_cooldown")
	worm:SetNW2Entity("EvilWormTongue", NULL)
end

local function Clear(worm, from, prey)
	-- walls, closed doors and props all stop the tongue
	return not util.TraceLine({ start = from, endpos = prey:WorldSpaceCenter(), mask = MASK_SOLID, filter = function(e)
		local class = e:GetClass()
		return e ~= prey and (class == "prop_physics" or class == "prop_door_rotating" or string.sub(class, 1, 5) == "func_")
	end }).Hit
end

local function HasMouth() return S("swallow_alive") == 1 end

local function Drop(worm)
	local t = worm.Tongue
	if not t then return end
	if t.gripped and IsValid(t.prey) then
		if t.prey:IsPlayer() then Evil.StopMash(t.prey) end
		Evil.LetGo(t.prey, 1.5)
	end
	worm:SetNW2Bool("EvilWormTongueHeld", false)
	Snap(worm)
end

-- while the tongue holds someone, their ragdoll follows the tip
local basePose = ENT.EvilPose
function ENT:EvilPose(...)
	if self.Tongue and self.Tongue.gripped then return self.Tongue.point end
	return basePose(self, ...)
end

-- the tongue's own judgement: is this a good moment?
local function GoodMoment(worm, prey, dist, range)
	if S("tongue_ai") ~= 1 then return true end
	local head = worm.Chain.x[1]
	local score = math.Rand(0, 0.35)
	local away = (prey:GetPos() - head):GetNormalized()
	if prey:GetVelocity():Dot(away) > 120 then score = score + 0.5 end -- running away
	if not prey:OnGround() then score = score + 0.45 end -- mid jump
	if EvilWorm.Feel.AimDot(prey, head) < 0.2 then score = score + 0.35 end -- not looking
	if prey:Health() < 45 then score = score + 0.3 end
	if dist > range * 0.7 then score = score + 0.2 end -- about to get out of range
	-- careful with players who have escaped before
	return score >= 0.55 + 0.2 * EvilWorm.Feel.Learn(prey, 0)
end

local baseBite = ENT.Bite
function ENT:Bite(now)
	if self.Tongue then return end
	baseBite(self, now)
	local prey, range = self.Prey, S("tongue_range")
	if self.Held or range <= 0 or not HasMouth() then return end
	if now < (self.NextTongue or 0) or now < (self.NextThought or 0) then return end
	self.NextThought = now + 0.4
	if not self:Edible(prey) or prey:GetClass() == "evil_snake" then return end
	local head, tail = self.Chain.x[1], self.Chain.x[#self.Chain.x]
	local reach = (S("radius") * self.Chain.girth + 35) * self.Sharp.reach
	local point = prey:NearestPoint(head)
	local dist = head:Distance(point)
	if math.min(dist, tail:Distance(point)) <= reach or dist > range or not Clear(self, head, prey) then return end
	if not GoodMoment(self, prey, dist, range) then return end
	self.Tongue = { prey = prey, at = now, point = prey:WorldSpaceCenter() }
	self:SetNW2Entity("EvilWormTongue", prey)
	self:SetNW2Float("EvilWormTongueAt", now)
	self:EmitSound("npc/barnacle/barnacle_tongue_pull1.wav", 80, 90)
end

local function Grab(worm, t)
	local prey = t.prey
	t.point = prey:WorldSpaceCenter()
	if not Evil.Grip(prey, worm, { bone = "ValveBiped.Bip01_Spine2", speed = S("tongue_speed") * 1.5 }) then return false end
	t.gripped = true
	worm:SetNW2Bool("EvilWormTongueHeld", true)
	if prey:IsPlayer() then
		Evil.Mash(prey, worm, {
			key = IN_JUMP, gain = 1 / S("tongue_presses"), decay = 0.15,
			done = function()
				if IsValid(worm) then Drop(worm) end
			end,
		})
	end
	return true
end

local function Pull(worm, now)
	local t = worm.Tongue
	local prey = t.prey
	local head = worm.Chain.x[1]
	if not IsValid(prey) or worm.Dead or worm.Held or worm.Laying or worm.Frozen or IsValid(worm.Grabber)
		or now - t.at > TONGUE_MAX or not HasMouth() or (prey:IsPlayer() and not prey:Alive()) then
		return Drop(worm)
	end
	worm.Mouth, worm.Dirty = 1, true
	if now - t.at < TONGUE_OUT then return end
	if not t.gripped then
		if not worm:Edible(prey) or not Clear(worm, head, prey) or not Grab(worm, t) then return Drop(worm) end
		return
	end
	if Evil.Owner(prey) ~= worm then return Drop(worm) end

	local to = head - t.point
	local reach = (S("radius") * worm.Chain.girth + 35) * worm.Sharp.reach
	if to:Length() <= reach then
		-- it has arrived: hand over to the normal hold
		if prey:IsPlayer() then Evil.StopMash(prey) end
		worm:SetNW2Bool("EvilWormTongueHeld", false)
		Snap(worm)
		worm:Hurt(prey, S("damage") * 0.4, DMG_SLASH)
		if not IsValid(prey) or prey:Health() <= 0 then return Evil.LetGo(prey, 1.5) end
		if not Evil.Grip(prey, worm, { bone = "ValveBiped.Bip01_Pelvis", speed = 1300 }) then return end
		worm:Begin(prey, now, t.point)
		if prey:IsPlayer() then
			Evil.Mash(prey, worm, {
				key = IN_JUMP, gain = S("escape_gain"), decay = 0.2,
				done = function()
					if IsValid(worm) then worm:Release() end
				end,
			})
		end
		return
	end
	local step = math.min(S("tongue_speed") * FrameTime(), to:Length())
	local tr = util.TraceLine({ start = t.point, endpos = t.point + to:GetNormalized() * step + Vector(0, 0, 1), mask = MASK_SOLID_BRUSHONLY })
	t.point = tr.Hit and t.point + Vector(0, 0, step) or tr.HitPos
	worm:SetNW2Vector("EvilWormTonguePoint", t.point)
end

hook.Add("Think", "EvilWormTongue", function()
	for _, worm in ipairs(Worms()) do
		if worm.Tongue then Pull(worm, CurTime()) end
	end
end)

include("sv_duel.lua")
