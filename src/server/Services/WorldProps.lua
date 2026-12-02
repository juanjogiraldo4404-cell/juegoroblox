--!nonstrict
-- Constructores de props del mapa generado por código (árboles, rocas, nubes, máquinas, arcos...).
-- Todo anclado; la decoración pequeña no proyecta sombra y el follaje no colisiona (rendimiento).

local WorldProps = {}

local Smooth = Enum.SurfaceType.Smooth
local M = Enum.Material
local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Parte anclada genérica. opts: tabla de propiedades extra.
local function mk(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, opts)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface = Smooth
	p.BottomSurface = Smooth
	if opts then
		for k, v in opts do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end
WorldProps.part = mk

-- Igual que mk pero para WedgePart / CornerWedgePart (rocas y cuñas)
local function mkClass(className: string, parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, opts)
	local p = Instance.new(className)
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.TopSurface = Smooth
	p.BottomSurface = Smooth
	if opts then
		for k, v in opts do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end
WorldProps.partClass = mkClass

-- Propiedades de decoración sin colisión ni sombra
local DECO = { CanCollide = false, CastShadow = false, CanTouch = false }
local SOLID_SMALL = { CastShadow = false, CanTouch = false }

local function model(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Cilindro vertical (el eje del Cylinder de Roblox es X: se gira 90° en Z)
local function vcyl(parent, name, diameter, height, pos: Vector3, color, material, opts)
	return mk(parent, name, CYL, Vector3.new(height, diameter, diameter), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), color, material, opts)
end

local function tint(color: Color3, rng: Random, amount: number): Color3
	local k = 1 + (rng:NextNumber() - 0.5) * amount
	return Color3.new(math.clamp(color.R * k, 0, 1), math.clamp(color.G * k, 0, 1), math.clamp(color.B * k, 0, 1))
end

