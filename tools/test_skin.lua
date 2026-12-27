-- Run from the addon folder: luajit tools/test_skin.lua
CLIENT = false
dofile("lua/evil_worm/skin.lua")
dofile("lua/evil_worm/cl_skin.lua")
for y = 0, 63 do
	for x = 0, 63 do
		for _, c in ipairs({ EvilWorm.Skin.Texel(x / 64, y / 64, 1 + (x + y) % 4) }) do
			assert(c >= 0 and c <= 1, "colour out of range at " .. x .. "," .. y)
		end
	end
end
print("skin OK")
