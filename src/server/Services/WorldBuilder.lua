--!nonstrict
-- Generador del mapa con Terrain (se usa solo si no existe Workspace.Zones, ver ZoneService).
-- EL MAPA ES UNA RECTA a lo largo del eje X con un camino central de Config.World.RoadWidth (40) studs de ancho:
--   Base (x 0 .. BaseLength): 2 parcelas a cada lado del camino, enfrentadas (las crea PlotService; aquí el terreno).
--   Tramos de zona (Playa, Selva, Volcán, Glaciar, Cielo, Espacio), uno tras otro: cada uno con su arco de entrada,
--   terreno/decoración a los lados y la ARENA circular de su jefe a un lado del camino, al final del tramo
--   (el lado alterna: Playa -Z, Selva +Z...). Nada bloquea la franja del camino (|z| < RoadWidth/2).
-- Cada zona tiene su material, relieve y decoración procedural con semilla fija (Random.new(seed)):
--   Playa (Sand + Water, palmeras, muelle), Selva (Grass/LeafyGrass, árboles, rocas, lianas),
--   Volcán (Basalt/CrackedLava, lava neón, volcán con humo y fuego), Glaciar (Snow/Glacier/Ice, pinos, nieve),
--   Cielo (isla de Grass flotante, nubes, islas pequeñas, arcoíris) y Espacio (Asphalt/Slate, cristales neón, estrellas).
-- La Base (parcelas) es de pasto natural; las zonas conservan su terreno temático. Todo el mapa está rodeado por una
-- cordillera continua de Terrain (WorldBuilder.buildBoundary) con el material adaptado a cada tramo, y paredes invisibles.
-- Rendimiento: todo anclado, decoración pequeña sin sombra y follaje sin colisión; cantidades moderadas.
--
-- Suelo jugable de cada zona en y = 0 (las colinas interiores solo en los bordes |z| > 34).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Props = require(script.Parent.WorldProps)

local WorldBuilder = {}

local M = Enum.Material
local terrain = Workspace.Terrain
local L = Config.World.ZoneLength
local ROAD_HALF = Config.World.RoadWidth / 2 -- medio ancho del camino (20)
local ARENA_R = Config.World.ArenaRadius
local ARENA_Z = ROAD_HALF + ARENA_R -- |z| del centro de la arena (tangente al camino)
local SEED = Config.World.Seed or 20250601

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- ---------------------------------------------------------------------------
-- Terreno: utilidades
-- ---------------------------------------------------------------------------

local function fillBox(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, material: Enum.Material)
	terrain:FillBlock(CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), Vector3.new(x1 - x0, y1 - y0, z1 - z0), material)
end

local function ball(x: number, y: number, z: number, r: number, material: Enum.Material)
	terrain:FillBall(Vector3.new(x, y, z), r, material)
end

local function cylinder(x: number, y: number, z: number, height: number, r: number, material: Enum.Material)
	terrain:FillCylinder(CFrame.new(x, y, z), height, r, material)
end

local function snap(v: number): number
	return math.floor(v / 4 + 0.5) * 4
end

-- Parche alineado a la rejilla (voxel de 4 studs) en la capa superior del suelo
local function patch(x: number, z: number, sx: number, sz: number, material: Enum.Material)
	local x0, z0 = snap(x - sx / 2), snap(z - sz / 2)
	fillBox(x0, x0 + sx, -4, 0, z0, z0 + sz, material)
end

-- Colores de los materiales de terreno (texturas más vivas y limpias)
local function paintTerrain()
	local colors = {
		[M.Grass] = rgb(106, 160, 88), [M.LeafyGrass] = rgb(78, 130, 74), [M.Sand] = rgb(228, 208, 160),
		[M.Sandstone] = rgb(212, 178, 126), [M.Basalt] = rgb(58, 52, 58), [M.CrackedLava] = rgb(232, 100, 34),
		[M.Snow] = rgb(240, 246, 252), [M.Glacier] = rgb(176, 220, 244), [M.Ice] = rgb(156, 208, 244),
		[M.Asphalt] = rgb(46, 44, 72), [M.Slate] = rgb(92, 98, 118), [M.Rock] = rgb(118, 112, 122),
		[M.Mud] = rgb(112, 82, 58), [M.Cobblestone] = rgb(146, 138, 130), [M.Limestone] = rgb(232, 218, 188),
		[M.Salt] = rgb(250, 250, 255), [M.Pavement] = rgb(186, 186, 196), [M.Ground] = rgb(130, 100, 70),
	}
	for material, color in colors do
		terrain:SetMaterialColor(material, color)
	end
	terrain.WaterColor = rgb(70, 170, 210)
	terrain.WaterTransparency = 0.75
	terrain.WaterReflectance = 0.6
	terrain.WaterWaveSize = 0.25
	terrain.WaterWaveSpeed = 14
end

-- ---------------------------------------------------------------------------
-- Temas por zona
-- ---------------------------------------------------------------------------

local THEMES = {
	Playa = {
		Emoji = "🏖️", Arena = M.Sandstone, Path = M.Limestone, Floating = false,
		Arch = { Pillar = rgb(205, 160, 100), PillarMaterial = M.WoodPlanks, Trim = rgb(60, 225, 235) },
	},
	Selva = {
		Emoji = "🌴", Arena = M.Mud, Path = M.Cobblestone, Floating = false,
		Arch = { Pillar = rgb(95, 120, 85), PillarMaterial = M.Slate, Trim = rgb(150, 255, 90) },
	},
	Volcan = {
		Emoji = "🌋", Arena = M.Rock, Path = M.Slate, Floating = false,
		Arch = { Pillar = rgb(55, 48, 52), PillarMaterial = M.Basalt, Trim = rgb(255, 120, 30) },
	},
	Glaciar = {
		Emoji = "❄️", Arena = M.Ice, Path = M.Glacier, Floating = false,
		Arch = { Pillar = rgb(190, 230, 255), PillarMaterial = M.Ice, Trim = rgb(120, 230, 255) },
	},
	Cielo = {
		Emoji = "☁️", Arena = M.Limestone, Path = M.Salt, Floating = true,
		Arch = { Pillar = rgb(245, 245, 255), PillarMaterial = M.Marble, Trim = rgb(255, 225, 100) },
	},
	Espacio = {
		Emoji = "🚀", Arena = M.Slate, Path = M.Slate, Floating = true,
		Arch = { Pillar = rgb(50, 44, 85), PillarMaterial = M.Slate, Trim = rgb(90, 255, 230) },
	},
}

