--!nonstrict
-- Generador del mapa en ESTILO CARTOON (se usa solo si no existe Workspace.Zones, ver ZoneService).
-- EL MAPA ES UNA RECTA a lo largo del eje X con un camino central de Config.World.RoadWidth (40) studs de ancho:
--   Base (x 0 .. BaseLength): 2 parcelas a cada lado del camino, enfrentadas (las crea PlotService; aquí el suelo).
--   Tramos de zona (Playa, Selva, Volcán, Glaciar, Cielo, Espacio), uno tras otro: cada uno con su arco de entrada,
--   suelo/decoración a los lados y la ARENA circular de su jefe a un lado del camino, al final del tramo
--   (el lado alterna: Playa -Z, Selva +Z...). Nada bloquea la franja del camino (|z| < RoadWidth/2).
-- ESTILO: el suelo de la Base, los caminos y las zonas son PARTS de SmoothPlastic con colores vivos y alegres (no Terrain
-- realista): pasto verde brillante, camino crema, Playa de arena amarilla con agua turquesa transparente, Selva verde
-- intenso, Volcán rojo/naranja con lava Neon, Glaciar celeste/blanco, Cielo lila/rosa pastel y Espacio morado con neón.
-- Las parcelas (PlotService) tienen cada una su color pastel. La decoración (WorldProps) es cartoon: árboles de bolas,
-- flores, rocas redondeadas claras, todo SmoothPlastic sin texturas realistas.
-- Lo ÚNICO que usa Terrain son las montañas que rodean el mapa (WorldBuilder.buildBoundary): bolas lisas con colores
-- brillantes (Terrain:SetMaterialColor) y cimas blancas redondeadas.
-- Rendimiento: todo anclado, decoración pequeña sin sombra y follaje sin colisión; cantidades moderadas.
--
-- Suelo jugable de cada zona en y = 0 (las colinas interiores solo en los bordes |z| > 34). Capas para evitar z-fighting:
-- suelo (top 0) < manchas (top 0.02-0.09) < arena/lagos (0.1-0.12) < camino (0.15) < líneas y bordillos (>= 0.2).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Props = require(script.Parent.WorldProps)

local WorldBuilder = {}

local M = Enum.Material
local SP = M.SmoothPlastic
local terrain = Workspace.Terrain
local L = Config.World.ZoneLength
local ROAD_HALF = Config.World.RoadWidth / 2 -- medio ancho del camino (20)
local ARENA_R = Config.World.ArenaRadius
local ARENA_Z = ROAD_HALF + ARENA_R -- |z| del centro de la arena (tangente al camino)
local SEED = Config.World.Seed or 20250601
local ROAD_TOP = 0.15 -- altura de la superficie del camino

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- Paleta cartoon (colores saturados y alegres)
local C = {
	Grass = rgb(108, 214, 82), Grass2 = rgb(78, 194, 98), Leaf = rgb(70, 200, 96), Leaf2 = rgb(110, 228, 100),
	Sand = rgb(255, 232, 140), Sand2 = rgb(255, 212, 110), SeaFloor = rgb(255, 224, 150), Water = rgb(60, 225, 225),
	Dirt = rgb(214, 152, 92), Rock = rgb(215, 220, 232),
	Lava = rgb(255, 120, 40), Volc = rgb(255, 98, 72), Volc2 = rgb(255, 150, 70), Volc3 = rgb(222, 64, 96),
	Snow = rgb(245, 250, 255), Glacier = rgb(176, 228, 255), Ice = rgb(130, 214, 255),
	Sky = rgb(222, 196, 255), Sky2 = rgb(255, 196, 226), Sky3 = rgb(190, 214, 255),
	Space = rgb(78, 56, 166), Space2 = rgb(56, 84, 200), Space3 = rgb(122, 70, 208),
	Sidewalk = rgb(255, 244, 212), Pavement = rgb(226, 230, 244),
}

-- Suelo base de cada zona (también lo usan las transiciones entre zonas)
local GROUND_COLOR = {
	Playa = C.Sand, Selva = C.Leaf, Volcan = C.Volc, Glaciar = C.Snow, Cielo = C.Sky, Espacio = C.Space,
}

-- ---------------------------------------------------------------------------
-- Suelo: utilidades (todo son Parts SmoothPlastic anclados en la carpeta Workspace.Suelo)
-- ---------------------------------------------------------------------------

local groundFolder: Folder? = nil
local function groundRoot(): Folder
	if not groundFolder or not groundFolder.Parent then
		groundFolder = Instance.new("Folder")
		groundFolder.Name = "Suelo"
		groundFolder.Parent = Workspace
	end
	return groundFolder
end

local function solid(name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, opts)
	local part = Props.part(groundRoot(), name, shape, size, cf, color, material or SP, opts or { CastShadow = false })
	return part
end

local function fillBox(x0: number, x1: number, y0: number, y1: number, z0: number, z1: number, color: Color3, material: Enum.Material?, opts)
	return solid("Suelo", Enum.PartType.Block, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, material, opts)
end

local function ball(x: number, y: number, z: number, r: number, color: Color3, material: Enum.Material?)
	return solid("Bola", Enum.PartType.Ball, Vector3.new(r * 2, r * 2, r * 2), CFrame.new(x, y, z), color, material, { CastShadow = false })
end

-- Cilindro vertical (el eje del Cylinder de Roblox es X: se gira 90° en Z)
local function cylinder(x: number, y: number, z: number, height: number, r: number, color: Color3, material: Enum.Material?)
	return solid("Disco", Enum.PartType.Cylinder, Vector3.new(height, r * 2, r * 2), CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(90)), color, material, { CastShadow = false })
end

-- Bola de Terrain (solo para las montañas del límite, con material de Terrain recoloreado en paintTerrain)
local function tball(x: number, y: number, z: number, r: number, material: Enum.Material)
	terrain:FillBall(Vector3.new(x, y, z), r, material)
end

local function snap(v: number): number
	return math.floor(v / 4 + 0.5) * 4
end