local function addLight(part: BasePart, color: Color3, brightness: number, range: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Shadows = false
	light.Parent = part
	return light
end
WorldProps.addLight = addLight

-- ---------------------------------------------------------------------------
-- Playa
-- ---------------------------------------------------------------------------

function WorldProps.palm(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Palmera")
	local sc = rng:NextNumber(0.8, 1.35) -- tamaño distinto en cada palmera
	local angle = rng:NextNumber() * math.pi * 2
	local lean = Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(0.6, 1.4)
	local segments = rng:NextInteger(4, 6)
	local top = p
	for i = 1, segments do
		local center = p + Vector3.new(0, ((i - 0.5) * 3 - 0.3) * sc, 0) + lean * (i * i * 0.2 * sc)
		local d = (1.7 - i * 0.12) * sc
		vcyl(m, "Tronco", d, 3.1 * sc, center, tint(rgb(142, 106, 68), rng, 0.2), M.WoodPlanks, if i == 1 then SOLID_SMALL else DECO)
		top = center + Vector3.new(0, 1.5 * sc, 0)
	end
	local fronds = rng:NextInteger(6, 9)
	for i = 1, fronds do
		local a = (i / fronds) * math.pi * 2 + rng:NextNumber() * 0.3
		local green = tint(if i % 2 == 0 then rgb(72, 136, 74) else rgb(98, 152, 70), rng, 0.25)
		local droop = rng:NextNumber(-0.75, -0.35)
		mk(m, "Hoja", BLOCK, Vector3.new(7 * sc, 0.25, 2.2 * sc), CFrame.new(top) * CFrame.Angles(0, a, 0) * CFrame.Angles(0, 0, droop) * CFrame.new(3.4 * sc, 0, 0), green, if i % 2 == 0 then M.Grass else M.LeafyGrass, DECO)
	end
	for i = 1, 3 do
		mk(m, "Coco", BALL, Vector3.new(1, 1, 1) * sc, CFrame.new(top + Vector3.new(math.cos(i * 2.1) * 0.8, -0.8, math.sin(i * 2.1) * 0.8)), rgb(96, 68, 42), M.Slate, DECO)
	end
	return m
end

function WorldProps.umbrella(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Sombrilla")
	local colors = { rgb(255, 90, 90), rgb(255, 210, 60), rgb(70, 190, 255), rgb(255, 130, 200) }
	local c = colors[rng:NextInteger(1, #colors)]
	vcyl(m, "Palo", 0.4, 8, p + Vector3.new(0, 4, 0), rgb(230, 230, 230), M.SmoothPlastic, DECO)
	mk(m, "Toldo", BALL, Vector3.new(9, 5, 9), CFrame.new(p + Vector3.new(0, 8, 0)), c, M.SmoothPlastic, DECO)
	mk(m, "Toalla", BLOCK, Vector3.new(4, 0.15, 7), CFrame.new(p + Vector3.new(3.5, 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(), 0), tint(c, rng, 0.3), M.Fabric, DECO)
	return m
end

function WorldProps.pier(parent: Instance, x: number, z0: number, length: number)
	local m = model(parent, "Muelle")
	for i = 0, length - 1 do
		mk(m, "Tabla", BLOCK, Vector3.new(7, 0.5, 1.9), CFrame.new(x, 0.3, z0 + i * 2), rgb(160, 115, 70), M.WoodPlanks, { CastShadow = false })
	end
	for i = 0, length, 3 do
		for _, side in { -3.4, 3.4 } do
			vcyl(m, "Poste", 0.7, 6, Vector3.new(x + side, -1.5, z0 + i * 2), rgb(110, 75, 45), M.WoodPlanks, SOLID_SMALL)
		end
	end
	return m
end

function WorldProps.buoy(parent: Instance, p: Vector3)
	local m = model(parent, "Boya")
	mk(m, "Boya", BALL, Vector3.new(2.4, 2.4, 2.4), CFrame.new(p), rgb(255, 80, 70), M.SmoothPlastic, DECO)
	mk(m, "Banda", CYL, Vector3.new(0.5, 2.5, 2.5), CFrame.new(p) * CFrame.Angles(0, 0, math.rad(90)), Color3.new(1, 1, 1), M.SmoothPlastic, DECO)
	return m
end

-- ---------------------------------------------------------------------------
-- Selva
-- ---------------------------------------------------------------------------

function WorldProps.jungleTree(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Arbol")
	local h = rng:NextNumber(11, 16)
	vcyl(m, "Tronco", rng:NextNumber(2, 3), h, p + Vector3.new(0, h / 2, 0), tint(rgb(104, 76, 52), rng, 0.2), M.WoodPlanks, SOLID_SMALL)
	for i = 1, 3 do -- raíces
		local a = i * 2.1 + rng:NextNumber()
		mk(m, "Raiz", BLOCK, Vector3.new(0.8, 0.8, 3.5), CFrame.new(p + Vector3.new(math.cos(a) * 1.8, 0.4, math.sin(a) * 1.8)) * CFrame.Angles(0, -a + math.pi / 2, 0) * CFrame.Angles(0.35, 0, 0), rgb(95, 65, 40), M.WoodPlanks, DECO)
	end
	local top = p + Vector3.new(0, h, 0)
	local greens = { rgb(62, 124, 66), rgb(80, 142, 72), rgb(52, 106, 60), rgb(100, 150, 76) }
	for i = 1, 4 do
		local o = Vector3.new(rng:NextNumber(-4, 4), rng:NextNumber(-1, 2.5), rng:NextNumber(-4, 4))
		local s = rng:NextNumber(8, 13)
		mk(m, "Copa", BALL, Vector3.new(s, s * 0.75, s), CFrame.new(top + o), greens[i], if i % 2 == 0 then M.Grass else M.LeafyGrass, DECO)
	end
	for i = 1, rng:NextInteger(2, 4) do -- lianas
		local a = rng:NextNumber() * math.pi * 2
		local len = rng:NextNumber(4, 9)
		local base = top + Vector3.new(math.cos(a) * 4, -2, math.sin(a) * 4)
		mk(m, "Liana", CYL, Vector3.new(len, 0.3, 0.3), CFrame.new(base - Vector3.new(0, len / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(55, 130, 50), M.Grass, DECO)
	end
	return m
end

function WorldProps.bush(parent: Instance, p: Vector3, rng: Random, color: Color3?)
	local m = model(parent, "Arbusto")
	local base = color or rgb(74, 130, 78)
	for i = 1, rng:NextInteger(3, 5) do
		local s = rng:NextNumber(1.8, 4.2)
		mk(m, "Hoja", BALL, Vector3.new(s, s * rng:NextNumber(0.6, 0.9), s * rng:NextNumber(0.85, 1.15)), CFrame.new(p + Vector3.new(rng:NextNumber(-1.6, 1.6), s * 0.3, rng:NextNumber(-1.6, 1.6))) * CFrame.Angles(0, rng:NextNumber() * 6, 0), tint(base, rng, 0.35), if i % 2 == 0 then M.LeafyGrass else M.Grass, DECO)
	end
	if rng:NextNumber() < 0.3 then -- bayas
		for _ = 1, 4 do
			mk(m, "Baya", BALL, Vector3.new(0.35, 0.35, 0.35), CFrame.new(p + Vector3.new(rng:NextNumber(-1.4, 1.4), rng:NextNumber(1.2, 2), rng:NextNumber(-1.4, 1.4))), rgb(190, 70, 80), M.SmoothPlastic, DECO)
		end
	end
	return m
end

-- Mata de hierba: varias hojas finas inclinadas (sin colisión ni sombra)
function WorldProps.grass(parent: Instance, p: Vector3, rng: Random, color: Color3?)
	local m = model(parent, "Hierba")
	local base = color or rgb(98, 150, 82)
	for _ = 1, rng:NextInteger(4, 7) do
		local h = rng:NextNumber(0.9, 2)
		local a = rng:NextNumber() * math.pi * 2
		mk(m, "Hoja", BLOCK, Vector3.new(0.14, h, 0.14), CFrame.new(p + Vector3.new(math.cos(a) * 0.35, h / 2 - 0.05, math.sin(a) * 0.35)) * CFrame.Angles(math.cos(a) * 0.3, 0, math.sin(a) * 0.3), tint(base, rng, 0.35), M.Grass, DECO)
	end
	return m
end

-- Tronco caído (Selva / Playa: madera a la deriva)
function WorldProps.log(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Tronco")
	local len, d = rng:NextNumber(5, 9), rng:NextNumber(1, 1.7)
	local cf = CFrame.new(p + Vector3.new(0, d * 0.4, 0)) * CFrame.Angles(0, rng:NextNumber() * 6.28, rng:NextNumber(-0.08, 0.08))
	mk(m, "Tronco", CYL, Vector3.new(len, d, d), cf, tint(rgb(112, 82, 56), rng, 0.2), M.WoodPlanks, { CastShadow = false, CanTouch = false })
	mk(m, "Musgo", BALL, Vector3.new(len * 0.45, d * 0.35, d * 0.7), cf * CFrame.new(rng:NextNumber(-1, 1), d * 0.42, 0), rgb(84, 126, 72), M.LeafyGrass, DECO)
	return m
end

function WorldProps.flower(parent: Instance, p: Vector3, rng: Random)
	local colors = { rgb(226, 108, 140), rgb(238, 205, 90), rgb(176, 130, 226), rgb(244, 244, 238) }
	local m = model(parent, "Flor")
	vcyl(m, "Tallo", 0.2, 1.4, p + Vector3.new(0, 0.7, 0), rgb(76, 124, 70), M.Grass, DECO)
	mk(m, "Petalos", BALL, Vector3.new(0.9, 0.9, 0.9), CFrame.new(p + Vector3.new(0, 1.5, 0)), colors[rng:NextInteger(1, #colors)], M.SmoothPlastic, DECO)
	return m
end

function WorldProps.mushroom(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Seta")
	local s = rng:NextNumber(1, 2)
	vcyl(m, "Pie", 0.7 * s, 1.5 * s, p + Vector3.new(0, 0.75 * s, 0), rgb(240, 235, 215), M.SmoothPlastic, DECO)
	local cap = mk(m, "Sombrero", BALL, Vector3.new(2.6 * s, 1.5 * s, 2.6 * s), CFrame.new(p + Vector3.new(0, 1.6 * s, 0)), rgb(60, 220, 200), M.Neon, DECO)
	addLight(cap, rgb(60, 220, 200), 0.6, 8)
	return m
end

-- ---------------------------------------------------------------------------
-- Rocas (cualquier zona)
-- ---------------------------------------------------------------------------

function WorldProps.rock(parent: Instance, p: Vector3, rng: Random, color: Color3, material: Enum.Material?)
	local m = model(parent, "Roca")
	local base = rng:NextNumber(1.8, 5.5)
	local mat = material or M.Slate
	local opts = { CastShadow = false, CanTouch = false }
	for i = 1, rng:NextInteger(2, 5) do
		local s = base * (1 - (i - 1) * 0.16) * rng:NextNumber(0.7, 1.1)
		local off = Vector3.new(rng:NextNumber(-1.6, 1.6), 0, rng:NextNumber(-1.6, 1.6)) * (base / 3)
		-- Parcialmente enterradas: el centro queda 0.28 s sobre el suelo, así nunca flotan
		local cf = CFrame.new(p + off + Vector3.new(0, s * 0.28, 0)) * CFrame.Angles(rng:NextNumber(-0.35, 0.35), rng:NextNumber() * 6.28, rng:NextNumber(-0.35, 0.35))
		local c = tint(color, rng, 0.25)
		local roll = rng:NextNumber()
		if roll < 0.2 then
			mk(m, "Piedra", BALL, Vector3.new(s * 1.2, s * 0.8, s), cf, c, mat, opts)
		elseif roll < 0.45 then
			mkClass("WedgePart", m, "Piedra", Vector3.new(s * 1.2, s * 0.9, s * 1.4), cf, c, mat, opts)
		elseif roll < 0.65 then
			mkClass("CornerWedgePart", m, "Piedra", Vector3.new(s * 1.3, s, s * 1.3), cf, c, mat, opts)
		else
			mk(m, "Piedra", BLOCK, Vector3.new(s * 1.3, s, s * 1.1), cf, c, mat, opts)
		end
	end
	if rng:NextNumber() < 0.3 and not material then -- musgo encima
		mk(m, "Musgo", BALL, Vector3.new(base * 0.9, base * 0.25, base * 0.8), CFrame.new(p + Vector3.new(0, base * 0.68, 0)), rgb(86, 124, 74), M.LeafyGrass, DECO)
	end
	return m
end

-- Cantos rodados: grupito de piedras pequeñas
function WorldProps.pebbles(parent: Instance, p: Vector3, rng: Random, color: Color3?)
	local m = model(parent, "Guijarros")
	for _ = 1, rng:NextInteger(3, 6) do
		local s = rng:NextNumber(0.4, 1.1)
		mk(m, "Guijarro", BALL, Vector3.new(s * 1.2, s * 0.7, s), CFrame.new(p + Vector3.new(rng:NextNumber(-1.5, 1.5), s * 0.15, rng:NextNumber(-1.5, 1.5))) * CFrame.Angles(0, rng:NextNumber() * 6, 0), tint(color or rgb(140, 134, 128), rng, 0.3), M.Pebble, DECO)
	end
	return m
end

-- ---------------------------------------------------------------------------
-- Volcán
-- ---------------------------------------------------------------------------

function WorldProps.lavaPool(parent: Instance, p: Vector3, radius: number)
	local m = model(parent, "Lava")
	local lava = mk(m, "Lava", CYL, Vector3.new(0.5, radius * 2, radius * 2), CFrame.new(p + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90)), rgb(255, 110, 20), M.Neon, { CanCollide = false, CastShadow = false, CanTouch = false })
	addLight(lava, rgb(255, 120, 30), 1.2, radius * 2.5)
	local fire = Instance.new("Fire")
	fire.Size = math.clamp(radius, 3, 12)
	fire.Heat = 8
	fire.Color = rgb(255, 140, 30)
	fire.SecondaryColor = rgb(255, 60, 20)
	fire.Parent = lava
	for i = 1, 6 do
		local a = i / 6 * math.pi * 2
		mk(m, "Borde", BLOCK, Vector3.new(radius * 0.7, 1.4, radius * 0.6), CFrame.new(p + Vector3.new(math.cos(a) * (radius + 0.6), 0.5, math.sin(a) * (radius + 0.6))) * CFrame.Angles(0, -a, 0), rgb(35, 30, 32), M.Basalt, DECO)
	end
	return m
end

function WorldProps.obsidian(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Obsidiana")
	for i = 1, rng:NextInteger(2, 4) do
		local h = rng:NextNumber(3, 8)
		local o = Vector3.new(rng:NextNumber(-1.5, 1.5), h / 2 - 0.5, rng:NextNumber(-1.5, 1.5))
		mk(m, "Cristal", BLOCK, Vector3.new(1.2, h, 1.2), CFrame.new(p + o) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber() * 6, rng:NextNumber(-0.3, 0.3)), rgb(25, 20, 35), M.Glass, DECO)
	end
	local glow = mk(m, "Veta", BLOCK, Vector3.new(0.3, 3, 0.3), CFrame.new(p + Vector3.new(0, 1.5, 0)), rgb(255, 90, 30), M.Neon, DECO)
	addLight(glow, rgb(255, 100, 40), 0.5, 7)
	return m
end

-- ---------------------------------------------------------------------------
-- Glaciar
-- ---------------------------------------------------------------------------

function WorldProps.pine(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Pino")
	local tiers = rng:NextInteger(3, 4)
	local scale = rng:NextNumber(0.9, 1.5)
	vcyl(m, "Tronco", 1.4 * scale, 4 * scale, p + Vector3.new(0, 2 * scale, 0), rgb(85, 60, 40), M.WoodPlanks, SOLID_SMALL)
	for i = 1, tiers do
		local d = (11 - i * 2.4) * scale
		local y = (3 + (i - 1) * 3) * scale
		vcyl(m, "Rama", d, 1.4, p + Vector3.new(0, y, 0), tint(rgb(35, 105, 75), rng, 0.2), M.Grass, DECO)
		vcyl(m, "Nieve", d * 0.78, 0.5, p + Vector3.new(0, y + 0.85, 0), rgb(245, 250, 255), M.Snow, DECO)
	end
	mk(m, "Punta", BALL, Vector3.new(1.6, 1.6, 1.6) * scale, CFrame.new(p + Vector3.new(0, (3 + tiers * 3) * scale, 0)), rgb(245, 250, 255), M.Snow, DECO)
	return m
end

function WorldProps.iceCrystal(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "CristalHielo")
	for i = 1, rng:NextInteger(2, 4) do
		local h = rng:NextNumber(4, 10)
		local c = mk(m, "Hielo", BLOCK, Vector3.new(1.6, h, 1.6), CFrame.new(p + Vector3.new(rng:NextNumber(-2, 2), h / 2 - 0.5, rng:NextNumber(-2, 2))) * CFrame.Angles(rng:NextNumber(-0.25, 0.25), rng:NextNumber() * 6, rng:NextNumber(-0.25, 0.25)), rgb(150, 220, 255), M.Ice, { CanCollide = false, CastShadow = false, CanTouch = false, Transparency = 0.25 })
		if i == 1 then
			addLight(c, rgb(150, 220, 255), 0.5, 9)
		end
	end
	return m
end

function WorldProps.snowman(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Muneco")
	local white = Color3.new(1, 1, 1)
	mk(m, "Base", BALL, Vector3.new(4, 4, 4), CFrame.new(p + Vector3.new(0, 2, 0)), white, M.Snow, SOLID_SMALL)
	mk(m, "Medio", BALL, Vector3.new(3, 3, 3), CFrame.new(p + Vector3.new(0, 5, 0)), white, M.Snow, DECO)
	mk(m, "Cabeza", BALL, Vector3.new(2.2, 2.2, 2.2), CFrame.new(p + Vector3.new(0, 7.2, 0)), white, M.Snow, DECO)
	local dir = CFrame.Angles(0, rng:NextNumber() * 6, 0)
	for _, s in { -0.4, 0.4 } do
		mk(m, "Ojo", BALL, Vector3.new(0.35, 0.35, 0.35), CFrame.new(p + Vector3.new(0, 7.5, 0)) * dir * CFrame.new(1, 0, s), rgb(20, 20, 25), M.SmoothPlastic, DECO)
	end
	mk(m, "Nariz", BLOCK, Vector3.new(1.2, 0.3, 0.3), CFrame.new(p + Vector3.new(0, 7.2, 0)) * dir * CFrame.new(1.4, 0, 0), rgb(255, 140, 30), M.Neon, DECO)
	vcyl(m, "Sombrero", 1.6, 1.4, p + Vector3.new(0, 8.6, 0), rgb(200, 40, 50), M.Fabric, DECO)
	return m
end

-- ---------------------------------------------------------------------------
-- Cielo
-- ---------------------------------------------------------------------------

function WorldProps.cloud(parent: Instance, p: Vector3, rng: Random, scale: number?)
	local m = model(parent, "Nube")
	local s = scale or 1
	local n = rng:NextInteger(4, 6)
	for i = 1, n do
		local w = rng:NextNumber(9, 16) * s
		local material = if i % 3 == 0 then M.ForceField else M.SmoothPlastic
		mk(m, "Puff", BALL, Vector3.new(w, w * 0.55, w * 0.8), CFrame.new(p + Vector3.new((i - n / 2) * 6 * s, rng:NextNumber(-1, 2) * s, rng:NextNumber(-3, 3) * s)), Color3.new(1, 1, 1), material, { CanCollide = false, CastShadow = false, CanTouch = false, Transparency = if material == M.ForceField then 0.2 else 0 })
	end
	return m
end

function WorldProps.rainbow(parent: Instance, center: Vector3, radius: number)
	local m = model(parent, "Arcoiris")
	local colors = {
		rgb(255, 70, 70), rgb(255, 150, 50), rgb(255, 230, 70), rgb(90, 220, 90), rgb(70, 170, 255), rgb(110, 90, 255), rgb(190, 90, 240),
	}
	local segments = 14
	for band, color in colors do
		local r = radius + band * 1.5
		local seg = math.pi * r / segments
		for i = 0, segments - 1 do
			local t = (i + 0.5) / segments * math.pi
			local pos = center + Vector3.new(0, math.sin(t) * r, math.cos(t) * r)
			mk(m, "Banda", BLOCK, Vector3.new(2, 1.5, seg + 0.6), CFrame.new(pos) * CFrame.Angles(-(t + math.pi / 2), 0, 0), color, M.Neon, { CanCollide = false, CastShadow = false, CanTouch = false, Transparency = 0.45 })
		end
	end
	return m
end

-- ---------------------------------------------------------------------------
-- Espacio
-- ---------------------------------------------------------------------------

function WorldProps.neonCrystal(parent: Instance, p: Vector3, rng: Random, color: Color3)
	local m = model(parent, "CristalNeon")
	for i = 1, rng:NextInteger(2, 4) do
		local h = rng:NextNumber(4, 11)
		local c = mk(m, "Cristal", BLOCK, Vector3.new(1.5, h, 1.5), CFrame.new(p + Vector3.new(rng:NextNumber(-2, 2), h / 2 - 0.5, rng:NextNumber(-2, 2))) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber() * 6, rng:NextNumber(-0.3, 0.3)), color, M.Neon, { CanCollide = false, CastShadow = false, CanTouch = false, Transparency = 0.1 })
		if i == 1 then
			addLight(c, color, 0.8, 12)
		end
	end
	return m
end

function WorldProps.asteroid(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Asteroide")
	local s = rng:NextNumber(5, 14)
	mk(m, "Roca", BALL, Vector3.new(s, s * rng:NextNumber(0.6, 0.9), s * rng:NextNumber(0.7, 1)), CFrame.new(p) * CFrame.Angles(rng:NextNumber() * 3, rng:NextNumber() * 3, 0), rgb(70, 68, 85), M.Slate, { CanCollide = false, CastShadow = false, CanTouch = false })
	if rng:NextNumber() < 0.5 then
		local vein = mk(m, "Veta", BALL, Vector3.new(s * 0.35, s * 0.35, s * 0.35), CFrame.new(p + Vector3.new(s * 0.4, s * 0.1, 0)), rgb(120, 80, 255), M.Neon, DECO)
		addLight(vein, rgb(120, 80, 255), 0.4, s)
	end
	return m
end

function WorldProps.planet(parent: Instance, p: Vector3, radius: number, color: Color3, ringColor: Color3?)
	local m = model(parent, "Planeta")
	mk(m, "Planeta", BALL, Vector3.new(radius * 2, radius * 2, radius * 2), CFrame.new(p), color, M.SmoothPlastic, DECO)
	if ringColor then
		mk(m, "Anillo", CYL, Vector3.new(0.8, radius * 3.4, radius * 3.4), CFrame.new(p) * CFrame.Angles(0, 0, math.rad(90 + 20)), ringColor, M.Neon, { CanCollide = false, CastShadow = false, CanTouch = false, Transparency = 0.5 })
	end
	return m
end

function WorldProps.star(parent: Instance, p: Vector3, size: number, color: Color3)
	return mk(parent, "Estrella", BALL, Vector3.new(size, size, size), CFrame.new(p), color, M.Neon, DECO)
end

-- ---------------------------------------------------------------------------
-- Farolas y vallas (Base de parcelas)
-- ---------------------------------------------------------------------------

function WorldProps.lamp(parent: Instance, p: Vector3, color: Color3)
	local m = model(parent, "Farola")
	vcyl(m, "Poste", 0.6, 9, p + Vector3.new(0, 4.5, 0), rgb(55, 58, 68), M.Metal, SOLID_SMALL)
	local bulb = mk(m, "Luz", BALL, Vector3.new(2, 2, 2), CFrame.new(p + Vector3.new(0, 9.5, 0)), color, M.Neon, DECO)
	addLight(bulb, color, 1, 24)
	return m
end

-- ---------------------------------------------------------------------------
-- Arco de entrada con cartel (SurfaceGui en ambas caras)
-- ---------------------------------------------------------------------------

local function signGui(face: Enum.NormalId, part: BasePart, title: string, subtitle: string, c1: Color3, c2: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(900, 240)
	gui.LightInfluence = 0
	gui.Brightness = 1.2
	gui.Parent = part

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = Color3.new(1, 1, 1)
	frame.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.2, 0)
	corner.Parent = frame
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(c1, c2)
	gradient.Rotation = 90
	gradient.Parent = frame
	local border = Instance.new("UIStroke")
	border.Color = Color3.new(1, 1, 1)
	border.Thickness = 10
	border.Parent = frame

	local function label(text, y, h, color)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromScale(0.03, y)
		l.Size = UDim2.fromScale(0.94, h)
		l.Font = Enum.Font.FredokaOne
		l.TextScaled = true
		l.Text = text
		l.TextColor3 = color
		l.Parent = frame
		local stroke = Instance.new("UIStroke")
		stroke.Color = Color3.fromRGB(20, 20, 30)
		stroke.Thickness = if h > 0.5 then 8 else 5
		stroke.Parent = l
		return l
	end
	label(title, 0.06, 0.62, Color3.new(1, 1, 1))
	label(subtitle, 0.7, 0.24, Color3.fromRGB(255, 240, 150))
end

-- cf: centro del arco en el suelo, con LookVector hacia donde mira la cara frontal del cartel.
-- theme = { Pillar, PillarMaterial, Trim } ; width = separación entre pilares.
function WorldProps.arch(parent: Instance, cf: CFrame, title: string, subtitle: string, theme, c1: Color3, c2: Color3, width: number)
	local m = model(parent, "Arco")
	local h = 15
	for _, side in { -1, 1 } do
		mk(m, "Pilar", BLOCK, Vector3.new(4, h, 4), cf * CFrame.new(side * width / 2, h / 2, 0), theme.Pillar, theme.PillarMaterial, { CastShadow = false })
		mk(m, "Base", BLOCK, Vector3.new(5.4, 1.6, 5.4), cf * CFrame.new(side * width / 2, 0.8, 0), theme.Pillar:Lerp(Color3.new(0, 0, 0), 0.25), theme.PillarMaterial, { CastShadow = false })
		local orb = mk(m, "Luz", BALL, Vector3.new(2.6, 2.6, 2.6), cf * CFrame.new(side * width / 2, h + 1.6, 0), theme.Trim, M.Neon, DECO)
		addLight(orb, theme.Trim, 1, 22)
	end
	local beam = mk(m, "Cartel", BLOCK, Vector3.new(width + 4, 8, 2.4), cf * CFrame.new(0, h - 1, 0), theme.Pillar:Lerp(Color3.new(1, 1, 1), 0.1), theme.PillarMaterial, { CastShadow = false })
	mk(m, "Franja", BLOCK, Vector3.new(width + 4.4, 0.7, 2.8), cf * CFrame.new(0, h - 5.2, 0), theme.Trim, M.Neon, DECO)
	mk(m, "FranjaSup", BLOCK, Vector3.new(width + 4.4, 0.7, 2.8), cf * CFrame.new(0, h + 3.2, 0), theme.Trim, M.Neon, DECO)
	signGui(Enum.NormalId.Front, beam, title, subtitle, c1, c2)
	signGui(Enum.NormalId.Back, beam, title, subtitle, c1, c2)
	return m
end

-- ---------------------------------------------------------------------------
-- Máquinas de entrenamiento (reconocibles). cf = centro en el suelo. theme = { Frame, FrameMat, Accent, Plate, Glow }
-- level (1-6) aumenta tamaño de discos y brillo. Devuelve el modelo.
-- ---------------------------------------------------------------------------

local function machineGui(part: BasePart, face: Enum.NormalId, text: string, color: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(300, 100)
	gui.Brightness = 2
	gui.LightInfluence = 0
	gui.Parent = part
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.TextScaled = true
	l.Text = text
	l.TextColor3 = color
	l.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.fromRGB(10, 10, 20)
	stroke.Parent = l
end

-- Banco con barra y discos
function WorldProps.bench(parent: Instance, cf: CFrame, theme, level: number, label: string)
	local m = model(parent, "BancoPesas")
	local dark = rgb(45, 48, 58)
	mk(m, "Alfombra", BLOCK, Vector3.new(13, 0.3, 11), cf * CFrame.new(0, 0.15, 0), theme.Frame:Lerp(Color3.new(0, 0, 0), 0.35), M.Fabric, { CastShadow = false })
	mk(m, "Acolchado", BLOCK, Vector3.new(8, 1.2, 3), cf * CFrame.new(0.5, 2.4, 0), theme.Accent, M.SmoothPlastic)
	for _, x in { -2.6, 3.4 } do
		mk(m, "Pata", BLOCK, Vector3.new(0.8, 1.8, 2.6), cf * CFrame.new(x, 1.2, 0), dark, M.Metal, SOLID_SMALL)
	end
	for _, z in { -2.4, 2.4 } do
		mk(m, "Soporte", BLOCK, Vector3.new(0.8, 5.2, 0.8), cf * CFrame.new(-3.4, 2.9, z), dark, M.Metal, SOLID_SMALL)
		mk(m, "Gancho", BLOCK, Vector3.new(1.4, 0.5, 0.9), cf * CFrame.new(-3.4, 5.4, z), theme.Frame, theme.FrameMat, DECO)
	end
	mk(m, "Barra", CYL, Vector3.new(11.5, 0.55, 0.55), cf * CFrame.new(-3.4, 5.9, 0) * CFrame.Angles(0, math.rad(90), 0), rgb(200, 205, 215), M.Metal, SOLID_SMALL)
	local plateD = 2.6 + level * 0.35
	for _, side in { -1, 1 } do
		for i = 1, 2 do
			local plate = mk(m, "Disco", CYL, Vector3.new(0.7, plateD - (i - 1) * 0.7, plateD - (i - 1) * 0.7), cf * CFrame.new(-3.4, 5.9, side * (3.6 + (i - 1) * 0.8)) * CFrame.Angles(0, math.rad(90), 0), if i == 1 then theme.Plate else theme.Accent, if level >= 5 and i == 2 then M.Neon else M.Metal, SOLID_SMALL)
			if level >= 5 and i == 2 then
				addLight(plate, theme.Accent, 0.6, 9)
			end
		end
		mk(m, "Tope", CYL, Vector3.new(0.5, 0.9, 0.9), cf * CFrame.new(-3.4, 5.9, side * 5.5) * CFrame.Angles(0, math.rad(90), 0), rgb(160, 165, 175), M.Metal, DECO)
	end
	local panel = mk(m, "Cartel", BLOCK, Vector3.new(4, 1.4, 0.3), cf * CFrame.new(4.5, 0.9, 4.4), theme.Frame, theme.FrameMat, DECO)
	machineGui(panel, Enum.NormalId.Back, label, Color3.new(1, 1, 1))
	return m
end

-- Saco de boxeo con soporte
function WorldProps.punchingBag(parent: Instance, cf: CFrame, theme, level: number, label: string)
	local m = model(parent, "SacoBoxeo")
	mk(m, "Base", CYL, Vector3.new(0.8, 7, 7), cf * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, 0, math.rad(90)), theme.Frame, theme.FrameMat, { CastShadow = false })
	vcyl(m, "Poste", 0.9, 11, cf.Position + Vector3.new(0, 5.9, 0), rgb(50, 54, 66), M.Metal, SOLID_SMALL)
	mk(m, "Brazo", BLOCK, Vector3.new(0.8, 0.8, 4.6), cf * CFrame.new(0, 11.4, 2.3), rgb(50, 54, 66), M.Metal, SOLID_SMALL)
	mk(m, "Cadena", CYL, Vector3.new(2.2, 0.22, 0.22), cf * CFrame.new(0, 10, 4.4) * CFrame.Angles(0, 0, math.rad(90)), rgb(190, 195, 205), M.Metal, DECO)
	local bagH = 5 + level * 0.3
	local bag = mk(m, "Saco", CYL, Vector3.new(bagH, 3.2, 3.2), cf * CFrame.new(0, 8.8 - bagH / 2, 4.4) * CFrame.Angles(0, 0, math.rad(90)), theme.Accent, M.SmoothPlastic, SOLID_SMALL)
	for _, y in { 0.28, 0.72 } do
		mk(m, "Banda", CYL, Vector3.new(0.35, 3.35, 3.35), cf * CFrame.new(0, 8.8 - bagH * (1 - y) , 4.4) * CFrame.Angles(0, 0, math.rad(90)), theme.Frame, M.Fabric, DECO)
	end
	mk(m, "Tapa", BALL, Vector3.new(3.2, 1.6, 3.2), cf * CFrame.new(0, 8.8, 4.4), theme.Accent, M.SmoothPlastic, DECO)
	if level >= 4 then
		local glow = mk(m, "Brillo", CYL, Vector3.new(0.3, 3.5, 3.5), cf * CFrame.new(0, 8.8 - bagH / 2, 4.4) * CFrame.Angles(0, 0, math.rad(90)), theme.Accent, M.Neon, DECO)
		addLight(glow, theme.Accent, 0.6, 10)
	end
	local panel = mk(m, "Cartel", BLOCK, Vector3.new(4, 1.4, 0.3), cf * CFrame.new(0, 1.1, -3.5) , theme.Frame, theme.FrameMat, DECO)
	machineGui(panel, Enum.NormalId.Front, label, Color3.new(1, 1, 1))
	bag:SetAttribute("Swing", true)
	return m
end

-- Cinta de correr
function WorldProps.treadmill(parent: Instance, cf: CFrame, theme, level: number, label: string)
	local m = model(parent, "Cinta")
	local dark = rgb(40, 42, 52)
	mk(m, "Chasis", BLOCK, Vector3.new(9.5, 1, 4.2), cf * CFrame.new(0, 0.9, 0), dark, M.Metal, { CastShadow = false })
	mk(m, "Cinta", BLOCK, Vector3.new(8.4, 0.35, 3), cf * CFrame.new(0, 1.55, 0), rgb(25, 25, 32), M.Slate, SOLID_SMALL)
	for _, z in { -1.9, 1.9 } do
		mk(m, "Barandilla", BLOCK, Vector3.new(9.2, 0.5, 0.5), cf * CFrame.new(0, 3.6, z), theme.Frame, theme.FrameMat, SOLID_SMALL)
		mk(m, "Apoyo", BLOCK, Vector3.new(0.5, 2.6, 0.5), cf * CFrame.new(-4.2, 2.4, z), dark, M.Metal, DECO)
		mk(m, "Apoyo", BLOCK, Vector3.new(0.5, 2.6, 0.5), cf * CFrame.new(3.6, 2.4, z), dark, M.Metal, DECO)
	end
	for _, x in { -4.2, 4.2 } do
		mk(m, "Rodillo", CYL, Vector3.new(3.2, 1.2, 1.2), cf * CFrame.new(x, 1.6, 0) * CFrame.Angles(0, math.rad(90), 0), theme.Plate, M.Metal, DECO)
	end
	mk(m, "ColumnaConsola", BLOCK, Vector3.new(0.7, 4, 3.2), cf * CFrame.new(-4.4, 3.2, 0), dark, M.Metal, SOLID_SMALL)
	local screen = mk(m, "Pantalla", BLOCK, Vector3.new(0.3, 1.8, 3), cf * CFrame.new(-3.95, 5.2, 0) * CFrame.Angles(0, 0, math.rad(-18)), theme.Accent, M.Neon, DECO)
	machineGui(screen, Enum.NormalId.Right, label, Color3.fromRGB(20, 20, 30))
	if level >= 3 then
		addLight(screen, theme.Accent, 0.7, 10)
	end
	for _, z in { -2.3, 2.3 } do
		mk(m, "Franja", BLOCK, Vector3.new(9.6, 0.25, 0.25), cf * CFrame.new(0, 1.3, z), theme.Accent, M.Neon, DECO)
	end
	return m
end

return WorldProps