-- ---------------------------------------------------------------------------
-- Contexto de zona, colinas y dispersión de decoración
-- ---------------------------------------------------------------------------

local function newContext(index: number, folder: Folder)
	local decor = Instance.new("Folder")
	decor.Name = "Decor"
	decor.Parent = folder
	local x0 = Config.getZoneX0(index)
	local side = if index % 2 == 1 then -1 else 1 -- lado del camino de la arena del jefe (alterna)
	return {
		Index = index, Zone = Config.Zones[index], Theme = THEMES[Config.Zones[index].Id],
		X0 = x0, X1 = x0 + L, XM = x0 + L / 2,
		XB = x0 + L - 50, Side = side, ArenaZ = side * ARENA_Z, -- centro de la arena del jefe
		Rng = Random.new(SEED + index * 7919), Hills = {}, Decor = decor, Folder = folder,
	}
end

-- Colina de terreno (relieve) y registro para calcular la altura del suelo
local function hill(ctx, x: number, z: number, r: number, material: Enum.Material, lift: number?)
	local cy = -r * (lift or 0.55)
	ball(x, cy, z, r, material)
	table.insert(ctx.Hills, { X = x, Z = z, R = r, CY = cy })
end

local function groundY(ctx, x: number, z: number): number
	local y = 0
	for _, h in ctx.Hills do
		local d2 = (x - h.X) ^ 2 + (z - h.Z) ^ 2
		if d2 < h.R * h.R then
			y = math.max(y, h.CY + math.sqrt(h.R * h.R - d2))
		end
	end
	return y
end

-- ¿Se puede decorar aquí? Evita el camino (|z| < ROAD_HALF + 4), el arco de entrada, la arena del jefe y (Playa) el mar.
local function isClear(ctx, x: number, z: number): boolean
	if math.abs(z) < ROAD_HALF + 4 then
		return false
	end
	local dx, dz = x - ctx.XB, z - ctx.ArenaZ
	if dx * dx + dz * dz < (ARENA_R + 8) ^ 2 then
		return false
	end
	if math.abs(x - ctx.X0) < 12 and math.abs(z) < 36 then
		return false
	end
	if ctx.Zone.Id == "Playa" and z > 54 then
		return false
	end
	return true
end

-- Altura real del terreno en (x, z) con un raycast hacia abajo (solo Terrain). Devuelve nil si no hay suelo
-- (vacío bajo las islas flotantes) o si lo que hay es agua: así no queda decoración flotando ni bajo el mar.
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.IgnoreWater = false

local function terrainY(x: number, z: number): number?
	rayParams.FilterDescendantsInstances = { terrain }
	local result = Workspace:Raycast(Vector3.new(x, 150, z), Vector3.new(0, -300, 0), rayParams)
	if not result or result.Material == M.Water then
		return nil
	end
	return result.Position.Y
end

-- Llama fn(Vector3 suelo) en `count` posiciones libres. zMin/zMax limitan |z| (por defecto la zona jugable).
-- La altura sale del terreno real (raycast); si por algún motivo no hay hit se descarta el punto.
local function scatter(ctx, count: number, fn, zAbsMin: number?, zAbsMax: number?)
	local rng = ctx.Rng
	local placed, tries = 0, 0
	local fallback = false -- si el raycast nunca acierta (terreno aún sin consultar) se usa la altura analítica
	while placed < count and tries < count * 16 do
		tries += 1
		if tries == 30 and placed == 0 then
			fallback = true
		end
		local x = rng:NextNumber(ctx.X0 + 4, ctx.X1 - 4)
		local zAbs = rng:NextNumber(math.max(zAbsMin or 8, ROAD_HALF + 4), math.max(zAbsMax or 56, ROAD_HALF + 5))
		local z = if rng:NextNumber() < 0.5 then -zAbs else zAbs
		if isClear(ctx, x, z) then
			local y = if fallback then groundY(ctx, x, z) else terrainY(x, z)
			if y then
				placed += 1
				fn(Vector3.new(x, y, z))
			end
		end
	end
end

-- Colinas exteriores (muro natural a ambos lados) con material y tapa opcionales
local function outerHills(ctx, count: number, rMin: number, rMax: number, material: Enum.Material, capMaterial: Enum.Material?)
	local rng = ctx.Rng
	for i = 1, count do
		local r = rng:NextNumber(rMin, rMax)
		local x = rng:NextNumber(ctx.X0 + r, ctx.X1 - r)
		local side = if i % 2 == 0 then 1 else -1
		local z = side * (62 + r * 0.55)
		ball(x, -r * 0.4, z, r, material)
		if capMaterial then
			local capR = r * 0.5
			ball(x, r * 0.6 - capR * 0.35, z, capR, capMaterial)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Suelo por zona
-- ---------------------------------------------------------------------------

local function groundPlaya(ctx)
	local x0, x1 = ctx.X0, ctx.X1
	fillBox(x0, x1, -8, 0, -100, 60, M.Sand)
	fillBox(x0, x1, -8, -2, 60, 64, M.Sand) -- rampa de la orilla (el mar queda a +Z; la arena del jefe a -Z)
	fillBox(x0, x1, -8, -4, 64, 200, M.Sand) -- fondo marino
	fillBox(x0, x1, -4, -1, 64, 200, M.Water)
	local rng = ctx.Rng
	for _ = 1, 26 do -- manchas de arenisca
		patch(rng:NextNumber(x0 + 8, x1 - 8), rng:NextNumber(-96, 56), 8, 8, M.Sandstone)
	end
	for _ = 1, 8 do -- rocas de la orilla
		local x = rng:NextNumber(x0 + 10, x1 - 10)
		ball(x, -2, rng:NextNumber(62, 72), rng:NextNumber(3, 6), M.Rock)
	end
