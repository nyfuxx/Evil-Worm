
local S = function(name) return EvilWorm.Setting(name) end
local MEET = 900     -- how close they must be to team up
local HUNT = 4000    -- how far away the player can be
local SPEED = 320    -- flying speed

local function Target(worm)
	local best, dist
	local from = worm.Chain.x[1]
	for _, p in ipairs(player.GetAll()) do
		local d = p:GetPos():DistToSqr(from)
		if d < (dist or HUNT * HUNT) and worm:Edible(p) then best, dist = p, d end
	end
	return best
end

local function Finish(worm, now)
	local d = worm.Duel
	if d and IsValid(d.snake) then d.snake.EvilWormTeam = nil end
	worm.Duel = nil
	worm.NextDuel = now + 30
end

local function Start(worm, snake, prey, now)
	worm.Duel = { snake = snake, prey = prey, at = now, nextHit = 0 }
	snake.EvilWormTeam = worm
	-- the snake's own senses would pick something else, so keep it on the team's target
	if not snake.EvilWormLook and snake.Look then
		snake.EvilWormLook = snake.Look
		snake.Look = function(self, ...)
			self.EvilWormLook(self, ...)
			local team = self.EvilWormTeam
			if IsValid(team) and team.Duel then self.Prey, self.Visible = team.Duel.prey, true end
		end
	end
	worm:EmitSound("npc/barnacle/barnacle_bark1.wav", 90, 60)
end

local function Set(chain, i, pos)
	local tr = util.TraceLine({ start = chain.x[i], endpos = pos, mask = MASK_SOLID_BRUSHONLY })
	if tr.Hit then pos = tr.HitPos + tr.HitNormal * 6 end
	chain.x[i]:Set(pos)
	if chain.old and chain.old[i] then chain.old[i]:Set(pos) end
end

-- the snake's head flies to the goal and the rest of its body follows, waving
local function Fly(chain, goal, now)
	local x = chain.x
	local link = x[1]:Distance(x[2] or x[1])
	link = math.Clamp(link, 8, 24)
	local to = goal - x[1]
	local step = math.min(SPEED * FrameTime(), to:Length())
	Set(chain, 1, x[1] + to:GetNormalized() * step)
	for i = 2, #x do
		local back = x[i] - x[i - 1]
		back:Normalize()
		local wave = Vector(0, 0, math.sin(now * 6 - i * 0.6) * 1.5)
		Set(chain, i, x[i - 1] + back * link + wave)
	end
	chain.awake, chain.still = true, 0
end

-- the worm coils round the middle of the snake and carries it
local function Carry(chain, snake, now)
	local n = #chain.x
	local sx = snake.x
	for i = 1, n do
		local u = (i - 1) / math.max(n - 1, 1)
		local at = math.Clamp(math.floor(#sx * (0.25 + u * 0.55)), 1, #sx)
		local a = u * 22 + now * 3
		local goal = sx[at] + Vector(math.cos(a) * 24, math.sin(a) * 24, math.sin(a * 0.5) * 8 - 10)
		Set(chain, i, LerpVector(math.min(FrameTime() * 8, 0.5), chain.x[i], goal))
	end
	chain.awake, chain.still = true, 0
end

local function Attack(worm, snake, prey, now)
	local d = worm.Duel
	if now < d.nextHit or snake.Chain.x[1]:DistToSqr(prey:WorldSpaceCenter()) > 75 * 75 then return end
	d.nextHit = now + 1.5
	local dmg = DamageInfo()
	dmg:SetDamage(S("damage") * 0.5)
	dmg:SetDamageType(DMG_SLASH)
	dmg:SetAttacker(snake)
	dmg:SetInflictor(snake)
	prey:TakeDamageInfo(dmg)
	prey:ViewPunch(Angle(-12, math.Rand(-8, 8), 0))
	snake:EmitSound("npc/barnacle/barnacle_crunch2.wav", 80, 110)
end

-- while they are a team the worm neither eats the snake nor bites on its own
local baseEdible = ENT.Edible
function ENT:Edible(e)
	if S("snake_duel") == 1 and IsValid(e) and e:GetClass() == "evil_snake" then return false end
	return baseEdible(self, e)
end

local baseBite = ENT.Bite
function ENT:Bite(now)
	if self.Duel then return end
	return baseBite(self, now)
end

hook.Add("Think", "EvilWormDuel", function()
	local now = CurTime()
	local off = S("snake_duel") ~= 1 or GetConVar("ai_disabled"):GetBool()
	for _, worm in ipairs(ents.FindByClass("evil_worm")) do
		local d = worm.Duel
		if d then
			local snake, prey = d.snake, d.prey
			if off or not IsValid(snake) or not snake.Chain or snake.Dead or IsValid(snake.Grabber) or snake.Frozen
				or worm.Dead or worm.Frozen or worm.Held or IsValid(worm.Grabber)
				or not IsValid(prey) or not prey:Alive() or now - d.at > S("duel_time") then
				Finish(worm, now)
			elseif Evil.Owner(prey) == snake then
				Finish(worm, now) -- the snake caught you: it carries on by itself
			else
				snake.Prey, snake.Visible = prey, true
				if snake.SetPrey then snake:SetPrey(prey) end
				-- gains height first, then dives
				local high = (now - d.at) % 5 < 2
				Fly(snake.Chain, prey:WorldSpaceCenter() + Vector(0, 0, high and 220 or 10), now)
				Carry(worm.Chain, snake.Chain, now)
				worm.Dirty, snake.Dirty = true, true
				Attack(worm, snake, prey, now)
			end
		elseif not off and EvilSnake and now >= (worm.NextDuel or 0) and not worm.Dead and not worm.Held then
			worm.NextDuel = now + 1
			local prey = Target(worm)
			if prey then
				for _, snake in ipairs(ents.FindByClass("evil_snake")) do
					if snake.Chain and not snake.Dead and not IsValid(snake.EvilWormTeam)
						and snake.Chain.x[1]:DistToSqr(worm.Chain.x[1]) < MEET * MEET then
						worm.NextDuel = nil
						Start(worm, snake, prey, now)
						break
					end
				end
			end
		end
	end
end)
