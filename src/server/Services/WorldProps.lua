--!nonstrict
-- Constructores de props del mapa generado por código (árboles, rocas, nubes, máquinas, arcos...).
-- Todo anclado; la decoración pequeña no proyecta sombra y el follaje no colisiona (rendimiento).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)

local WorldProps = {}

local Smooth = Enum.SurfaceType.Smooth
local M = Enum.Material
local BLOCK, BALL, CYL = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- ESTILO CARTOON: solo materiales lisos (SmoothPlastic/Plastic) y brillantes (Neon/Glass/ForceField). Cualquier otro material
-- (Slate, Grass, WoodPlanks, Marble, Metal...) se convierte en SmoothPlastic, y los colores se aclaran y saturan un poco.
local ALLOWED = {
	[M.SmoothPlastic] = true, [M.Plastic] = true, [M.Neon] = true, [M.Glass] = true, [M.ForceField] = true,
}
local function toon(material: Enum.Material): Enum.Material
	return if ALLOWED[material] then material else M.SmoothPlastic
end
local function vivid(color: Color3): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.15), math.min(1, v * 0.8 + 0.2))
end
WorldProps.toon, WorldProps.vivid = toon, vivid

-- Parte anclada genérica. opts: tabla de propiedades extra.
local function mk(parent: Instance, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, opts)
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = vivid(color)
	p.Material = toon(material)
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
	p.Color = vivid(color)
	p.Material = toon(material)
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

-- Luces de la decoración: desactivadas por defecto (Config.World.DecorLights). De día casi no se ven y cada
-- PointLight cuesta rendimiento en todos los clientes (sobre todo en móvil). Devuelve nil si están desactivadas.
local function addLight(part: BasePart, color: Color3, brightness: number, range: number)
	if not Config.World.DecorLights then
		return nil
	end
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
		vcyl(m, "Tronco", d, 3.1 * sc, center, tint(rgb(176, 120, 72), rng, 0.15), M.SmoothPlastic, if i == 1 then SOLID_SMALL else DECO)
		top = center + Vector3.new(0, 1.5 * sc, 0)
	end
	local fronds = rng:NextInteger(6, 9)
	for i = 1, fronds do
		local a = (i / fronds) * math.pi * 2 + rng:NextNumber() * 0.3
		local green = tint(if i % 2 == 0 then rgb(70, 205, 95) else rgb(110, 225, 80), rng, 0.2)
		local droop = rng:NextNumber(-0.75, -0.35)
		mk(m, "Hoja", BLOCK, Vector3.new(7 * sc, 0.25, 2.2 * sc), CFrame.new(top) * CFrame.Angles(0, a, 0) * CFrame.Angles(0, 0, droop) * CFrame.new(3.4 * sc, 0, 0), green, M.SmoothPlastic, DECO)
	end
	for i = 1, 3 do
		mk(m, "Coco", BALL, Vector3.new(1, 1, 1) * sc, CFrame.new(top + Vector3.new(math.cos(i * 2.1) * 0.8, -0.8, math.sin(i * 2.1) * 0.8)), rgb(140, 90, 55), M.SmoothPlastic, DECO)
	end
	return m
end

