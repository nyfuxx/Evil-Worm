include("shared.lua")

local HALF = EvilWorm.EGG_HALF or Vector(30.8, 35.84, 31.32)
local WORM_EGG_COLOR = Color(255, 80, 140)

local Shell = CreateMaterial("evil_worm_egg_watermelon_v5", "VertexLitGeneric", {
	["$basetexture"] = "models/props_junk/fruit_objects01",
	["$model"] = 1,
	["$halflambert"] = 1,
})

local tinted = false
local function Tint()
	if tinted then return end
	tinted = true
	Shell:SetVector("$color2", Vector(WORM_EGG_COLOR.r / 255, WORM_EGG_COLOR.g / 255, WORM_EGG_COLOR.b / 255))
end

function ENT:Initialize()
	self:SetRenderBounds(-HALF * 1.1, HALF * 1.1)
end

function ENT:Draw()
	Tint()
	local now = CurTime()
	local born = self:GetNW2Float("EggBorn", 0)
	local t = born > 0 and math.Clamp((now - born) / 0.9, 0, 1) or 1
	local size = 1
	if t < 1 then
		local from = self:GetNW2Vector("EggFrom", self:GetPos())
		self:SetRenderOrigin(LerpVector(1 - (1 - t) ^ 2, from, self:GetNetworkOrigin()) + Vector(0, 0, math.sin(t * math.pi) * 24))
		size = 0.2 + 0.8 * t + math.sin(t * math.pi) * 0.2
	else
		self:SetRenderOrigin()
	end
	local beat = math.sin(now * 3 + self:EntIndex()) * 0.025
	local squash = Matrix()
	squash:Scale(Vector(size * (1 + beat), size * (1 + beat), size * (1 - beat)))
	self:EnableMatrix("RenderMultiply", squash)
	self:SetupBones()
	render.MaterialOverride(Shell)
	self:DrawModel()
	render.MaterialOverride()
end