end

local function groundSelva(ctx)
	local rng = ctx.Rng
	fillBox(ctx.X0, ctx.X1, -8, 0, -100, 100, M.Grass)
	for _ = 1, 34 do
		patch(rng:NextNumber(ctx.X0 + 8, ctx.X1 - 8), rng:NextNumber(-96, 96), 8, 8, M.LeafyGrass)
	end
	for _ = 1, 10 do
		patch(rng:NextNumber(ctx.X0 + 8, ctx.X1 - 8), rng:NextNumber(-90, 90), 8, 8, M.Mud)
	end
	outerHills(ctx, 8, 14, 26, M.Grass)
	outerHills(ctx, 6, 10, 18, M.LeafyGrass)
	for _ = 1, 3 do
		hill(ctx, rng:NextNumber(ctx.X0 + 40, ctx.X1 - 60), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(46, 56), rng:NextNumber(8, 12), M.LeafyGrass)
	end
	for _ = 1, 6 do -- afloramientos de roca
		ball(rng:NextNumber(ctx.X0 + 10, ctx.X1 - 10), -1, (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(60, 90), rng:NextNumber(4, 7), M.Rock)
	end
end

local function groundVolcan(ctx)
	local rng = ctx.Rng
	local x0, x1 = ctx.X0, ctx.X1
	fillBox(x0, x1, -8, 0, -100, 100, M.Basalt)
	for _ = 1, 26 do
		patch(rng:NextNumber(x0 + 8, x1 - 8), rng:NextNumber(-96, 96), 8, 8, if rng:NextNumber() < 0.6 then M.Slate else M.Rock)
	end
	-- ríos de lava agrietada (decorativos, a los lados del camino)
	for _, side in { -1, 1 } do
		for x = x0 + 8, x1 - 8, 8 do
			patch(x, side * (46 + 6 * math.sin(x / 17 + side)), 8, 12, M.CrackedLava)
		end
	end
	outerHills(ctx, 8, 14, 26, M.Basalt)
	for _ = 1, 3 do
		hill(ctx, rng:NextNumber(x0 + 40, x1 - 70), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(52, 58), rng:NextNumber(7, 11), M.Basalt)
	end

	-- Volcán grande (pila de discos) con cráter y lava
	local vx, vz = x0 + 120, 92 -- (la arena del jefe del Volcán está en -Z)
	for i = 0, 9 do
		cylinder(vx, -2 + i * 4, vz, 4.2, 38 - i * 3.4, M.Basalt)
	end
	cylinder(vx, 34, vz, 10, 9, Enum.Material.Air)
	ball(vx, 27, vz, 8, M.CrackedLava)
	for i = 0, 3 do -- vetas de lava por la ladera
		patch(vx - 12 - i * 8, vz + 6 + i * 4, 4, 4, M.CrackedLava)
	end
	-- Segundo volcán, más pequeño
	local wx, wz = x0 + 40, -92
	for i = 0, 6 do
		cylinder(wx, -2 + i * 4, wz, 4.2, 22 - i * 2.8, M.Basalt)
	end
	cylinder(wx, 22, wz, 8, 5, Enum.Material.Air)
	ball(wx, 17, wz, 5, M.CrackedLava)
	ctx.Volcanoes = { Vector3.new(vx, 34, vz), Vector3.new(wx, 24, wz) }
end

local function groundGlaciar(ctx)
	local rng = ctx.Rng
	local x0, x1 = ctx.X0, ctx.X1
	fillBox(x0, x1, -8, 0, -100, 100, M.Snow)
	for _ = 1, 16 do
		patch(rng:NextNumber(x0 + 8, x1 - 8), rng:NextNumber(-96, 96), 8, 8, M.Glacier)
	end
	fillBox(x0 + 44, x0 + 80, -4, 0, 28, 52, M.Ice) -- lago helado
	fillBox(x0 + 120, x0 + 148, -4, 0, -52, -32, M.Ice)
	outerHills(ctx, 7, 18, 30, M.Rock, M.Snow) -- montañas nevadas
	outerHills(ctx, 5, 10, 16, M.Snow)
	for _ = 1, 5 do
		hill(ctx, rng:NextNumber(x0 + 20, x1 - 60), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(46, 56), rng:NextNumber(8, 12), M.Snow)
	end
end

-- Isla flotante: suelo de Grass/Asphalt con la parte inferior de roca
local function floatingGround(ctx, top: Enum.Material, under: Enum.Material, patchA: Enum.Material, patchB: Enum.Material)
	local rng = ctx.Rng
	local x0, x1 = ctx.X0, ctx.X1
	fillBox(x0, x1, -8, 0, -72, 72, top)
	for _ = 1, 24 do
		patch(rng:NextNumber(x0 + 8, x1 - 8), rng:NextNumber(-66, 66), 8, 8, if rng:NextNumber() < 0.5 then patchA else patchB)
	end
	for x = x0 + 20, x1 - 20, 36 do -- bajos rocosos
		local r = rng:NextNumber(22, 34)
		ball(x + rng:NextNumber(-8, 8), -8 - r + 2, rng:NextNumber(-18, 18), r, under)
	end
	for i = 1, 6 do
		local r = rng:NextNumber(10, 16)
		ball(rng:NextNumber(x0 + 10, x1 - 10), -8 - r, (if i % 2 == 0 then 1 else -1) * rng:NextNumber(40, 60), r, under)
	end
end

local function groundCielo(ctx)
	floatingGround(ctx, M.Grass, M.Rock, M.LeafyGrass, M.Grass)
	local rng = ctx.Rng
	-- Islas pequeñas flotantes alrededor
	ctx.SmallIslands = {}
	for i = 1, 5 do
		local r = rng:NextNumber(8, 12)
		local x = ctx.X0 + 20 + (i - 1) * 38 + rng:NextNumber(-8, 8)
		local z = (if i % 2 == 0 then 1 else -1) * rng:NextNumber(88, 112)
		local y = rng:NextNumber(10, 34)
		ball(x, y, z, r, M.Grass)
		ball(x, y - r * 0.9, z, r * 0.8, M.Rock)
		ball(x, y - r * 1.7, z, r * 0.5, M.Rock)
		ball(x, y - r * 2.2, z, r * 0.25, M.Slate)
		table.insert(ctx.SmallIslands, Vector3.new(x, y + r, z))
	end
end

local function groundEspacio(ctx)
	floatingGround(ctx, M.Asphalt, M.Slate, M.Slate, M.Basalt)
	local rng = ctx.Rng
	ctx.SmallIslands = {}
	for i = 1, 4 do
		local r = rng:NextNumber(8, 12)
		local x = ctx.X0 + 25 + (i - 1) * 45 + rng:NextNumber(-8, 8)
		local z = (if i % 2 == 0 then 1 else -1) * rng:NextNumber(90, 115)
		local y = rng:NextNumber(8, 40)
		ball(x, y, z, r, M.Slate)
		ball(x, y - r * 0.9, z, r * 0.7, M.Basalt)
		ball(x, y - r * 1.6, z, r * 0.4, M.Slate)
		table.insert(ctx.SmallIslands, Vector3.new(x, y + r, z))
	end
	-- Extensión este (isla final)
	if ctx.Index == #Config.Zones then
		fillBox(ctx.X1, ctx.X1 + 60, -8, 0, -72, 72, M.Asphalt)
		ball(ctx.X1 + 30, -34, 0, 28, M.Slate)
	end
end

local GROUND = {
	Playa = groundPlaya, Selva = groundSelva, Volcan = groundVolcan,
	Glaciar = groundGlaciar, Cielo = groundCielo, Espacio = groundEspacio,
}

-- ---------------------------------------------------------------------------
-- Decoración por zona
-- ---------------------------------------------------------------------------

local function decorPlaya(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	scatter(ctx, 26, function(p) Props.palm(decor, p, rng) end, 8, 56)
	scatter(ctx, 6, function(p) Props.umbrella(decor, p, rng) end, 10, 32)
	scatter(ctx, 9, function(p) Props.rock(decor, p, rng, rgb(150, 145, 150)) end, 8, 56)
	scatter(ctx, 8, function(p) Props.bush(decor, p, rng, rgb(84, 134, 80)) end, 14, 56)
	scatter(ctx, 30, function(p) Props.grass(decor, p, rng, rgb(150, 160, 96)) end, 8, 56)
	scatter(ctx, 10, function(p) Props.pebbles(decor, p, rng, rgb(190, 176, 150)) end, 8, 56)
	scatter(ctx, 4, function(p) Props.log(decor, p, rng) end, 10, 50)
	Props.pier(decor, ctx.X0 + 120, 60, 14)
	for _ = 1, 8 do
		Props.buoy(decor, Vector3.new(rng:NextNumber(ctx.X0 + 10, ctx.X1 - 10), -0.5, rng:NextNumber(80, 130)))
	end
end

local function decorSelva(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	scatter(ctx, 30, function(p) Props.jungleTree(decor, p, rng) end, 14, 58)
	scatter(ctx, 18, function(p) Props.jungleTree(decor, p + Vector3.new(0, -1, 0), rng) end, 62, 92)
	scatter(ctx, 24, function(p) Props.bush(decor, p, rng) end, 9, 58)
	scatter(ctx, 22, function(p) Props.flower(decor, p, rng) end, 9, 50)
	scatter(ctx, 9, function(p) Props.mushroom(decor, p, rng) end, 12, 56)
	scatter(ctx, 12, function(p) Props.rock(decor, p, rng, rgb(110, 118, 105)) end, 9, 58)
	scatter(ctx, 50, function(p) Props.grass(decor, p, rng) end, 9, 58)
	scatter(ctx, 6, function(p) Props.log(decor, p, rng) end, 10, 56)
	scatter(ctx, 8, function(p) Props.pebbles(decor, p, rng) end, 9, 56)
	-- Ruinas ancestrales en el borde exterior de la arena del jefe (la mitad lejana al camino)
	for i = 1, 5 do
		local a = math.rad(20 + (i - 1) * 35)
		local h = rng:NextNumber(8, 14)
		local px, pz = ctx.XB + math.cos(a) * (ARENA_R + 5), ctx.ArenaZ + ctx.Side * math.sin(a) * (ARENA_R + 5)
		Props.part(decor, "Ruina", Enum.PartType.Block, Vector3.new(2.6, h, 2.6), CFrame.new(px, h / 2, pz) * CFrame.Angles(0, rng:NextNumber() * 3, rng:NextNumber(-0.06, 0.06)), rgb(120, 130, 112), M.Slate, { CastShadow = false })
	end
end

local function decorVolcan(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	scatter(ctx, 6, function(p) Props.lavaPool(decor, p, rng:NextNumber(3.5, 6.5)) end, 30, 54)
	scatter(ctx, 14, function(p) Props.obsidian(decor, p, rng) end, 10, 56)
	scatter(ctx, 22, function(p) Props.rock(decor, p, rng, rgb(55, 48, 52), M.Basalt) end, 9, 58)
	-- Humo y fuego en los volcanes
	for i, top in ctx.Volcanoes or {} do
		local anchor = Props.part(decor, "Crater", Enum.PartType.Ball, Vector3.new(2, 2, 2), CFrame.new(top + Vector3.new(0, 2, 0)), rgb(255, 120, 30), M.Neon, { CanCollide = false, CastShadow = false, Transparency = 0.2 })
		Props.addLight(anchor, rgb(255, 110, 30), 2, 60)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(rgb(90, 85, 90), rgb(40, 38, 42))
		smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 8), NumberSequenceKeypoint.new(1, 28) })
		smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
		smoke.Lifetime = NumberRange.new(7, 10)
		smoke.Speed = NumberRange.new(10, 16)
		smoke.Rate = if i == 1 then 8 else 5
		smoke.SpreadAngle = Vector2.new(15, 15)
		smoke.EmissionDirection = Enum.NormalId.Top
		smoke.Parent = anchor
		local embers = Instance.new("ParticleEmitter")
		embers.Color = ColorSequence.new(rgb(255, 190, 60), rgb(255, 80, 20))
		embers.LightEmission = 1
		embers.Size = NumberSequence.new(0.8, 0)
		embers.Lifetime = NumberRange.new(2, 4)
		embers.Speed = NumberRange.new(14, 24)
		embers.Rate = 10
		embers.SpreadAngle = Vector2.new(30, 30)
		embers.Acceleration = Vector3.new(0, -12, 0)
		embers.EmissionDirection = Enum.NormalId.Top
		embers.Parent = anchor
	end
end

local function decorGlaciar(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	scatter(ctx, 40, function(p) Props.pine(decor, p, rng) end, 12, 58)
	scatter(ctx, 14, function(p) Props.pine(decor, p + Vector3.new(0, -1, 0), rng) end, 62, 92)
	scatter(ctx, 5, function(p) Props.snowman(decor, p, rng) end, 12, 50)
	scatter(ctx, 14, function(p) Props.iceCrystal(decor, p, rng) end, 10, 56)
	scatter(ctx, 8, function(p) Props.rock(decor, p, rng, rgb(150, 160, 175)) end, 9, 58)
	scatter(ctx, 8, function(p) Props.pebbles(decor, p, rng, rgb(150, 156, 166)) end, 9, 56)
	scatter(ctx, 14, function(p)
		local s = rng:NextNumber(3, 6)
		Props.part(decor, "Nieve", Enum.PartType.Ball, Vector3.new(s * 1.6, s * 0.7, s * 1.4), CFrame.new(p + Vector3.new(0, 0.2, 0)), Color3.new(1, 1, 1), M.Snow, { CanCollide = false, CastShadow = false })
	end, 9, 58)
end

local function decorCielo(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	scatter(ctx, 16, function(p) Props.bush(decor, p, rng, rgb(116, 184, 134)) end, 9, 62)
	scatter(ctx, 40, function(p) Props.grass(decor, p, rng, rgb(124, 180, 120)) end, 9, 62)
	scatter(ctx, 28, function(p) Props.flower(decor, p, rng) end, 9, 62)
	for _ = 1, 10 do -- nubes altas
		Props.cloud(decor, Vector3.new(rng:NextNumber(ctx.X0, ctx.X1), rng:NextNumber(22, 46), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(45, 110)), rng, rng:NextNumber(0.9, 1.6))
	end
	for _ = 1, 12 do -- mar de nubes bajo la isla
		Props.cloud(decor, Vector3.new(rng:NextNumber(ctx.X0 - 20, ctx.X1 + 20), rng:NextNumber(-22, -8), rng:NextNumber(-110, 110)), rng, rng:NextNumber(1.4, 2.4))
	end
	for _, top in ctx.SmallIslands or {} do -- islas flotantes con árbol
		Props.jungleTree(decor, top + Vector3.new(0, -0.5, 0), rng)
		Props.bush(decor, top + Vector3.new(4, -0.5, 2), rng, rgb(116, 184, 134))
	end
	Props.rainbow(decor, Vector3.new(ctx.X0 + 135, 0, 0), 28)
	-- Columnas de mármol
	for _, z in { -34, 34 } do
		Props.part(decor, "Columna", Enum.PartType.Cylinder, Vector3.new(14, 3, 3), CFrame.new(ctx.XM + 30, 7, z) * CFrame.Angles(0, 0, math.rad(90)), rgb(245, 245, 255), M.Marble, { CastShadow = false })
		local top = Props.part(decor, "Capitel", Enum.PartType.Ball, Vector3.new(3.4, 3.4, 3.4), CFrame.new(ctx.XM + 30, 15, z), rgb(255, 225, 100), M.Neon, { CanCollide = false, CastShadow = false })
		Props.addLight(top, rgb(255, 225, 100), 1, 18)
	end
end

local function decorEspacio(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	local neon = { rgb(90, 255, 230), rgb(190, 110, 255), rgb(255, 90, 200), rgb(100, 160, 255) }
	scatter(ctx, 18, function(p) Props.neonCrystal(decor, p, rng, neon[rng:NextInteger(1, #neon)]) end, 10, 64)
	scatter(ctx, 10, function(p) Props.rock(decor, p, rng, rgb(70, 66, 92), M.Slate) end, 9, 64)
	for _ = 1, 20 do -- asteroides flotantes
		Props.asteroid(decor, Vector3.new(rng:NextNumber(ctx.X0 - 20, ctx.X1 + 20), rng:NextNumber(8, 70), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(90, 150)), rng)
	end
	for _, top in ctx.SmallIslands or {} do
		Props.neonCrystal(decor, top, rng, neon[rng:NextInteger(1, #neon)])
	end
	-- Venas de neón en el suelo (a lo largo del camino y cruzadas)
	for _, z in { -14, 14 } do
		Props.part(decor, "Vena", Enum.PartType.Block, Vector3.new(L - 20, 0.25, 0.8), CFrame.new(ctx.XM, 0.14, z), rgb(90, 255, 230), M.Neon, { CanCollide = false, CastShadow = false })
	end
	for x = ctx.X0 + 40, ctx.X1 - 30, 30 do
		Props.part(decor, "Vena", Enum.PartType.Block, Vector3.new(0.8, 0.25, 40), CFrame.new(x, 0.14, 0), rgb(190, 110, 255), M.Neon, { CanCollide = false, CastShadow = false })
	end
	-- Estrellas y planeta
	for _ = 1, 110 do
		local a, b = rng:NextNumber(0, math.pi * 2), rng:NextNumber(0.15, 1.2)
		local radius = rng:NextNumber(260, 380)
		Props.star(decor, Vector3.new(ctx.XM + math.cos(a) * radius, 40 + math.sin(b) * radius * 0.7, math.sin(a) * radius), rng:NextNumber(0.8, 2.6), if rng:NextNumber() < 0.7 then Color3.new(1, 1, 1) else rgb(255, 235, 150))
	end
	Props.planet(decor, Vector3.new(ctx.XM + 60, 130, -230), 46, rgb(150, 90, 220), rgb(255, 180, 255))
	Props.planet(decor, Vector3.new(ctx.XM - 120, 90, 240), 22, rgb(70, 160, 240), nil)
end

local DECOR = {
	Playa = decorPlaya, Selva = decorSelva, Volcan = decorVolcan,
	Glaciar = decorGlaciar, Cielo = decorCielo, Espacio = decorEspacio,
}

-- ---------------------------------------------------------------------------
-- Camino, arco, pad de inicio y arena del jefe
-- ---------------------------------------------------------------------------

local function invisiblePart(name: string, size: Vector3, position: Vector3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Position = position
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

-- Camino recto de RoadWidth studs (terreno) con bordillos de neón y línea central discontinua (sin colisión)
local function buildPath(ctx)
	fillBox(ctx.X0, ctx.X1, -4, 0, -ROAD_HALF, ROAD_HALF, ctx.Theme.Path)
	local trim = ctx.Theme.Arch.Trim
	local flat = { CanCollide = false, CastShadow = false, CanTouch = false }
	for _, side in { -1, 1 } do
		Props.part(ctx.Decor, "Bordillo", Enum.PartType.Block, Vector3.new(L - 8, 0.2, 0.6), CFrame.new(ctx.XM, 0.1, side * (ROAD_HALF - 0.3)), trim, M.Neon, flat)
	end
	for x = ctx.X0 + 16, ctx.X1 - 16, 20 do
		Props.part(ctx.Decor, "LineaCentral", Enum.PartType.Block, Vector3.new(8, 0.12, 0.6), CFrame.new(x, 0.08, 0), Color3.new(1, 1, 1), M.SmoothPlastic, flat)
	end
end

-- Arco de entrada del tramo, a lo ancho del camino (pilares fuera de la calzada)
local function buildArch(ctx)
	local zone, theme = ctx.Zone, ctx.Theme
	local c1 = zone.Color:Lerp(Color3.new(1, 1, 1), 0.25)
	local c2 = zone.Color:Lerp(Color3.new(0, 0, 0), 0.35)
	local cf = CFrame.lookAt(Vector3.new(ctx.X0 + 4, 0, 0), Vector3.new(ctx.X0 - 100, 0, 0)) -- el cartel mira hacia -X
	Props.arch(ctx.Decor, cf, theme.Emoji .. " " .. zone.Name:upper(), "Recomendado: " .. NumberFormat.format(zone.RecommendedStrength) .. " de Fuerza", theme.Arch, c1, c2, Config.World.RoadWidth + 6)
end

-- Pad de teletransporte/inicio (Marble + anillo de neón), plano y sin colisión (no bloquea el camino)
local function buildStartPad(ctx, position: Vector3)
	local flat = { CanCollide = false, CastShadow = false }
	Props.part(ctx.Decor, "Pad", Enum.PartType.Cylinder, Vector3.new(0.2, 11, 11), CFrame.new(position.X, 0.12, position.Z) * CFrame.Angles(0, 0, math.rad(90)), rgb(240, 240, 250), M.Marble, flat)
	local ring = Props.part(ctx.Decor, "AnilloPad", Enum.PartType.Cylinder, Vector3.new(0.1, 12.4, 12.4), CFrame.new(position.X, 0.06, position.Z) * CFrame.Angles(0, 0, math.rad(90)), ctx.Theme.Arch.Trim, M.Neon, flat)
	Props.addLight(ring, ctx.Theme.Arch.Trim, 0.8, 16)
end

-- Arena circular del jefe: disco de terreno a un lado del camino (tangente a la calzada, unida por un tramo corto),
-- con el relieve previo despejado, aro de luces de neón y farolas en la mitad lejana.
local function buildArena(ctx)
	local ax, az = ctx.XB, ctx.ArenaZ
	cylinder(ax, 15, az, 30, ARENA_R + 2, Enum.Material.Air) -- despeja colinas/volcanes que se solapen
	cylinder(ax, -2, az, 4, ARENA_R, ctx.Theme.Arena)
	local z0, z1 = ctx.Side * (ROAD_HALF - 2), ctx.Side * (ROAD_HALF + 4)
	fillBox(ax - 8, ax + 8, -4, 0, math.min(z0, z1), math.max(z0, z1), ctx.Theme.Path) -- conexión con el camino
	local trim = ctx.Theme.Arch.Trim
	for i = 0, 23 do
		local a = i / 24 * math.pi * 2
		local px, pz = ax + math.cos(a) * (ARENA_R - 1), az + math.sin(a) * (ARENA_R - 1)
		if math.abs(pz) > ROAD_HALF + 1 then -- sin luces sobre la entrada desde el camino
			Props.part(ctx.Decor, "ArenaLuz", Enum.PartType.Block, Vector3.new(1.4, 0.4, 1.4), CFrame.new(px, 0.2, pz), trim, M.Neon, { CanCollide = false, CastShadow = false, CanTouch = false })
		end
	end
	for i = 0, 6 do
		local a = i / 6 * math.pi
		Props.lamp(ctx.Decor, Vector3.new(ax + math.cos(a) * (ARENA_R + 1), 0, az + ctx.Side * math.sin(a) * (ARENA_R + 1)), trim)
	end
end

-- ---------------------------------------------------------------------------
-- API
-- ---------------------------------------------------------------------------

local painted = false

-- Genera el tramo de la zona `index` dentro de `folder` (Workspace.Zones/<Id>). Crea Platform (invisible), Start y
-- BossSpawn (centro de la arena del jefe), contrato de ZoneService/BossService.
function WorldBuilder.populateZone(index: number, folder: Folder)
	if not painted then
		painted = true
		paintTerrain()
	end
	local ctx = newContext(index, folder)
	GROUND[ctx.Zone.Id](ctx)
	buildPath(ctx)
	buildArena(ctx)

	invisiblePart("Platform", Vector3.new(L, 2, Config.World.ZoneWidth), Vector3.new(ctx.XM, -1, 0), folder)
	local start = invisiblePart("Start", Vector3.new(4, 1, 4), Vector3.new(ctx.X0 + 25, 0.5, 0), folder)
	invisiblePart("BossSpawn", Vector3.new(4, 1, 4), Vector3.new(ctx.XB, 0, ctx.ArenaZ), folder)

	buildStartPad(ctx, start.Position)
	buildArch(ctx)
	DECOR[ctx.Zone.Id](ctx)
end

-- Transiciones suaves: parches del material de la zona vecina a ambos lados de cada frontera (fuera del camino)
function WorldBuilder.buildTransitions()
	local rng = Random.new(SEED + 31337)
	local function groundOf(zoneId: string): Enum.Material
		return ({
			Playa = M.Sand, Selva = M.Grass, Volcan = M.Basalt, Glaciar = M.Snow, Cielo = M.Grass, Espacio = M.Asphalt,
		})[zoneId]
	end
	local function randomZ(zMax: number): number
		return (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(ROAD_HALF + 4, zMax)
	end
	for i = 1, #Config.Zones - 1 do
		local a, b = Config.Zones[i], Config.Zones[i + 1]
		local xb = Config.getZoneX0(i + 1)
		local zMax = if a.Id == "Playa" then 56 else 66
		for _ = 1, 22 do
			local off = rng:NextNumber(0, 22) * rng:NextNumber(0.3, 1)
			patch(xb - off, randomZ(zMax), 8, 8, groundOf(b.Id))
			local off2 = rng:NextNumber(0, 22) * rng:NextNumber(0.3, 1)
			patch(xb + off2, randomZ(zMax), 8, 8, groundOf(a.Id))
		end
	end
end

-- Cordillera continua que rodea TODO el mapa (Base + zonas) y paredes invisibles. Se llama una vez, tras generar las
-- zonas. La zona jugable es x in [BOUNDS.XMin, BOUNDS.XMax], |z| <= 100. Cada "pico" es una FillBall grande (Rock/Slate)
-- con lóbulos más pequeños y cima de Grass o Snow según la altura; los centros quedan a 0.92 r del límite, así la base toca
-- el suelo jugable sin cubrir el camino (a lo sumo un voladizo de ~8 studs a gran altura, fuera de la zona jugable).
local BOUNDS_Z = 100
local WALL_Z = 96 -- las paredes invisibles quedan algo dentro del pasto, antes de cualquier voladizo

function WorldBuilder.buildBoundary(parent: Instance)
	local rng = Random.new(SEED + 777)
	local xMin = -40
	local xMax = Config.getZoneX0(#Config.Zones + 1) + 60 -- incluye la isla final del Espacio

	-- (px, pz) = punto del límite; (nx, nz) = normal hacia fuera; (tx, tz) = tangente
	-- Materiales de la montaña según la X del tramo: { cuerpo A, cuerpo B, cima baja, pie de monte, nieve en picos }
	local function mats(x: number)
		if x < Config.World.BaseLength then
			return { M.Rock, M.Slate, M.Grass, M.Grass, true }
		end
		local id = Config.Zones[Config.getZoneIndexAtX(x)].Id
		if id == "Playa" then
			return { M.Sandstone, M.Limestone, M.Sand, M.Sand, false }
		elseif id == "Selva" then
			return { M.Rock, M.Slate, M.LeafyGrass, M.LeafyGrass, false }
		elseif id == "Volcan" then
			return { M.Basalt, M.Rock, M.Basalt, M.Basalt, false }
		elseif id == "Glaciar" then
			return { M.Rock, M.Glacier, M.Snow, M.Snow, true }
		elseif id == "Cielo" then
			return { M.Rock, M.Limestone, M.Grass, M.Grass, true }
		end
		return { M.Slate, M.Basalt, M.Slate, M.Asphalt, false }
	end

	local function peak(px: number, pz: number, nx: number, nz: number, tx: number, tz: number, r: number)
		local mt = mats(px + nx * r * 0.92 + 0) -- la X del centro decide el material
		local cy = r * 0.35
		local cx, cz = px + nx * r * 0.92, pz + nz * r * 0.92
		ball(cx, cy, cz, r, if rng:NextNumber() < 0.5 then mt[1] else mt[2])
		for _ = 1, 2 do -- lóbulos irregulares sobre el cuerpo principal
			local sr = r * rng:NextNumber(0.3, 0.45)
			local off = rng:NextNumber(-0.5, 0.5) * r
			local out = rng:NextNumber(0, 0.4) * r
			local lx, lz = cx + tx * off + nx * out, cz + tz * off + nz * out
			local ly = cy + r * rng:NextNumber(0.5, 0.7)
			ball(lx, ly, lz, sr, if rng:NextNumber() < 0.5 then mt[1] else mt[2])
			local top = ly + sr
			if top > 150 and mt[5] then
				ball(lx, ly + sr * 0.35, lz, sr * 0.7, M.Snow) -- nieve en los picos más altos
			elseif rng:NextNumber() < 0.35 then
				ball(lx, ly + sr * 0.3, lz, sr * 0.6, mt[3]) -- cima del material del tramo
			end
		end
		-- Pie de monte de pasto (colinas bajas y suaves delante de la pared)
		local fr = rng:NextNumber(16, 28)
		ball(px + nx * fr * 0.7 + tx * rng:NextNumber(-20, 20), -fr * 0.45, pz + nz * fr * 0.7 + tz * rng:NextNumber(-20, 20), fr, mt[4])
	end

	-- Lados norte y sur (se extienden hasta pasar las esquinas)
	for _, side in { -1, 1 } do
		local x = xMin - 130
		while x < xMax + 130 do
			local r = rng:NextNumber(80, 120)
			peak(x, side * BOUNDS_Z, 0, side, 1, 0, r)
			x += r * 0.9
		end
	end
	-- Extremos oeste (x = xMin) y este (x = xMax)
	for _, end_ in { -1, 1 } do
		local z = -BOUNDS_Z
		while z < BOUNDS_Z do
			local r = rng:NextNumber(80, 120)
			peak(if end_ < 0 then xMin else xMax, z, end_, 0, 0, 1, r)
			z += r * 0.9
		end
	end

	-- Paredes invisibles (altas, sólidas) para que nadie salga del mapa
	local folder = Instance.new("Folder")
	folder.Name = "Limites"
	folder.Parent = parent
	local H, T = 600, 6
	local function wall(name: string, size: Vector3, position: Vector3)
		local w = invisiblePart(name, size, position, folder)
		w.CanCollide = true
		w.CanQuery = true
		return w
	end
	local lenX = xMax - xMin + 2 * T
	local cxm = (xMin + xMax) / 2
	wall("ParedNorte", Vector3.new(lenX, H, T), Vector3.new(cxm, H / 2 - 20, WALL_Z + T / 2))
	wall("ParedSur", Vector3.new(lenX, H, T), Vector3.new(cxm, H / 2 - 20, -WALL_Z - T / 2))
	wall("ParedOeste", Vector3.new(T, H, 2 * WALL_Z), Vector3.new(xMin + 4 - T / 2, H / 2 - 20, 0))
	wall("ParedEste", Vector3.new(T, H, 2 * WALL_Z), Vector3.new(xMax + T / 2, H / 2 - 20, 0))
end

-- Spawn de RESPALDO (marmol, plano): solo se activa si un jugador no tiene parcela (servidor lleno). PlotService lo
-- deja desactivado (Enabled = false) y crea un SpawnLocation propio por parcela.
function WorldBuilder.buildFallbackSpawn(parent: Instance): SpawnLocation
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "FallbackSpawn"
	spawn.Size = Vector3.new(8, 0.2, 8)
	spawn.Position = Vector3.new(Config.getZoneX0(1) + 45, 0.1, 0)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Enabled = false
	spawn.CanCollide = false
	spawn.Material = M.Marble
	spawn.Color = rgb(245, 245, 255)
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = parent
	return spawn
end

-- Terreno de la Base: césped a ambos lados del camino (que arranca en x = 0) con aceras, farolas, setos y un arco
-- "BASE". Las parcelas (2 por lado) las coloca PlotService encima.
function WorldBuilder.buildBase(parent: Instance)
	if not painted then
		painted = true
		paintTerrain()
	end
	local rng = Random.new(SEED + 99)
	local len = Config.World.BaseLength
	local x0, x1, zExt = -40, len, 100
	fillBox(x0, x1, -8, 0, -zExt, zExt, M.Grass)
	for _ = 1, 30 do
		local z = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(ROAD_HALF + 8, zExt - 8)
		patch(rng:NextNumber(x0 + 8, x1 - 8), z, 8, 8, M.LeafyGrass)
	end
	-- Camino y aceras (hasta la entrada de las parcelas)
	local walk = ROAD_HALF + Config.Plot.RoadGap
	fillBox(0, x1, -4, 0, -ROAD_HALF, ROAD_HALF, M.Pavement)
	fillBox(0, x1, -4, 0, ROAD_HALF, walk, M.Cobblestone)
	fillBox(0, x1, -4, 0, -walk, -ROAD_HALF, M.Cobblestone)

	local decor = Instance.new("Folder")
	decor.Name = "BaseDecor"
	decor.Parent = parent
	local neon = rgb(120, 220, 255)
	local flat = { CanCollide = false, CastShadow = false, CanTouch = false }
	for _, side in { -1, 1 } do
		Props.part(decor, "Bordillo", Enum.PartType.Block, Vector3.new(len, 0.2, 0.6), CFrame.new(len / 2, 0.1, side * (ROAD_HALF - 0.3)), neon, M.Neon, flat)
	end
	for x = 8, len - 8, 20 do
		Props.part(decor, "LineaCentral", Enum.PartType.Block, Vector3.new(8, 0.12, 0.6), CFrame.new(x, 0.08, 0), Color3.new(1, 1, 1), M.SmoothPlastic, flat)
	end
	-- Farolas en las aceras, entre parcelas
	for k = 1, Config.Plot.PerSide do
		local x = k * Config.Plot.CellSize
		for _, side in { -1, 1 } do
			Props.lamp(decor, Vector3.new(x, 0, side * (walk - 1)), neon)
		end
	end
	-- Setos y flores al fondo de las parcelas
	for x = x0 + 5, x1 - 5, 7 do
		for _, side in { -1, 1 } do
			Props.bush(decor, Vector3.new(x, 0, side * (zExt - 4)), rng, rgb(70, 124, 74))
		end
	end
	for _ = 1, 20 do
		local z = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(zExt - 14, zExt - 6)
		Props.flower(decor, Vector3.new(rng:NextNumber(x0 + 4, x1 - 4), 0, z), rng)
	end
	-- Arco de la Base al inicio del camino
	local theme = { Pillar = rgb(235, 235, 245), PillarMaterial = M.Marble, Trim = neon }
	Props.arch(decor, CFrame.lookAt(Vector3.new(2, 0, 0), Vector3.new(100, 0, 0)), "BASE", "Tu parcela está a los lados del camino", theme, rgb(90, 150, 230), rgb(30, 50, 110), Config.World.RoadWidth + 6)
end

return WorldBuilder
