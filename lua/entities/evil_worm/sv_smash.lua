
local S = function(name) return EvilWorm.Setting(name) end
local PROPS = { prop_physics = true, prop_physics_multiplayer = true }
local WIND_UP, HIT = 0.35, 0.6

local function Kind(e)
	local class = e:GetClass()
	if class == "prop_door_rotating" then return S("smash_doors") == 1 and "door" end
	if class == "func_breakable_surf" then return S("break_windows") == 1 and "glass" end
	if class == "func_breakable" then
		return S("break_windows") == 1 and e:GetInternalVariable("material") == 0 and "glass"
	end
	if not PROPS[class] then return false end
	local model = string.lower(e:GetModel() or "")
	if S("smash_doors") == 1 and string.find(model, "door", 1, true) and not string.find(model, "car", 1, true) then return "prop" end
	if S("break_windows") == 1 and (string.find(model, "window", 1, true) or string.find(model, "glass", 1, true)) then return "prop" end
	-- optional: any frozen prop that is not huge
	local phys = e:GetPhysicsObject()
	if S("smash_props") == 1 and IsValid(phys) and not phys:IsMotionEnabled() and e:BoundingRadius() < 150 then return "prop" end
	return false
end

local function Fling(ent, dir)
	local force = dir * S("smash_power") + Vector(0, 0, S("smash_power") * 0.3)
	local phys = ent:GetPhysicsObject()
	if not IsValid(phys) then return end
	phys:EnableMotion(true)
	phys:Wake()
	phys:SetVelocity(force)
	phys:AddAngleVelocity(VectorRand() * 200)
end

local function Break(worm, e, kind, dir)
	if kind == "glass" then
		if e:GetClass() == "func_breakable_surf" then e:Fire("Shatter", "0.5 0.5 2000") else e:Fire("Break") end
		e:EmitSound("physics/glass/glass_largesheet_break1.wav", 85)
	elseif kind == "door" then
		-- the map door is swapped for a loose copy that can fly
		local copy = ents.Create("prop_physics")
		if not IsValid(copy) then return end
		copy:SetModel(e:GetModel())
		copy:SetPos(e:GetPos())
		copy:SetAngles(e:GetAngles())
		copy:SetSkin(e:GetSkin())
		for i = 0, e:GetNumBodyGroups() - 1 do copy:SetBodygroup(i, e:GetBodygroup(i)) end
		copy:SetCollisionGroup(COLLISION_GROUP_DEBRIS)
		copy:Spawn()
		e:Fire("Open") -- opens the area portal so the room behind is drawn
		e:SetNotSolid(true)
		e:SetNoDraw(true)
		timer.Simple(0.1, function() if IsValid(e) then e:Remove() end end)
		Fling(copy, dir)
		copy:EmitSound("physics/wood/wood_crate_break4.wav", 90, 85)
		SafeRemoveEntityDelayed(copy, 30)
	else
		constraint.RemoveAll(e)
		Fling(e, dir)
		e:EmitSound("physics/wood/wood_crate_break4.wav", 85)
	end
	util.ScreenShake(e:GetPos(), 6, 60, 0.6, 400)
end

local function Kick(worm, velocity)
	local c = worm.Chain
	for i = 1, math.min(5, #c.x) do
		EvilWorm.Chain.Kick(c, i, velocity * (1 - (i - 1) / 6))
	end
	c.awake, c.still = true, 0
end

local baseOpenWay = ENT.OpenWay
function ENT:OpenWay(now)
	if not self.Smash and now >= (self.NextSmash or 0) then
		self.NextSmash = now + 0.3
		local head = self.Chain.x[1]
		local reach = S("radius") * self.Chain.girth + 50
		for _, e in ipairs(ents.FindInSphere(head, reach)) do
			local kind = now >= (e.EvilWormOpened or 0) and Kind(e)
			if kind then
				local dir = e:WorldSpaceCenter() - head
				dir.z = 0
				dir:Normalize()
				e.EvilWormOpened = now + 6 -- the plain opening code leaves it alone
				self.Smash = { ent = e, kind = kind, at = now, dir = dir, step = 0 }
				Kick(self, dir * -160)
				e:EmitSound(kind == "glass" and "physics/glass/glass_impact_bullet1.wav" or "physics/wood/wood_box_impact_hard3.wav", 80)
				break
			end
		end
	end
	baseOpenWay(self, now)
end

hook.Add("Think", "EvilWormSmash", function()
	for _, worm in ipairs(ents.FindByClass("evil_worm")) do
		local s = worm.Smash
		if s then
			local t = CurTime() - s.at
			if worm.Dead or worm.Frozen or IsValid(worm.Grabber) or not IsValid(s.ent) then
				worm.Smash = nil
			else
				worm.Mouth, worm.Dirty = 1, true
				if s.step == 0 and t >= WIND_UP then
					s.step = 1
					Kick(worm, s.dir * 380)
				elseif t >= HIT then
					Break(worm, s.ent, s.kind, s.dir)
					worm.Smash, worm.NextSmash = nil, CurTime() + 0.8
				end
			end
		end
	end
end)