-- Mancha de color sobre el suelo. Cada mancha sube 0.01 respecto a la anterior (ciclo de 8) para que dos manchas que se
-- solapen no hagan z-fighting; todas quedan por debajo del camino (0.15) y de las arenas (0.1-0.12).
local patchCount = 0
local function patch(x: number, z: number, sx: number, sz: number, color: Color3, material: Enum.Material?)
	patchCount += 1
	local x0, z0 = snap(x - sx / 2), snap(z - sz / 2)
	return fillBox(x0, x0 + sx, -0.4, 0.02 + (patchCount % 8) * 0.01, z0, z0 + sz, color, material, { CastShadow = false, CanCollide = false })
end

-- Colores de los materiales de Terrain, que ya solo se usa en las montañas: materiales lisos con colores brillantes
local function paintTerrain()
	local colors = {
		[M.Grass] = rgb(108, 214, 82), [M.LeafyGrass] = rgb(44, 168, 96), [M.Sand] = rgb(255, 226, 130),
		[M.Sandstone] = rgb(255, 196, 100), [M.Mud] = rgb(255, 98, 80), [M.Ground] = rgb(255, 150, 60),
		[M.Snow] = rgb(255, 255, 255), [M.Glacier] = rgb(140, 224, 255), [M.Ice] = rgb(180, 238, 255),
		[M.Limestone] = rgb(255, 184, 226), [M.Salt] = rgb(208, 176, 255),
		[M.Asphalt] = rgb(98, 66, 200), [M.Slate] = rgb(66, 110, 235), [M.Rock] = rgb(222, 226, 240),
	}
	for material, color in colors do
		terrain:SetMaterialColor(material, color)
	end
end

-- ---------------------------------------------------------------------------
-- Temas por zona
-- ---------------------------------------------------------------------------

