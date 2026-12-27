EvilWorm = EvilWorm or {}

EvilWorm.EGG_MODEL = "models/props_junk/watermelon01.mdl"
EvilWorm.EGG_SCALE = 4.0
EvilWorm.EGG_HALF = Vector(7.70, 8.96, 7.83) * EvilWorm.EGG_SCALE
EvilWorm.EGG_THICK = 64

ENT.Type = "anim"
ENT.Base = "base_anim"
ENT.PrintName = "Evil Worm Egg"
ENT.Category = "Syhgma's Evil Entities"
ENT.Spawnable = Evil ~= nil
ENT.RenderGroup = RENDERGROUP_OPAQUE
ENT.DoNotDuplicate = true
ENT.IconOverride = "entities/evil_worm_egg.png"