function WorldProps.umbrella(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Sombrilla")
	local colors = { rgb(255, 90, 90), rgb(255, 210, 60), rgb(70, 190, 255), rgb(255, 130, 200) }
	local c = colors[rng:NextInteger(1, #colors)]
	vcyl(m, "Palo", 0.4, 8, p + Vector3.new(0, 4, 0), rgb(230, 230, 230), M.SmoothPlastic, DECO)
	mk(m, "Toldo", BALL, Vector3.new(9, 5, 9), CFrame.new(p + Vector3.new(0, 8, 0)), c, M.SmoothPlastic, DECO)
	mk(m, "Toalla", BLOCK, Vector3.new(4, 0.15, 7), CFrame.new(p + Vector3.new(3.5, 0.1, 0)) * CFrame.Angles(0, rng:NextNumber(), 0), tint(c, rng, 0.3), M.SmoothPlastic, DECO)
	return m
end

function WorldProps.pier(parent: Instance, x: number, z0: number, length: number)
	local m = model(parent, "Muelle")
	for i = 0, length - 1 do
		mk(m, "Tabla", BLOCK, Vector3.new(7, 0.5, 1.9), CFrame.new(x, 0.3, z0 + i * 2), rgb(255, 196, 110), M.SmoothPlastic, { CastShadow = false })
	end
	for i = 0, length, 3 do
		for _, side in { -3.4, 3.4 } do
			vcyl(m, "Poste", 0.7, 6, Vector3.new(x + side, -1.5, z0 + i * 2), rgb(235, 140, 80), M.SmoothPlastic, SOLID_SMALL)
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

-- Árbol cartoon: tronco marrón cálido (cilindro liso) y copa de bolas verde brillante (sin colisión)
function WorldProps.jungleTree(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Arbol")
	local h = rng:NextNumber(9, 13)
	vcyl(m, "Tronco", rng:NextNumber(2, 2.8), h, p + Vector3.new(0, h / 2, 0), tint(rgb(176, 118, 70), rng, 0.15), M.SmoothPlastic, SOLID_SMALL)
	local top = p + Vector3.new(0, h, 0)
	local greens = { rgb(70, 205, 95), rgb(100, 225, 80), rgb(55, 190, 110), rgb(125, 230, 95) }
	for i = 1, 4 do
		local o = Vector3.new(rng:NextNumber(-3.5, 3.5), rng:NextNumber(-0.5, 3), rng:NextNumber(-3.5, 3.5))
		if i == 1 then
			o = Vector3.new(0, 2.5, 0)
		end
		local s = rng:NextNumber(7, 10)
		mk(m, "Copa", BALL, Vector3.new(s, s, s), CFrame.new(top + o), greens[i], M.SmoothPlastic, if i == 1 then SOLID_SMALL else DECO)
	end
	return m
end

function WorldProps.bush(parent: Instance, p: Vector3, rng: Random, color: Color3?)
	local m = model(parent, "Arbusto")
	local base = color or rgb(80, 205, 100)
	for i = 1, rng:NextInteger(3, 5) do
		local s = rng:NextNumber(1.8, 4.2)
		mk(m, "Hoja", BALL, Vector3.new(s, s * rng:NextNumber(0.6, 0.9), s * rng:NextNumber(0.85, 1.15)), CFrame.new(p + Vector3.new(rng:NextNumber(-1.6, 1.6), s * 0.3, rng:NextNumber(-1.6, 1.6))) * CFrame.Angles(0, rng:NextNumber() * 6, 0), tint(base, rng, 0.25), M.SmoothPlastic, DECO)
	end
	if rng:NextNumber() < 0.3 then -- bayas
		for _ = 1, 4 do
			mk(m, "Baya", BALL, Vector3.new(0.35, 0.35, 0.35), CFrame.new(p + Vector3.new(rng:NextNumber(-1.4, 1.4), rng:NextNumber(1.2, 2), rng:NextNumber(-1.4, 1.4))), rgb(255, 90, 120), M.SmoothPlastic, DECO)
		end
	end
	return m
end

-- Mata de hierba: varias hojas finas inclinadas (sin colisión ni sombra)
function WorldProps.grass(parent: Instance, p: Vector3, rng: Random, color: Color3?)
	local m = model(parent, "Hierba")
	local base = color or rgb(110, 225, 90)
	for _ = 1, rng:NextInteger(4, 7) do
		local h = rng:NextNumber(0.9, 2)
		local a = rng:NextNumber() * math.pi * 2
		mk(m, "Hoja", BLOCK, Vector3.new(0.14, h, 0.14), CFrame.new(p + Vector3.new(math.cos(a) * 0.35, h / 2 - 0.05, math.sin(a) * 0.35)) * CFrame.Angles(math.cos(a) * 0.3, 0, math.sin(a) * 0.3), tint(base, rng, 0.25), M.SmoothPlastic, DECO)
	end
	return m
end

-- Tronco caído (Selva / Playa: madera a la deriva)
function WorldProps.log(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Tronco")
	local len, d = rng:NextNumber(5, 9), rng:NextNumber(1, 1.7)
	local cf = CFrame.new(p + Vector3.new(0, d * 0.4, 0)) * CFrame.Angles(0, rng:NextNumber() * 6.28, rng:NextNumber(-0.08, 0.08))
	mk(m, "Tronco", CYL, Vector3.new(len, d, d), cf, tint(rgb(176, 118, 70), rng, 0.15), M.SmoothPlastic, { CastShadow = false, CanTouch = false })
	mk(m, "Musgo", BALL, Vector3.new(len * 0.45, d * 0.35, d * 0.7), cf * CFrame.new(rng:NextNumber(-1, 1), d * 0.42, 0), rgb(100, 215, 90), M.SmoothPlastic, DECO)
	return m
end

function WorldProps.flower(parent: Instance, p: Vector3, rng: Random)
	local colors = { rgb(255, 100, 150), rgb(255, 220, 60), rgb(190, 130, 255), rgb(255, 255, 255), rgb(255, 150, 60), rgb(90, 190, 255) }
	local m = model(parent, "Flor")
	vcyl(m, "Tallo", 0.2, 1.4, p + Vector3.new(0, 0.7, 0), rgb(70, 200, 90), M.SmoothPlastic, DECO)
	mk(m, "Petalos", BALL, Vector3.new(1.3, 1.3, 1.3), CFrame.new(p + Vector3.new(0, 1.6, 0)), colors[rng:NextInteger(1, #colors)], M.SmoothPlastic, DECO)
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
	local base = rng:NextNumber(1.8, 5)
	local opts = { CastShadow = false, CanTouch = false }
	-- Rocas cartoon: grupo de bolas lisas aplastadas, gris claro (el color llega aclarado por vivid)
	for i = 1, rng:NextInteger(2, 4) do
		local s = base * (1 - (i - 1) * 0.2) * rng:NextNumber(0.8, 1.1)
		local off = Vector3.new(rng:NextNumber(-1.6, 1.6), 0, rng:NextNumber(-1.6, 1.6)) * (base / 3)
		-- Parcialmente enterradas: el centro queda 0.2 s sobre el suelo, así nunca flotan
		local cf = CFrame.new(p + off + Vector3.new(0, s * 0.2, 0)) * CFrame.Angles(0, rng:NextNumber() * 6.28, 0)
		mk(m, "Piedra", BALL, Vector3.new(s * 1.3, s * 0.85, s * 1.1), cf, tint(color, rng, 0.15), M.SmoothPlastic, opts)
	end
	return m
end

-- Cantos rodados: grupito de piedras pequeñas
function WorldProps.pebbles(parent: Instance, p: Vector3, rng: Random, color: Color3?)
	local m = model(parent, "Guijarros")
	for _ = 1, rng:NextInteger(3, 6) do
		local s = rng:NextNumber(0.4, 1.1)
		mk(m, "Guijarro", BALL, Vector3.new(s * 1.2, s * 0.7, s), CFrame.new(p + Vector3.new(rng:NextNumber(-1.5, 1.5), s * 0.15, rng:NextNumber(-1.5, 1.5))) * CFrame.Angles(0, rng:NextNumber() * 6, 0), tint(color or rgb(200, 205, 215), rng, 0.2), M.SmoothPlastic, DECO)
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
		mk(m, "Borde", BLOCK, Vector3.new(radius * 0.7, 1.4, radius * 0.6), CFrame.new(p + Vector3.new(math.cos(a) * (radius + 0.6), 0.5, math.sin(a) * (radius + 0.6))) * CFrame.Angles(0, -a, 0), rgb(150, 70, 80), M.SmoothPlastic, DECO)
	end
	return m
end

function WorldProps.obsidian(parent: Instance, p: Vector3, rng: Random)
	local m = model(parent, "Obsidiana")
	for i = 1, rng:NextInteger(2, 4) do
		local h = rng:NextNumber(3, 8)
		local o = Vector3.new(rng:NextNumber(-1.5, 1.5), h / 2 - 0.5, rng:NextNumber(-1.5, 1.5))
		mk(m, "Cristal", BLOCK, Vector3.new(1.2, h, 1.2), CFrame.new(p + o) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber() * 6, rng:NextNumber(-0.3, 0.3)), rgb(140, 70, 220), M.Glass, DECO)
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
	vcyl(m, "Tronco", 1.4 * scale, 4 * scale, p + Vector3.new(0, 2 * scale, 0), rgb(176, 118, 70), M.SmoothPlastic, SOLID_SMALL)
	for i = 1, tiers do
		local d = (11 - i * 2.4) * scale
		local y = (3 + (i - 1) * 3) * scale
		vcyl(m, "Rama", d, 1.4, p + Vector3.new(0, y, 0), tint(rgb(50, 200, 140), rng, 0.15), M.SmoothPlastic, DECO)
		vcyl(m, "Nieve", d * 0.78, 0.5, p + Vector3.new(0, y + 0.85, 0), rgb(245, 250, 255), M.SmoothPlastic, DECO)
	end
	mk(m, "Punta", BALL, Vector3.new(1.6, 1.6, 1.6) * scale, CFrame.new(p + Vector3.new(0, (3 + tiers * 3) * scale, 0)), rgb(245, 250, 255), M.SmoothPlastic, DECO)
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
	mk(m, "Base", BALL, Vector3.new(4, 4, 4), CFrame.new(p + Vector3.new(0, 2, 0)), white, M.SmoothPlastic, SOLID_SMALL)
	mk(m, "Medio", BALL, Vector3.new(3, 3, 3), CFrame.new(p + Vector3.new(0, 5, 0)), white, M.SmoothPlastic, DECO)
	mk(m, "Cabeza", BALL, Vector3.new(2.2, 2.2, 2.2), CFrame.new(p + Vector3.new(0, 7.2, 0)), white, M.SmoothPlastic, DECO)
	local dir = CFrame.Angles(0, rng:NextNumber() * 6, 0)
	for _, s in { -0.4, 0.4 } do
		mk(m, "Ojo", BALL, Vector3.new(0.35, 0.35, 0.35), CFrame.new(p + Vector3.new(0, 7.5, 0)) * dir * CFrame.new(1, 0, s), rgb(20, 20, 25), M.SmoothPlastic, DECO)
	end
	mk(m, "Nariz", BLOCK, Vector3.new(1.2, 0.3, 0.3), CFrame.new(p + Vector3.new(0, 7.2, 0)) * dir * CFrame.new(1.4, 0, 0), rgb(255, 140, 30), M.Neon, DECO)
	vcyl(m, "Sombrero", 1.6, 1.4, p + Vector3.new(0, 8.6, 0), rgb(255, 70, 90), M.SmoothPlastic, DECO)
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
	mk(m, "Roca", BALL, Vector3.new(s, s * rng:NextNumber(0.6, 0.9), s * rng:NextNumber(0.7, 1)), CFrame.new(p) * CFrame.Angles(rng:NextNumber() * 3, rng:NextNumber() * 3, 0), rgb(150, 120, 235), M.SmoothPlastic, { CanCollide = false, CastShadow = false, CanTouch = false })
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
	vcyl(m, "Poste", 0.6, 9, p + Vector3.new(0, 4.5, 0), rgb(245, 245, 255), M.SmoothPlastic, SOLID_SMALL)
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

return WorldProps