local THEMES = {
	Playa = {
		Emoji = "🏖️", Arena = rgb(255, 214, 120), Path = rgb(255, 243, 200), Floating = false,
		Arch = { Pillar = rgb(255, 200, 120), PillarMaterial = SP, Trim = rgb(60, 235, 240) },
	},
	Selva = {
		Emoji = "🌴", Arena = rgb(214, 152, 92), Path = rgb(255, 236, 160), Floating = false,
		Arch = { Pillar = rgb(120, 225, 130), PillarMaterial = SP, Trim = rgb(170, 255, 90) },
	},
	Volcan = {
		Emoji = "🌋", Arena = rgb(255, 140, 80), Path = rgb(255, 205, 140), Floating = false,
		Arch = { Pillar = rgb(255, 110, 100), PillarMaterial = SP, Trim = rgb(255, 170, 40) },
	},
	Glaciar = {
		Emoji = "❄️", Arena = rgb(170, 226, 255), Path = rgb(228, 246, 255), Floating = false,
		Arch = { Pillar = rgb(200, 238, 255), PillarMaterial = SP, Trim = rgb(120, 235, 255) },
	},
	Cielo = {
		Emoji = "☁️", Arena = rgb(255, 205, 232), Path = rgb(255, 230, 244), Floating = true,
		Arch = { Pillar = rgb(255, 255, 255), PillarMaterial = SP, Trim = rgb(255, 225, 100) },
	},
	Espacio = {
		Emoji = "🚀", Arena = rgb(116, 86, 220), Path = rgb(150, 128, 245), Floating = true,
		Arch = { Pillar = rgb(120, 90, 230), PillarMaterial = SP, Trim = rgb(90, 255, 230) },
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

-- Colina (bola lisa a medio enterrar) y registro para calcular la altura del suelo
local function hill(ctx, x: number, z: number, r: number, color: Color3, lift: number?)
	local cy = -r * (lift or 0.55)
	ball(x, cy, z, r, color)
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

-- Llama fn(Vector3 suelo) en `count` posiciones libres. zMin/zMax limitan |z| (por defecto la zona jugable).
-- La altura sale de las colinas registradas (el suelo es plano en y = 0).
local function scatter(ctx, count: number, fn, zAbsMin: number?, zAbsMax: number?)
	local rng = ctx.Rng
	local placed, tries = 0, 0
	while placed < count and tries < count * 16 do
		tries += 1
		local x = rng:NextNumber(ctx.X0 + 4, ctx.X1 - 4)
		local zAbs = rng:NextNumber(math.max(zAbsMin or 8, ROAD_HALF + 4), math.max(zAbsMax or 56, ROAD_HALF + 5))
		local z = if rng:NextNumber() < 0.5 then -zAbs else zAbs
		if isClear(ctx, x, z) then
			placed += 1
			fn(Vector3.new(x, groundY(ctx, x, z), z))
		end
	end
end

-- Colinas exteriores (muro natural a ambos lados) con color y tapa opcionales; se registran para la altura del suelo
local function outerHills(ctx, count: number, rMin: number, rMax: number, color: Color3, capColor: Color3?)
	local rng = ctx.Rng
	for i = 1, count do
		local r = rng:NextNumber(rMin, rMax)
		local x = rng:NextNumber(ctx.X0 + r, ctx.X1 - r)
		local side = if i % 2 == 0 then 1 else -1
		local z = side * (62 + r * 0.55)
		ball(x, -r * 0.4, z, r, color)
		table.insert(ctx.Hills, { X = x, Z = z, R = r, CY = -r * 0.4 })
		if capColor then
			local capR = r * 0.5
			ball(x, r * 0.6 - capR * 0.35, z, capR, capColor)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Suelo por zona
-- ---------------------------------------------------------------------------

local function groundPlaya(ctx)
	local x0, x1 = ctx.X0, ctx.X1
	fillBox(x0, x1, -8, 0, -100, 60, C.Sand)
	fillBox(x0, x1, -8, -0.75, 60, 64, C.Sand) -- rampa de la orilla (el mar queda a +Z; la arena del jefe a -Z)
	fillBox(x0, x1, -9, -1.5, 64, 200, C.SeaFloor) -- fondo marino poco profundo (se puede pisar)
	-- Agua turquesa transparente sobre el fondo (sin colisión)
	fillBox(x0, x1, -1.5, -0.3, 64, 200, C.Water, M.Glass, { CanCollide = false, CastShadow = false, Transparency = 0.45 })
	local rng = ctx.Rng
	for _ = 1, 26 do -- manchas de arena más oscura
		patch(rng:NextNumber(x0 + 8, x1 - 8), rng:NextNumber(-96, 56), 8, 8, C.Sand2)
	end
	for _ = 1, 8 do -- rocas redondeadas de la orilla
		local x = rng:NextNumber(x0 + 10, x1 - 10)
		ball(x, -2, rng:NextNumber(62, 72), rng:NextNumber(3, 6), C.Rock)
	end
end

local function groundSelva(ctx)
	local rng = ctx.Rng
	fillBox(ctx.X0, ctx.X1, -8, 0, -100, 100, C.Leaf)
	for _ = 1, 34 do
		patch(rng:NextNumber(ctx.X0 + 8, ctx.X1 - 8), rng:NextNumber(-96, 96), 8, 8, C.Leaf2)
	end
	for _ = 1, 10 do
		patch(rng:NextNumber(ctx.X0 + 8, ctx.X1 - 8), rng:NextNumber(-90, 90), 8, 8, C.Dirt)
	end
	outerHills(ctx, 8, 14, 26, C.Leaf2)
	outerHills(ctx, 6, 10, 18, C.Grass2)
	for _ = 1, 3 do
		hill(ctx, rng:NextNumber(ctx.X0 + 40, ctx.X1 - 60), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(46, 56), rng:NextNumber(8, 12), C.Grass2)
	end
	for _ = 1, 6 do -- afloramientos de roca redondeados
		ball(rng:NextNumber(ctx.X0 + 10, ctx.X1 - 10), -1, (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(60, 90), rng:NextNumber(4, 7), C.Rock)
	end
end

local function groundVolcan(ctx)
	local rng = ctx.Rng
	local x0, x1 = ctx.X0, ctx.X1
	fillBox(x0, x1, -8, 0, -100, 100, C.Volc)
	for _ = 1, 26 do
		patch(rng:NextNumber(x0 + 8, x1 - 8), rng:NextNumber(-96, 96), 8, 8, if rng:NextNumber() < 0.6 then C.Volc2 else C.Volc3)
	end
	-- ríos de lava Neon (decorativos, a los lados del camino)
	for _, side in { -1, 1 } do
		for x = x0 + 8, x1 - 8, 8 do
			local river = patch(x, side * (46 + 6 * math.sin(x / 17 + side)), 8, 12, C.Lava, M.Neon)
			river.CastShadow = false
		end
	end
	outerHills(ctx, 8, 14, 26, C.Volc2)
	for _ = 1, 3 do
		hill(ctx, rng:NextNumber(x0 + 40, x1 - 70), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(52, 58), rng:NextNumber(7, 11), C.Volc3)
	end

	-- Volcán grande (pila de discos a rayas rojo/naranja) con lava Neon en la cima
	local vx, vz = x0 + 120, 92 -- (la arena del jefe del Volcán está en -Z)
	for i = 0, 9 do
		cylinder(vx, -2 + i * 4, vz, 4.2, 38 - i * 3.4, if i % 2 == 0 then C.Volc else C.Volc2)
	end
	cylinder(vx, 36.4, vz, 0.6, 5.8, C.Lava, M.Neon)
	-- Segundo volcán, más pequeño
	local wx, wz = x0 + 40, -92
	for i = 0, 6 do
		cylinder(wx, -2 + i * 4, wz, 4.2, 22 - i * 2.8, if i % 2 == 0 then C.Volc else C.Volc2)
	end
	cylinder(wx, 24.4, wz, 0.6, 3.6, C.Lava, M.Neon)
	ctx.Volcanoes = { Vector3.new(vx, 34, vz), Vector3.new(wx, 24, wz) }
end

local function groundGlaciar(ctx)
	local rng = ctx.Rng
	local x0, x1 = ctx.X0, ctx.X1
	fillBox(x0, x1, -8, 0, -100, 100, C.Snow)
	for _ = 1, 16 do
		patch(rng:NextNumber(x0 + 8, x1 - 8), rng:NextNumber(-96, 96), 8, 8, C.Glacier)
	end
	fillBox(x0 + 44, x0 + 80, -0.4, 0.1, 28, 52, C.Ice) -- lagos helados
	fillBox(x0 + 120, x0 + 148, -0.4, 0.1, -52, -32, C.Ice)
	outerHills(ctx, 7, 18, 30, C.Glacier, C.Snow) -- montañas nevadas
	outerHills(ctx, 5, 10, 16, C.Snow)
	for _ = 1, 5 do
		hill(ctx, rng:NextNumber(x0 + 20, x1 - 60), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(46, 56), rng:NextNumber(8, 12), C.Snow)
	end
end

-- Isla flotante: suelo de color con bajos redondeados. Más ancha (±84) para que quepa la arena del jefe (z 20..80)
local function floatingGround(ctx, top: Color3, under: Color3, patchA: Color3, patchB: Color3)
	local rng = ctx.Rng
	local x0, x1 = ctx.X0, ctx.X1
	fillBox(x0, x1, -8, 0, -84, 84, top)
	for _ = 1, 24 do
		patch(rng:NextNumber(x0 + 8, x1 - 8), rng:NextNumber(-78, 78), 8, 8, if rng:NextNumber() < 0.5 then patchA else patchB)
	end
	for x = x0 + 20, x1 - 20, 36 do -- bajos redondeados
		local r = rng:NextNumber(22, 34)
		ball(x + rng:NextNumber(-8, 8), -8 - r + 2, rng:NextNumber(-18, 18), r, under)
	end
	for i = 1, 6 do
		local r = rng:NextNumber(10, 16)
		ball(rng:NextNumber(x0 + 10, x1 - 10), -8 - r, (if i % 2 == 0 then 1 else -1) * rng:NextNumber(40, 60), r, under)
	end
end

local function groundCielo(ctx)
	floatingGround(ctx, C.Sky, C.Sky3, C.Sky2, C.Sky3)
	local rng = ctx.Rng
	-- Islas pequeñas flotantes alrededor
	ctx.SmallIslands = {}
	for i = 1, 5 do
		local r = rng:NextNumber(8, 12)
		local x = ctx.X0 + 20 + (i - 1) * 38 + rng:NextNumber(-8, 8)
		local z = (if i % 2 == 0 then 1 else -1) * rng:NextNumber(88, 112)
		local y = rng:NextNumber(10, 34)
		ball(x, y, z, r, C.Sky2)
		ball(x, y - r * 0.9, z, r * 0.8, C.Sky3)
		ball(x, y - r * 1.7, z, r * 0.5, C.Sky3)
		ball(x, y - r * 2.2, z, r * 0.25, C.Sky)
		table.insert(ctx.SmallIslands, Vector3.new(x, y + r, z))
	end
end

local function groundEspacio(ctx)
	floatingGround(ctx, C.Space, C.Space2, C.Space2, C.Space3)
	local rng = ctx.Rng
	ctx.SmallIslands = {}
	for i = 1, 4 do
		local r = rng:NextNumber(8, 12)
		local x = ctx.X0 + 25 + (i - 1) * 45 + rng:NextNumber(-8, 8)
		local z = (if i % 2 == 0 then 1 else -1) * rng:NextNumber(90, 115)
		local y = rng:NextNumber(8, 40)
		ball(x, y, z, r, C.Space2)
		ball(x, y - r * 0.9, z, r * 0.7, C.Space3)
		ball(x, y - r * 1.6, z, r * 0.4, C.Space2)
		table.insert(ctx.SmallIslands, Vector3.new(x, y + r, z))
	end
	-- Extensión este (isla final)
	if ctx.Index == #Config.Zones then
		fillBox(ctx.X1, ctx.X1 + 60, -8, 0, -84, 84, C.Space)
		ball(ctx.X1 + 30, -34, 0, 28, C.Space2)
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
	scatter(ctx, 9, function(p) Props.rock(decor, p, rng, C.Rock) end, 8, 56)
	scatter(ctx, 8, function(p) Props.bush(decor, p, rng, rgb(90, 214, 110)) end, 14, 56)
	scatter(ctx, 30, function(p) Props.grass(decor, p, rng, rgb(150, 225, 90)) end, 8, 56)
	scatter(ctx, 10, function(p) Props.pebbles(decor, p, rng, rgb(255, 214, 160)) end, 8, 56)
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
	scatter(ctx, 12, function(p) Props.rock(decor, p, rng, C.Rock) end, 9, 58)
	scatter(ctx, 50, function(p) Props.grass(decor, p, rng) end, 9, 58)
	scatter(ctx, 6, function(p) Props.log(decor, p, rng) end, 10, 56)
	scatter(ctx, 8, function(p) Props.pebbles(decor, p, rng) end, 9, 56)
	-- Ruinas ancestrales en el borde exterior de la arena del jefe (la mitad lejana al camino)
	for i = 1, 5 do
		local a = math.rad(20 + (i - 1) * 35)
		local h = rng:NextNumber(8, 14)
		local px, pz = ctx.XB + math.cos(a) * (ARENA_R + 5), ctx.ArenaZ + ctx.Side * math.sin(a) * (ARENA_R + 5)
		Props.part(decor, "Ruina", Enum.PartType.Block, Vector3.new(2.6, h, 2.6), CFrame.new(px, h / 2, pz) * CFrame.Angles(0, rng:NextNumber() * 3, rng:NextNumber(-0.06, 0.06)), rgb(205, 175, 255), SP, { CastShadow = false })
	end
end

local function decorVolcan(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	scatter(ctx, 6, function(p) Props.lavaPool(decor, p, rng:NextNumber(3.5, 6.5)) end, 30, 54)
	scatter(ctx, 14, function(p) Props.obsidian(decor, p, rng) end, 10, 56)
	scatter(ctx, 22, function(p) Props.rock(decor, p, rng, rgb(255, 180, 150)) end, 9, 58)
	-- Humo y fuego en los volcanes
	for i, top in ctx.Volcanoes or {} do
		local anchor = Props.part(decor, "Crater", Enum.PartType.Ball, Vector3.new(2, 2, 2), CFrame.new(top + Vector3.new(0, 2, 0)), rgb(255, 120, 30), M.Neon, { CanCollide = false, CastShadow = false, Transparency = 0.2 })
		Props.addLight(anchor, rgb(255, 110, 30), 2, 60)
		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(rgb(255, 235, 230), rgb(215, 190, 200))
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
	scatter(ctx, 8, function(p) Props.rock(decor, p, rng, rgb(225, 238, 255)) end, 9, 58)
	scatter(ctx, 8, function(p) Props.pebbles(decor, p, rng, rgb(215, 232, 250)) end, 9, 56)
	scatter(ctx, 14, function(p)
		local s = rng:NextNumber(3, 6)
		Props.part(decor, "Nieve", Enum.PartType.Ball, Vector3.new(s * 1.6, s * 0.7, s * 1.4), CFrame.new(p + Vector3.new(0, 0.2, 0)), Color3.new(1, 1, 1), SP, { CanCollide = false, CastShadow = false })
	end, 9, 58)
end

local function decorCielo(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	scatter(ctx, 16, function(p) Props.bush(decor, p, rng, rgb(150, 225, 170)) end, 9, 62)
	scatter(ctx, 40, function(p) Props.grass(decor, p, rng, rgb(160, 235, 140)) end, 9, 62)
	scatter(ctx, 28, function(p) Props.flower(decor, p, rng) end, 9, 62)
	for _ = 1, 10 do -- nubes altas
		Props.cloud(decor, Vector3.new(rng:NextNumber(ctx.X0, ctx.X1), rng:NextNumber(22, 46), (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(45, 110)), rng, rng:NextNumber(0.9, 1.6))
	end
	for _ = 1, 12 do -- mar de nubes bajo la isla
		Props.cloud(decor, Vector3.new(rng:NextNumber(ctx.X0 - 20, ctx.X1 + 20), rng:NextNumber(-22, -8), rng:NextNumber(-110, 110)), rng, rng:NextNumber(1.4, 2.4))
	end
	for _, top in ctx.SmallIslands or {} do -- islas flotantes con árbol
		Props.jungleTree(decor, top + Vector3.new(0, -0.5, 0), rng)
		Props.bush(decor, top + Vector3.new(4, -0.5, 2), rng, rgb(150, 225, 170))
	end
	Props.rainbow(decor, Vector3.new(ctx.X0 + 135, 0, 0), 28)
	-- Columnas de mármol
	for _, z in { -34, 34 } do
		Props.part(decor, "Columna", Enum.PartType.Cylinder, Vector3.new(14, 3, 3), CFrame.new(ctx.XM + 30, 7, z) * CFrame.Angles(0, 0, math.rad(90)), rgb(245, 245, 255), SP, { CastShadow = false })
		local top = Props.part(decor, "Capitel", Enum.PartType.Ball, Vector3.new(3.4, 3.4, 3.4), CFrame.new(ctx.XM + 30, 15, z), rgb(255, 225, 100), M.Neon, { CanCollide = false, CastShadow = false })
		Props.addLight(top, rgb(255, 225, 100), 1, 18)
	end
end

local function decorEspacio(ctx)
	local rng, decor = ctx.Rng, ctx.Decor
	local neon = { rgb(90, 255, 230), rgb(190, 110, 255), rgb(255, 90, 200), rgb(100, 160, 255) }
	scatter(ctx, 18, function(p) Props.neonCrystal(decor, p, rng, neon[rng:NextInteger(1, #neon)]) end, 10, 64)
	scatter(ctx, 10, function(p) Props.rock(decor, p, rng, rgb(190, 175, 245)) end, 9, 64)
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

-- Camino recto de RoadWidth studs (Part liso de color) con bordillos de color y línea central discontinua (sin colisión)
local function buildPath(ctx)
	fillBox(ctx.X0, ctx.X1, -0.5, ROAD_TOP, -ROAD_HALF, ROAD_HALF, ctx.Theme.Path)
	local trim = ctx.Theme.Arch.Trim
	local flat = { CanCollide = false, CastShadow = false, CanTouch = false }
	for _, side in { -1, 1 } do
		-- Bordillo ancho blanco con línea de neón suave encima (bordes de colores)
		Props.part(ctx.Decor, "Bordillo", Enum.PartType.Block, Vector3.new(L - 8, 0.3, 1.2), CFrame.new(ctx.XM, 0.15, side * (ROAD_HALF - 0.6)), Color3.new(1, 1, 1), SP, flat)
		Props.part(ctx.Decor, "BordilloNeon", Enum.PartType.Block, Vector3.new(L - 8, 0.1, 0.4), CFrame.new(ctx.XM, 0.32, side * (ROAD_HALF - 0.6)), trim, M.Neon, flat)
	end
	for x = ctx.X0 + 16, ctx.X1 - 16, 20 do
		Props.part(ctx.Decor, "LineaCentral", Enum.PartType.Block, Vector3.new(8, 0.06, 0.8), CFrame.new(x, ROAD_TOP + 0.03, 0), Color3.new(1, 1, 1), SP, flat)
	end
end

-- Arco de entrada del tramo, a lo ancho del camino (pilares fuera de la calzada)
local function buildArch(ctx)
	local zone, theme = ctx.Zone, ctx.Theme
	local c1 = zone.Color:Lerp(Color3.new(1, 1, 1), 0.25)
	local c2 = zone.Color:Lerp(Color3.new(0, 0, 0), 0.2)
	local cf = CFrame.lookAt(Vector3.new(ctx.X0 + 4, 0, 0), Vector3.new(ctx.X0 - 100, 0, 0)) -- el cartel mira hacia -X
	Props.arch(ctx.Decor, cf, theme.Emoji .. " " .. zone.Name:upper(), "Recomendado: " .. NumberFormat.format(zone.RecommendedStrength) .. " de Fuerza", theme.Arch, c1, c2, Config.World.RoadWidth + 6)
end

-- Pad de teletransporte/inicio (blanco liso + anillo de neón), plano y sin colisión (no bloquea el camino)
local function buildStartPad(ctx, position: Vector3)
	local flat = { CanCollide = false, CastShadow = false }
	Props.part(ctx.Decor, "Pad", Enum.PartType.Cylinder, Vector3.new(0.2, 11, 11), CFrame.new(position.X, 0.26, position.Z) * CFrame.Angles(0, 0, math.rad(90)), rgb(255, 255, 255), SP, flat)
	local ring = Props.part(ctx.Decor, "AnilloPad", Enum.PartType.Cylinder, Vector3.new(0.1, 12.4, 12.4), CFrame.new(position.X, 0.2, position.Z) * CFrame.Angles(0, 0, math.rad(90)), ctx.Theme.Arch.Trim, M.Neon, flat)
	Props.addLight(ring, ctx.Theme.Arch.Trim, 0.8, 16)
end

-- Arena circular del jefe: disco liso de color a un lado del camino (tangente a la calzada, unido por un tramo corto),
-- con borde blanco, aro de luces de neón y farolas en la mitad lejana.
local function buildArena(ctx)
	local ax, az = ctx.XB, ctx.ArenaZ
	cylinder(ax, -1.9, az, 4, ARENA_R + 1.5, Color3.new(1, 1, 1)) -- borde blanco (top 0.1)
	cylinder(ax, -1.88, az, 4, ARENA_R, ctx.Theme.Arena) -- top 0.12
	local z0, z1 = ctx.Side * (ROAD_HALF - 2), ctx.Side * (ROAD_HALF + 4)
	fillBox(ax - 8, ax + 8, -0.5, ROAD_TOP, math.min(z0, z1), math.max(z0, z1), ctx.Theme.Path) -- conexión con el camino
	local trim = ctx.Theme.Arch.Trim
	for i = 0, 23 do
		local a = i / 24 * math.pi * 2
		local px, pz = ax + math.cos(a) * (ARENA_R - 1), az + math.sin(a) * (ARENA_R - 1)
		if math.abs(pz) > ROAD_HALF + 1 then -- sin luces sobre la entrada desde el camino
			Props.part(ctx.Decor, "ArenaLuz", Enum.PartType.Block, Vector3.new(1.4, 0.4, 1.4), CFrame.new(px, 0.3, pz), trim, M.Neon, { CanCollide = false, CastShadow = false, CanTouch = false })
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


-- Transiciones suaves: manchas del color de la zona vecina a ambos lados de cada frontera (fuera del camino)
function WorldBuilder.buildTransitions()
	local rng = Random.new(SEED + 31337)
	local function randomZ(zMax: number): number
		return (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(ROAD_HALF + 4, zMax)
	end
	for i = 1, #Config.Zones - 1 do
		local a, b = Config.Zones[i], Config.Zones[i + 1]
		local xb = Config.getZoneX0(i + 1)
		local zMax = if a.Id == "Playa" then 56 else 66
		for _ = 1, 22 do
			local off = rng:NextNumber(0, 22) * rng:NextNumber(0.3, 1)
			patch(xb - off, randomZ(zMax), 8, 8, GROUND_COLOR[b.Id])
			local off2 = rng:NextNumber(0, 22) * rng:NextNumber(0.3, 1)
			patch(xb + off2, randomZ(zMax), 8, 8, GROUND_COLOR[a.Id])
		end
	end
end

-- Cordillera continua que rodea TODO el mapa (Base + zonas) y paredes invisibles. Se llama una vez, tras generar las
-- zonas. La zona jugable es x in [BOUNDS.XMin, BOUNDS.XMax], |z| <= 100. Tres filas de Terrain liso (colores brillantes):
--   * picos altos al fondo (r 100-135, a veces con segunda cumbre y cima blanca redondeada; humo y lava en el Volcán,
--     cristales Neon en el Espacio),
--   * fila media (r 55-80) con rocas claras asomando,
--   * colinas bajas delanteras (r 14-26) con árboles y rocas cartoon.
-- Cada montaña lleva franjas de color: falda de pasto/pie de monte (mt[4]), ladera (mt[1]/mt[2]), roca clara y cima.
-- En la Base hay 2 cascadas (Parts Neon finos + charca con espuma) en la fila media. Lo de delante nunca pasa de |z| = 92
-- (las parcelas llegan a 84 y el camino a 20); las paredes invisibles quedan en |z| = 96.
local BOUNDS_Z = 100
local WALL_Z = 96 -- las paredes invisibles quedan algo dentro del pasto, antes de cualquier voladizo

function WorldBuilder.buildBoundary(parent: Instance)
	local rng = Random.new(SEED + 777)
	local xMin = -40
	local xMax = Config.getZoneX0(#Config.Zones + 1) + 60 -- incluye la isla final del Espacio
	local decor = Instance.new("Folder")
	decor.Name = "MontanasDecor"
	decor.Parent = parent
	local DECO = { CanCollide = false, CastShadow = false, CanTouch = false, CanQuery = false }
	local BALL, BLOCK, CYL = Enum.PartType.Ball, Enum.PartType.Block, Enum.PartType.Cylinder
	local ROCK_COLOR = rgb(222, 226, 240)

	local function zoneId(x: number): string
		if x < Config.World.BaseLength then
			return "Base"
		end
		return Config.Zones[Config.getZoneIndexAtX(x)].Id
	end

	-- Materiales de Terrain (recoloreados en paintTerrain) según la X del tramo:
	-- { ladera A, ladera B, cima baja, falda / pie de monte, cima redondeada }
	local function mats(x: number)
		local id = zoneId(x)
		if id == "Base" then
			return { M.LeafyGrass, M.LeafyGrass, M.Snow, M.Grass, M.Snow }
		elseif id == "Playa" then
			return { M.Sandstone, M.Sand, M.Snow, M.Grass, M.Snow }
		elseif id == "Selva" then
			return { M.LeafyGrass, M.Grass, M.Snow, M.Grass, M.Snow }
		elseif id == "Volcan" then
			return { M.Mud, M.Ground, M.Sandstone, M.Ground, M.Sandstone }
		elseif id == "Glaciar" then
			return { M.Glacier, M.Ice, M.Snow, M.Snow, M.Snow }
		elseif id == "Cielo" then
			return { M.Limestone, M.Salt, M.Snow, M.Salt, M.Snow }
		end
		return { M.Asphalt, M.Slate, M.Salt, M.Asphalt, M.Salt }
	end

	local function pick(a, b)
		return if rng:NextNumber() < 0.5 then a else b
	end

	local function plain(model: Instance)
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") then
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.CastShadow = false
			end
		end
	end

	-- Cascada de Parts Neon por la ladera de una montaña media + charca circular con espuma blanca al pie
	local function waterfall(cx: number, cy: number, cz: number, r: number, nx: number, nz: number)
		local folder = Instance.new("Folder")
		folder.Name = "Cascada"
		folder.Parent = decor
		local rr = r + 1.4
		local pts = {}
		for _, deg in { 58, 46, 34, 22, 10, -2, -6 } do
			local a = math.rad(deg)
			pts[#pts + 1] = Vector3.new(cx - nx * rr * math.cos(a), math.max(cy + rr * math.sin(a), 0.4), cz - nz * rr * math.cos(a))
		end
		for i = 1, #pts - 1 do
			local a, b = pts[i], pts[i + 1]
			local len = (b - a).Magnitude
			local cf = CFrame.lookAt((a + b) / 2, b)
			Props.part(folder, "Agua", BLOCK, Vector3.new(5.5, 0.6, len + 0.4), cf, rgb(130, 215, 255), M.Neon, table.clone(DECO)).Transparency = 0.25
			Props.part(folder, "Espuma", BLOCK, Vector3.new(1.6, 0.5, len), cf * CFrame.new(0.8, 0.45, 0), rgb(255, 255, 255), M.Neon, table.clone(DECO)).Transparency = 0.35
		end
		local foot = pts[#pts]
		local px, pz = foot.X - nx * 2, foot.Z - nz * 2
		local flat = CFrame.new(px, 0.2, pz) * CFrame.Angles(0, 0, math.rad(90))
		Props.part(folder, "Espumon", CYL, Vector3.new(0.3, 13, 13), flat, rgb(255, 255, 255), M.SmoothPlastic, DECO)
		Props.part(folder, "Charca", CYL, Vector3.new(0.3, 10, 10), flat * CFrame.new(0.06, 0, 0), rgb(110, 215, 255), M.Neon, DECO).Transparency = 0.3
		local anchor = Props.part(folder, "Spray", BALL, Vector3.new(1, 1, 1), CFrame.new(foot.X - nx * 1, 1.5, foot.Z - nz * 1), rgb(255, 255, 255), M.SmoothPlastic, DECO)
		anchor.Transparency = 1
		local foam = Instance.new("ParticleEmitter")
		foam.Color = ColorSequence.new(rgb(255, 255, 255))
		foam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2), NumberSequenceKeypoint.new(1, 6) })
		foam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		foam.Lifetime = NumberRange.new(1, 1.8)
		foam.Speed = NumberRange.new(3, 8)
		foam.Rate = 14
		foam.SpreadAngle = Vector2.new(50, 50)
		foam.LightEmission = 0.3
		foam.EmissionDirection = Enum.NormalId.Top
		foam.Parent = anchor
	end

	-- Montaña de la fila "back" o "mid". (px, pz) = punto del límite; n = normal hacia fuera; t = tangente
	local function mountain(px, pz, nx, nz, tx, tz, r: number, row: string, fall: boolean?)
		local d = if row == "back" then r * 0.92 + 8 else r * 0.92
		local cx, cz = px + nx * d, pz + nz * d
		local cy = r * rng:NextNumber(0.1, 0.22)
		local mt = mats(cx)
		local id = zoneId(cx)
		tball(cx, cy, cz, r, pick(mt[1], mt[2]))
		local summits = { { cx, cy, cz, r } }
		if row == "back" and rng:NextNumber() < 0.6 then -- segunda cumbre más baja a un lado
			local sr = r * rng:NextNumber(0.55, 0.7)
			local off = pick(-1, 1) * r * rng:NextNumber(0.6, 0.85)
			local sx, sz, sy = cx + tx * off, cz + tz * off, sr * 0.1
			tball(sx, sy, sz, sr, pick(mt[1], mt[2]))
			table.insert(summits, { sx, sy, sz, sr })
		end
		-- Falda de pasto (o del color del pie de monte) en la parte baja, siempre dentro del volumen de la ladera
		tball(cx - nx * r * 0.04, -r * 0.25, cz - nz * r * 0.04, r * 0.95, mt[4])
		-- Roca clara redondeada asomando en la ladera
		for _ = 1, 2 do
			local a = math.rad(rng:NextNumber(28, 48))
			local phi = rng:NextNumber(-0.7, 0.7)
			local h = r * math.cos(a) * 0.96
			local rad = r * rng:NextNumber(0.14, 0.2)
			tball(cx + (-nx * math.cos(phi) + tx * math.sin(phi)) * h, cy + r * math.sin(a) * 0.96, cz + (-nz * math.cos(phi) + tz * math.sin(phi)) * h, rad, M.Rock)
		end
		-- Cimas redondeadas de nieve (en los picos altos; en los medios, a veces)
		if row == "back" or rng:NextNumber() < 0.4 then
			for _, s in summits do
				tball(s[1], s[2] + s[4] * 0.74, s[3], s[4] * 0.48, if row == "back" then mt[5] else mt[3])
			end
		end
		local top = cy + r * 1.22
		if row == "back" then
			if id == "Volcan" then -- cima humeante con lava
				local lava = Props.part(decor, "Lava", BALL, Vector3.new(1, 1, 1) * r * 0.22, CFrame.new(cx, top - r * 0.04, cz), rgb(255, 120, 40), M.Neon, DECO)
				local smoke = Instance.new("ParticleEmitter")
				smoke.Color = ColorSequence.new(rgb(255, 235, 230), rgb(215, 190, 200))
				smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 14), NumberSequenceKeypoint.new(1, 44) })
				smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
				smoke.Lifetime = NumberRange.new(8, 12)
				smoke.Speed = NumberRange.new(10, 16)
				smoke.Rate = 3
				smoke.SpreadAngle = Vector2.new(15, 15)
				smoke.EmissionDirection = Enum.NormalId.Top
				smoke.Parent = lava
			elseif id == "Espacio" then -- picos de cristal Neon
				local colors = { rgb(190, 110, 255), rgb(90, 210, 255), rgb(255, 120, 220) }
				for i = 1, 3 do
					local h = r * rng:NextNumber(0.35, 0.55)
					local pos = Vector3.new(cx + rng:NextNumber(-0.18, 0.18) * r, top - r * 0.08, cz + rng:NextNumber(-0.18, 0.18) * r)
					local cf = CFrame.new(pos) * CFrame.Angles(rng:NextNumber(-0.3, 0.3), rng:NextNumber(0, 3), rng:NextNumber(-0.3, 0.3)) * CFrame.new(0, h * 0.4, 0)
					Props.part(decor, "Cristal", BLOCK, Vector3.new(r * 0.1, h, r * 0.1), cf, colors[i], M.Neon, DECO).Transparency = 0.15
				end
			end
		elseif fall then
			waterfall(cx, cy, cz, r, nx, nz)
		end
	end

	-- Colina baja delantera (pasto o color del tramo) con árboles y rocas cartoon
	local function hill(px, pz, nx, nz, tx, tz)
		local fr = rng:NextNumber(14, 26)
		local cx = px + tx * rng:NextNumber(-8, 8) + nx * (fr - 5)
		local cz = pz + tz * rng:NextNumber(-8, 8) + nz * (fr - 5)
		local cy = -fr * 0.2
		local mt = mats(cx)
		tball(cx, cy, cz, fr, mt[4])
		if rng:NextNumber() < 0.5 then
			tball(cx, cy + fr * 0.35, cz, fr * 0.7, mt[2])
		end
		local id = zoneId(cx)
		local function onSurface()
			local u, w = rng:NextNumber(0.2, 0.65) * fr, rng:NextNumber(-0.5, 0.5) * fr
			local y = cy + math.sqrt(fr * fr - u * u - w * w) - 1.2
			return Vector3.new(cx - nx * u + tx * w, y, cz - nz * u + tz * w)
		end
		local treeFn = if id == "Base" or id == "Selva" then Props.jungleTree
			elseif id == "Playa" then Props.palm
			elseif id == "Glaciar" then Props.pine
			elseif id == "Volcan" then Props.obsidian
			else nil
		if treeFn then
			for _ = 1, rng:NextInteger(1, 2) do
				plain(treeFn(decor, onSurface(), rng))
			end
		end
		if rng:NextNumber() < 0.6 then
			plain(Props.rock(decor, onSurface(), rng, ROCK_COLOR))
		end
	end

	-- Muros: origen sobre el límite, normal hacia fuera, tangente y rango; wfx = X de la cascada (solo lados norte y sur)
	local walls = {
		{ ox = 0, oz = BOUNDS_Z, nx = 0, nz = 1, tx = 1, tz = 0, s0 = xMin - 130, s1 = xMax + 130, wfx = 100 },
		{ ox = 0, oz = -BOUNDS_Z, nx = 0, nz = -1, tx = 1, tz = 0, s0 = xMin - 130, s1 = xMax + 130, wfx = 45 },
		{ ox = xMin, oz = 0, nx = -1, nz = 0, tx = 0, tz = 1, s0 = -BOUNDS_Z, s1 = BOUNDS_Z },
		{ ox = xMax, oz = 0, nx = 1, nz = 0, tx = 0, tz = 1, s0 = -BOUNDS_Z, s1 = BOUNDS_Z },
	}
	for _, w in walls do
		local function at(s: number)
			return w.ox + w.tx * s, w.oz + w.tz * s
		end
		-- Fila alta del fondo
		local s = w.s0
		while s < w.s1 do
			local r = rng:NextNumber(100, 135)
			local px, pz = at(s)
			mountain(px, pz, w.nx, w.nz, w.tx, w.tz, r, "back")
			s += r * rng:NextNumber(0.85, 1.05)
		end
		-- Fila media (con la cascada en la Base)
		if w.wfx then
			local px, pz = at(w.wfx)
			mountain(px, pz, w.nx, w.nz, w.tx, w.tz, 66, "mid", true)
		end
		s = w.s0 + 40
		while s < w.s1 do
			local r = rng:NextNumber(55, 80)
			if not (w.wfx and math.abs(s - w.wfx) < r + 60) then
				local px, pz = at(s)
				mountain(px, pz, w.nx, w.nz, w.tx, w.tz, r, "mid")
			end
			s += r * rng:NextNumber(1, 1.2)
		end
		-- Colinas delanteras bajas
		s = w.s0
		while s < w.s1 do
			if not (w.wfx and math.abs(s - w.wfx) < 45) then
				local px, pz = at(s)
				hill(px, pz, w.nx, w.nz, w.tx, w.tz)
			end
			s += rng:NextNumber(26, 44)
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
	spawn.Material = SP
	spawn.Color = rgb(245, 245, 255)
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = parent
	return spawn
end


-- Suelo de la Base: pasto verde brillante liso (Part SmoothPlastic) a ambos lados del camino (que arranca en x = 0), con
-- aceras crema, bordillos de colores, farolas, árboles cartoon, setos, flores y un arco "BASE". Las parcelas (2 por lado, cada
-- una con su color pastel y borde blanco) las coloca PlotService encima.
function WorldBuilder.buildBase(parent: Instance)
	if not painted then
		painted = true
		paintTerrain()
	end
	local rng = Random.new(SEED + 99)
	local len = Config.World.BaseLength
	local x0, x1, zExt = -40, len, 100
	fillBox(x0, x1, -8, 0, -zExt, zExt, C.Grass)
	for _ = 1, 30 do
		local z = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(ROAD_HALF + 8, zExt - 8)
		patch(rng:NextNumber(x0 + 8, x1 - 8), z, 8, 8, C.Grass2)
	end
	-- Camino (gris claro) y aceras (crema) hasta la entrada de las parcelas
	local walk = ROAD_HALF + Config.Plot.RoadGap
	fillBox(0, x1, -0.5, ROAD_TOP, -ROAD_HALF, ROAD_HALF, C.Pavement)
	fillBox(0, x1, -0.5, 0.1, ROAD_HALF, walk, C.Sidewalk)
	fillBox(0, x1, -0.5, 0.1, -walk, -ROAD_HALF, C.Sidewalk)

	local decor = Instance.new("Folder")
	decor.Name = "BaseDecor"
	decor.Parent = parent
	local neon = rgb(120, 220, 255)
	local flat = { CanCollide = false, CastShadow = false, CanTouch = false }
	-- Bordes de colores del camino: tramos alternos rosa / amarillo / celeste / lila, con línea de neón blanca
	local curbColors = { rgb(255, 130, 180), rgb(255, 224, 90), rgb(100, 200, 255), rgb(190, 140, 255) }
	for _, side in { -1, 1 } do
		local k = 0
		for x = 0, len - 6, 6 do
			k += 1
			Props.part(decor, "Bordillo", Enum.PartType.Block, Vector3.new(6, 0.3, 1.2), CFrame.new(x + 3, 0.15, side * (ROAD_HALF - 0.6)), curbColors[k % #curbColors + 1], SP, flat)
		end
	end
	for x = 8, len - 8, 20 do
		Props.part(decor, "LineaCentral", Enum.PartType.Block, Vector3.new(8, 0.06, 0.8), CFrame.new(x, ROAD_TOP + 0.03, 0), Color3.new(1, 1, 1), SP, flat)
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
			Props.bush(decor, Vector3.new(x, 0, side * (zExt - 4)), rng, rgb(70, 214, 100))
		end
	end
	for _ = 1, 40 do
		local z = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(zExt - 14, zExt - 6)
		Props.flower(decor, Vector3.new(rng:NextNumber(x0 + 4, x1 - 4), 0, z), rng)
	end
	-- Césped oeste (detrás del arco, x < 0): árboles cartoon, flores y rocas redondeadas
	for _ = 1, 9 do
		local z = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(walk + 4, zExt - 14)
		Props.jungleTree(decor, Vector3.new(rng:NextNumber(x0 + 6, -8), 0, z), rng)
	end
	for _ = 1, 24 do
		local z = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(walk + 2, zExt - 8)
		Props.flower(decor, Vector3.new(rng:NextNumber(x0 + 4, -4), 0, z), rng)
	end
	for _ = 1, 4 do
		local z = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(walk + 6, zExt - 12)
		Props.rock(decor, Vector3.new(rng:NextNumber(x0 + 6, -8), 0, z), rng, C.Rock)
	end
	-- Arco de la Base al inicio del camino
	local theme = { Pillar = rgb(255, 255, 255), PillarMaterial = SP, Trim = neon }
	Props.arch(decor, CFrame.lookAt(Vector3.new(2, 0, 0), Vector3.new(100, 0, 0)), "BASE", "Tu parcela está a los lados del camino", theme, rgb(255, 140, 190), rgb(120, 110, 255), Config.World.RoadWidth + 6)
end

return WorldBuilder
