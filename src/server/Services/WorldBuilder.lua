--!nonstrict
-- Generador del mapa en ESTILO CARTOON (se usa solo si no existe Workspace.Zones, ver ZoneService).
-- EL MAPA ES UNA RECTA a lo largo del eje X con un camino central de Config.World.RoadWidth (40) studs de ancho:
--   Base (x BaseStartX .. BaseLength): 4 parcelas en fila mirando hacia delante y una plaza (las crea PlotService).
--   Tramos de zona (Playa, Selva, Volcán, Glaciar, Cielo, Espacio), uno tras otro: cada uno con su arco de entrada,
--   suelo/decoración a los lados y la ARENA circular de su jefe a un lado del camino, al final del tramo
--   (el lado alterna: Playa -Z, Selva +Z...). Nada bloquea la franja del camino (|z| < RoadWidth/2).
-- ESTILO: el suelo de la Base, los caminos y las zonas son PARTS de SmoothPlastic con colores vivos y alegres (no Terrain
-- realista): pasto verde brillante, camino crema, Playa de arena amarilla con agua turquesa transparente, Selva verde
-- intenso, Volcán rojo/naranja con lava Neon, Glaciar celeste/blanco, Cielo lila/rosa pastel y Espacio morado con neón.
-- Las parcelas (PlotService) tienen cada una su color pastel. La decoración (WorldProps) es cartoon: árboles de bolas,
-- flores, rocas redondeadas claras, todo SmoothPlastic sin texturas realistas.
-- No se usa Terrain: el mapa lo rodea una pared lisa de un solo color (WorldBuilder.buildBoundary).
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

local function snap(v: number): number
	return math.floor(v / 4 + 0.5) * 4
end

-- Mancha de color sobre el suelo. Cada mancha sube 0.01 respecto a la anterior (ciclo de 8) para que dos manchas que se
-- solapen no hagan z-fighting; todas quedan por debajo del camino (0.15) y de las arenas (0.1-0.12).
-- Suelo de UN SOLO color: las manchas de color liso se omiten; solo quedan las de material especial (lava Neon).
local patchCount = 0
local function patch(x: number, z: number, sx: number, sz: number, color: Color3, material: Enum.Material?)
	if material == nil then
		return nil
	end
	patchCount += 1
	local x0, z0 = snap(x - sx / 2), snap(z - sz / 2)
	return fillBox(x0, x0 + sx, -0.4, 0.02 + (patchCount % 8) * 0.01, z0, z0 + sz, color, material, { CastShadow = false, CanCollide = false })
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
	-- Las cantidades están pensadas para tramos de 240: se escalan al largo real y a la densidad elegida
	count = math.max(1, math.floor(count * (Config.World.DecorDensity or 1) * (L / 240) + 0.5))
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

-- Fila de decoración al pie de las paredes (a ambos lados), con el estilo de cada zona: así los bordes del mapa no
-- quedan vacíos. Evita la arena del jefe. En el Cielo y el Espacio (islas) va algo más adentro, sobre la isla.
local WALL_FOOT = {
	Playa = function(d, p, rng) if rng:NextNumber() < 0.6 then Props.palm(d, p, rng) else Props.bush(d, p, rng, rgb(90, 214, 110)) end end,
	Selva = function(d, p, rng) if rng:NextNumber() < 0.7 then Props.jungleTree(d, p, rng) else Props.bush(d, p, rng) end end,
	Volcan = function(d, p, rng) if rng:NextNumber() < 0.6 then Props.obsidian(d, p, rng) else Props.rock(d, p, rng, rgb(255, 150, 120)) end end,
	Glaciar = function(d, p, rng) if rng:NextNumber() < 0.7 then Props.pine(d, p, rng) else Props.iceCrystal(d, p, rng) end end,
	Cielo = function(d, p, rng) if rng:NextNumber() < 0.6 then Props.bush(d, p, rng, rgb(255, 190, 225)) else Props.flower(d, p, rng) end end,
	Espacio = function(d, p, rng) Props.neonCrystal(d, p, rng, if rng:NextNumber() < 0.5 then rgb(190, 110, 255) else rgb(90, 210, 255)) end,
}

local function decorWallFoot(ctx)
	local fn = WALL_FOOT[ctx.Zone.Id]
	if not fn then
		return
	end
	local rng = Random.new(SEED + ctx.Index * 313)
	local zEdge = if ctx.Theme.Floating then 76 else 88
	for x = ctx.X0 + 6, ctx.X1 - 6, 11 do
		for _, side in { -1, 1 } do
			local px = x + rng:NextNumber(-3, 3)
			local pz = side * (zEdge - rng:NextNumber(0, 5))
			local dx, dz = px - ctx.XB, pz - ctx.ArenaZ
			if dx * dx + dz * dz > (ARENA_R + 8) ^ 2 then
				fn(ctx.Decor, Vector3.new(px, 0, pz), rng)
			end
		end
	end
end

-- Monumento grande de cada zona, en el lado del camino opuesto a la arena del jefe (z = -Side): faro y castillo de
-- arena, templo escalonado, calavera de obsidiana, iglú y arco de hielo, templo dorado con globos, cohete y antena.
local LANDMARKS = {}

local function lp(ctx, name: string, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, opts)
	return Props.part(ctx.Decor, name, shape, size, cf, color, material or SP, opts or { CastShadow = false })
end
local BLOCK, BALLS, CYL, WEDGE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- cilindro vertical
local DECO = { CanCollide = false, CastShadow = false }

LANDMARKS.Playa = function(ctx, z)
	-- Faro a rayas rojo/blanco con luz giratoria (neón) en la orilla
	local x = ctx.X0 + 95
	for i = 0, 5 do
		lp(ctx, "Faro", CYL, Vector3.new(4, 8 - i * 0.4, 8 - i * 0.4), CFrame.new(x, 2 + i * 4, z) * UPRIGHT, if i % 2 == 0 then rgb(255, 80, 80) else rgb(255, 255, 255))
	end
	lp(ctx, "FaroBalcon", CYL, Vector3.new(0.8, 7.5, 7.5), CFrame.new(x, 24.2, z) * UPRIGHT, rgb(60, 60, 70))
	local lamp = lp(ctx, "FaroLuz", CYL, Vector3.new(3.5, 4.6, 4.6), CFrame.new(x, 26.4, z) * UPRIGHT, rgb(255, 240, 140), M.Neon, DECO)
	Props.addLight(lamp, rgb(255, 240, 140), 2, 40)
	lp(ctx, "FaroTecho", BALLS, Vector3.new(5.4, 4, 5.4), CFrame.new(x, 28.6, z), rgb(255, 80, 80))
	-- Castillo de arena
	local cx, cz = ctx.X0 + 55, z - 10 * math.sign(z)
	lp(ctx, "Castillo", BLOCK, Vector3.new(12, 4, 12), CFrame.new(cx, 2, cz), C.Sand2)
	for _, o in { Vector3.new(-5, 0, -5), Vector3.new(5, 0, -5), Vector3.new(-5, 0, 5), Vector3.new(5, 0, 5) } do
		lp(ctx, "Torre", CYL, Vector3.new(7, 3.4, 3.4), CFrame.new(cx + o.X, 3.5, cz + o.Z) * UPRIGHT, C.Sand)
		lp(ctx, "Almena", WEDGE, Vector3.new(3.4, 2, 3.4), CFrame.new(cx + o.X, 8, cz + o.Z), C.Sand2)
	end
	lp(ctx, "Torreon", CYL, Vector3.new(6, 5, 5), CFrame.new(cx, 7, cz) * UPRIGHT, C.Sand)
	lp(ctx, "Bandera", BLOCK, Vector3.new(0.2, 4, 0.2), CFrame.new(cx, 12, cz), rgb(120, 80, 50), SP, DECO)
	lp(ctx, "Tela", BLOCK, Vector3.new(0.1, 1.6, 2.6), CFrame.new(cx, 13, cz + 1.3), rgb(255, 80, 80), SP, DECO)
	-- Tablas de surf clavadas en la arena
	for i = 0, 2 do
		lp(ctx, "Surf", BALLS, Vector3.new(1, 9, 3), CFrame.new(ctx.X0 + 75 + i * 4, 4, z + 4 * math.sign(z)) * CFrame.Angles(0, 0, math.rad(-8 + i * 8)), ({ rgb(80, 200, 255), rgb(255, 200, 60), rgb(255, 110, 180) })[i + 1])
	end
end

LANDMARKS.Selva = function(ctx, z)
	-- Templo escalonado con escalera, antorchas y gema en la cima
	local x = ctx.X0 + 95
	local stone, moss = rgb(186, 176, 140), rgb(110, 170, 90)
	for i = 0, 4 do
		local w = 30 - i * 5.5
		lp(ctx, "Templo", BLOCK, Vector3.new(w, 4, w), CFrame.new(x, 2 + i * 4, z), if i % 2 == 0 then stone else moss)
	end
	lp(ctx, "Santuario", BLOCK, Vector3.new(6, 5, 6), CFrame.new(x, 22.5, z), stone)
	lp(ctx, "Puerta", BLOCK, Vector3.new(2.4, 3.4, 0.4), CFrame.new(x, 22, z - math.sign(z) * 3.05), rgb(40, 35, 30), SP, DECO)
	local gem = lp(ctx, "Gema", BLOCK, Vector3.new(2.4, 2.4, 2.4), CFrame.new(x, 27, z) * CFrame.Angles(math.rad(45), 0, math.rad(45)), rgb(60, 230, 120), M.Neon, DECO)
	Props.addLight(gem, rgb(60, 230, 120), 1.5, 30)
	-- Escalera hacia el camino
	for i = 0, 9 do
		lp(ctx, "Escalon", BLOCK, Vector3.new(6, 2, 2.4), CFrame.new(x, 1 + i * 2, z - math.sign(z) * (15 - i * 1.25)), rgb(205, 195, 160))
	end
	for _, dx in { -5, 5 } do
		lp(ctx, "Antorcha", CYL, Vector3.new(5, 0.6, 0.6), CFrame.new(x + dx, 2.5, z - math.sign(z) * 17) * UPRIGHT, rgb(120, 80, 50))
		local flame = lp(ctx, "Llama", BALLS, Vector3.new(1.3, 1.8, 1.3), CFrame.new(x + dx, 5.6, z - math.sign(z) * 17), rgb(255, 160, 40), M.Neon, DECO)
		Props.addLight(flame, rgb(255, 160, 40), 1, 16)
	end
end

LANDMARKS.Volcan = function(ctx, z)
	-- Calavera gigante de obsidiana con ojos de lava
	local x = ctx.X0 + 48
	local dark = rgb(70, 50, 70)
	lp(ctx, "Calavera", BALLS, Vector3.new(20, 18, 20), CFrame.new(x, 9, z), dark)
	lp(ctx, "Mandibula", BLOCK, Vector3.new(12, 5, 10), CFrame.new(x - 5, 2.5, z), dark)
	for _, dz in { -4, 4 } do
		local eye = lp(ctx, "OjoLava", BALLS, Vector3.new(4, 4.4, 4.4), CFrame.new(x - 8.4, 11, z + dz), rgb(255, 120, 30), M.Neon, DECO)
		Props.addLight(eye, rgb(255, 120, 30), 1.5, 24)
	end
	lp(ctx, "Nariz", WEDGE, Vector3.new(2.5, 2.5, 1.5), CFrame.new(x - 9.2, 7.5, z) * CFrame.Angles(0, math.rad(90), 0), rgb(30, 20, 30), SP, DECO)
	for i = -2, 2 do
		lp(ctx, "Diente", BLOCK, Vector3.new(1.2, 1.8, 1.6), CFrame.new(x - 10.6, 4.2, z + i * 2), rgb(240, 230, 210), SP, DECO)
	end
	-- Pilares de obsidiana con brasas
	for i = 0, 3 do
		local px = ctx.X0 + 20 + i * 16
		local h = 8 + (i % 2) * 5
		lp(ctx, "Pilar", BLOCK, Vector3.new(3, h, 3), CFrame.new(px, h / 2, z * 0.62) * CFrame.Angles(0, i, 0), rgb(50, 35, 60))
		lp(ctx, "Brasa", BALLS, Vector3.new(2, 2, 2), CFrame.new(px, h + 0.8, z * 0.62), rgb(255, 150, 40), M.Neon, DECO)
	end
end

LANDMARKS.Glaciar = function(ctx, z)
	-- Iglú con entrada, muñeco de nieve y arco de hielo
	local x = ctx.X0 + 85
	lp(ctx, "Iglu", BALLS, Vector3.new(18, 16, 18), CFrame.new(x, 0, z), rgb(245, 250, 255))
	for i = 1, 3 do
		lp(ctx, "IgluLinea", CYL, Vector3.new(0.3, 18.2 - i * 3, 18.2 - i * 3), CFrame.new(x, i * 2.2, z) * UPRIGHT, rgb(200, 225, 245), SP, DECO)
	end
	lp(ctx, "Entrada", CYL, Vector3.new(6, 6, 6), CFrame.new(x, 2.4, z - math.sign(z) * 8) * CFrame.Angles(0, math.rad(90), 0), rgb(240, 248, 255), SP, { CastShadow = false, CanCollide = false })
	lp(ctx, "Hueco", CYL, Vector3.new(6.2, 4, 4), CFrame.new(x, 2, z - math.sign(z) * 8) * CFrame.Angles(0, math.rad(90), 0), rgb(40, 60, 90), SP, DECO)
	-- Arco de hielo
	local ax = ctx.X0 + 40
	for _, dz in { -9, 9 } do
		lp(ctx, "ArcoHielo", BLOCK, Vector3.new(3, 14, 3), CFrame.new(ax, 7, z + dz), C.Ice, M.Ice, { CastShadow = false, Transparency = 0.15 })
	end
	lp(ctx, "ArcoHielo", BLOCK, Vector3.new(3, 3, 21), CFrame.new(ax, 15.5, z), C.Ice, M.Ice, { CastShadow = false, Transparency = 0.15 })
	for i = -3, 3 do
		lp(ctx, "Carambano", WEDGE, Vector3.new(1, 2.4, 1), CFrame.new(ax, 12.8, z + i * 2.6) * CFrame.Angles(math.rad(180), 0, 0), rgb(200, 240, 255), M.Ice, DECO)
	end
end

LANDMARKS.Cielo = function(ctx, z)
	-- Templo dorado (columnas + cúpula) y globos aerostáticos
	local x = ctx.X0 + 95
	lp(ctx, "Base", CYL, Vector3.new(2, 26, 26), CFrame.new(x, 1, z) * UPRIGHT, rgb(250, 250, 255))
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		lp(ctx, "Columna", CYL, Vector3.new(14, 2.2, 2.2), CFrame.new(x + math.cos(a) * 10.5, 9, z + math.sin(a) * 10.5) * UPRIGHT, rgb(255, 255, 255))
	end
	lp(ctx, "Techo", CYL, Vector3.new(1.6, 25, 25), CFrame.new(x, 16.8, z) * UPRIGHT, rgb(255, 225, 120))
	lp(ctx, "Cupula", BALLS, Vector3.new(20, 14, 20), CFrame.new(x, 18, z), rgb(255, 215, 90))
	local orb = lp(ctx, "Orbe", BALLS, Vector3.new(4, 4, 4), CFrame.new(x, 6, z), rgb(255, 240, 150), M.Neon, DECO)
	Props.addLight(orb, rgb(255, 240, 150), 1.5, 30)
	local rng = Random.new(SEED + 555)
	local colors = { rgb(255, 110, 150), rgb(110, 200, 255), rgb(255, 210, 80), rgb(170, 130, 255) }
	for i = 1, 4 do
		local bx = ctx.X0 + 25 + i * 30
		local bz = (if i % 2 == 0 then 1 else -1) * rng:NextNumber(55, 85)
		local by = rng:NextNumber(30, 48)
		local col = colors[i]
		lp(ctx, "Globo", BALLS, Vector3.new(12, 14, 12), CFrame.new(bx, by, bz), col, SP, DECO)
		lp(ctx, "GloboFranja", CYL, Vector3.new(2, 12.2, 12.2), CFrame.new(bx, by, bz) * UPRIGHT, col:Lerp(Color3.new(1, 1, 1), 0.5), SP, DECO)
		lp(ctx, "Cesta", BLOCK, Vector3.new(3, 2.4, 3), CFrame.new(bx, by - 10, bz), rgb(160, 110, 60), M.Wood, DECO)
		for _, o in { Vector3.new(-1.3, 0, -1.3), Vector3.new(1.3, 0, 1.3) } do
			lp(ctx, "Cuerda", BLOCK, Vector3.new(0.15, 4, 0.15), CFrame.new(bx + o.X, by - 7, bz + o.Z), rgb(90, 70, 50), SP, DECO)
		end
	end
end

LANDMARKS.Espacio = function(ctx, z)
	-- Cohete en su plataforma y antena parabólica
	local x = ctx.X0 + 95
	lp(ctx, "Plataforma", CYL, Vector3.new(1.4, 20, 20), CFrame.new(x, 0.7, z) * UPRIGHT, rgb(120, 120, 140))
	lp(ctx, "Cohete", CYL, Vector3.new(22, 7, 7), CFrame.new(x, 13, z) * UPRIGHT, rgb(245, 245, 250))
	lp(ctx, "Punta", BALLS, Vector3.new(7, 10, 7), CFrame.new(x, 24, z), rgb(255, 80, 80))
	for _, y in { 8, 16 } do
		lp(ctx, "Franja", CYL, Vector3.new(1, 7.2, 7.2), CFrame.new(x, y, z) * UPRIGHT, rgb(255, 80, 80), SP, DECO)
	end
	local window = lp(ctx, "Ventana", CYL, Vector3.new(0.6, 2.6, 2.6), CFrame.new(x - 3.4, 17, z), rgb(120, 220, 255), M.Neon, DECO)
	Props.addLight(window, rgb(120, 220, 255), 1, 14)
	for i = 0, 3 do
		local a = i * math.pi / 2
		lp(ctx, "Aleta", WEDGE, Vector3.new(0.8, 6, 4), CFrame.new(x + math.cos(a) * 4.5, 4.5, z + math.sin(a) * 4.5) * CFrame.Angles(0, -a + math.pi / 2, 0), rgb(255, 80, 80))
	end
	local fire = lp(ctx, "Escape", BALLS, Vector3.new(4, 3, 4), CFrame.new(x, 2, z), rgb(255, 170, 60), M.Neon, DECO)
	Props.addLight(fire, rgb(255, 170, 60), 1.5, 20)
	-- Antena parabólica
	local ax, az = ctx.X0 + 45, z * 0.85
	lp(ctx, "Mastil", CYL, Vector3.new(8, 1.2, 1.2), CFrame.new(ax, 4, az) * UPRIGHT, rgb(190, 190, 205))
	lp(ctx, "Plato", BALLS, Vector3.new(2.5, 12, 12), CFrame.new(ax, 10, az) * CFrame.Angles(0, 0, math.rad(35)), rgb(225, 225, 235))
	local tip = lp(ctx, "Receptor", BALLS, Vector3.new(1.4, 1.4, 1.4), CFrame.new(ax - 3.4, 12.6, az), rgb(90, 255, 230), M.Neon, DECO)
	Props.addLight(tip, rgb(90, 255, 230), 1, 14)
end

local function buildLandmark(ctx)
	local fn = LANDMARKS[ctx.Zone.Id]
	if fn then
		local ok, err = pcall(fn, ctx, -ctx.Side * 50)
		if not ok then
			warn("[WorldBuilder] Monumento de " .. ctx.Zone.Id .. ": " .. tostring(err))
		end
	end
end

-- Flechas en el camino que señalan la entrada a la arena del jefe
local function buildBossArrows(ctx)
	local trim = ctx.Theme.Arch.Trim
	local flat = { CanCollide = false, CastShadow = false, CanTouch = false }
	for k = 0, 2 do
		local zc = ctx.Side * (ROAD_HALF - 14 + k * 5)
		for _, dx in { -1, 1 } do
			-- Dos barras en V (">" apuntando hacia la arena)
			Props.part(ctx.Decor, "FlechaJefe", BLOCK, Vector3.new(1.2, 0.08, 5), CFrame.new(ctx.XB + dx * 1.6, ROAD_TOP + 0.05, zc) * CFrame.Angles(0, -ctx.Side * dx * math.rad(40), 0), trim, M.Neon, flat)
		end
	end
	-- Cartel flotante sobre la entrada de la arena
	local sign = Props.part(ctx.Decor, "CartelJefe", BLOCK, Vector3.new(1, 1, 1), CFrame.new(ctx.XB, 16, ctx.Side * (ROAD_HALF + 2)), trim, SP, { CanCollide = false, CastShadow = false, Transparency = 1 })
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(260, 60)
	gui.MaxDistance = 220
	gui.LightInfluence = 0
	gui.Parent = sign
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	local boss = Config.BossByZoneId[ctx.Zone.Id]
	label.Text = "⚔️ " .. (if boss then boss.Name else "JEFE")
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = trim:Lerp(Color3.new(0, 0, 0), 0.5)
	stroke.Parent = label
end

-- Genera el tramo de la zona `index` dentro de `folder` (Workspace.Zones/<Id>). Crea Platform (invisible), Start y
-- BossSpawn (centro de la arena del jefe), contrato de ZoneService/BossService.
function WorldBuilder.populateZone(index: number, folder: Folder)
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
	buildLandmark(ctx)
	buildBossArrows(ctx)
	decorWallFoot(ctx)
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

-- Límite del mapa: una PARED lisa que rodea TODO el mapa (Base + zonas), pintada en cada tramo con el color de su zona
-- (WALL_COLORS) y con un remate más claro arriba, sin
-- Terrain ni montañas realistas. La zona jugable es x in [xMin, xMax], |z| <= WALL_Z. La pared visible es sólida y
-- encima lleva una pared invisible muy alta para que nadie la salte. Pocas Parts grandes = mapa ligero y nítido.
local WALL_Z = 96 -- cara interior de la pared (las parcelas llegan a |z| = 94 y el camino a 20)

-- Color de la pared en cada tramo (tono vivo de la zona, algo más oscuro que su suelo para que destaque)
local WALL_COLORS = {
	Base = rgb(96, 196, 104),
	Playa = rgb(244, 196, 110),
	Selva = rgb(52, 168, 84),
	Volcan = rgb(214, 74, 58),
	Glaciar = rgb(130, 200, 255),
	Cielo = rgb(255, 176, 220),
	Espacio = rgb(92, 62, 190),
}

function WorldBuilder.buildBoundary(parent: Instance)
	terrain:Clear() -- por si el lugar guardaba Terrain de versiones anteriores (montañas)
	local xMin = Config.World.BaseStartX
	local xMax = Config.getZoneX0(#Config.Zones + 1) + 60 -- incluye la isla final del Espacio
	local color = Config.World.WallColor or rgb(96, 196, 104)
	local height = Config.World.WallHeight or 70
	local folder = Instance.new("Folder")
	folder.Name = "Limites"
	folder.Parent = parent

	local T = 8 -- grosor de la pared visible
	local lenX = xMax - xMin + 2 * T
	local cxm = (xMin + xMax) / 2
	local yBottom = -20 -- baja por debajo del suelo (las islas del Cielo/Espacio están más bajas)
	local hVis = height - yBottom
	local yVis = yBottom + hVis / 2
	local function wall(name: string, size: Vector3, position: Vector3, wallColor: Color3)
		local w = Props.part(folder, name, Enum.PartType.Block, size, CFrame.new(position), wallColor, SP, { CastShadow = false })
		w.CanCollide = true
		-- Franja más clara arriba (remate cartoon), sin colisión
		local trim = Props.part(folder, name .. "Remate", Enum.PartType.Block, Vector3.new(size.X + 0.4, 2, size.Z + 0.4), CFrame.new(position + Vector3.new(0, size.Y / 2 + 1, 0)), wallColor:Lerp(Color3.new(1, 1, 1), 0.45), SP, { CastShadow = false, CanCollide = false })
		trim.CanQuery = false
		return w
	end
	-- Norte y sur: un tramo por zona con el color de esa zona (la Base con el suyo)
	local segments = { { x0 = xMin - T, x1 = Config.World.BaseLength, color = WALL_COLORS.Base } }
	for i, zone in Config.Zones do
		local x0 = Config.getZoneX0(i)
		local x1 = if i == #Config.Zones then xMax + T else Config.getZoneX0(i + 1)
		table.insert(segments, { x0 = x0, x1 = x1, color = WALL_COLORS[zone.Id] or color })
	end
	for i, seg in segments do
		local len = seg.x1 - seg.x0
		local cx = (seg.x0 + seg.x1) / 2
		wall("ParedNorte" .. i, Vector3.new(len, hVis, T), Vector3.new(cx, yVis, WALL_Z + T / 2), seg.color)
		wall("ParedSur" .. i, Vector3.new(len, hVis, T), Vector3.new(cx, yVis, -WALL_Z - T / 2), seg.color)
	end
	wall("ParedOeste", Vector3.new(T, hVis, 2 * WALL_Z), Vector3.new(xMin - T / 2, yVis, 0), WALL_COLORS.Base)
	wall("ParedEste", Vector3.new(T, hVis, 2 * WALL_Z), Vector3.new(xMax + T / 2, yVis, 0), WALL_COLORS[Config.Zones[#Config.Zones].Id] or color)

	-- Extensión invisible por encima para que no se pueda saltar la pared
	local H = 600
	local function invisible(name: string, size: Vector3, position: Vector3)
		local w = invisiblePart(name, size, position, folder)
		w.CanCollide = true
		w.CanQuery = false
		return w
	end
	local yInv = height + H / 2
	invisible("TopeNorte", Vector3.new(lenX, H, T), Vector3.new(cxm, yInv, WALL_Z + T / 2))
	invisible("TopeSur", Vector3.new(lenX, H, T), Vector3.new(cxm, yInv, -WALL_Z - T / 2))
	invisible("TopeOeste", Vector3.new(T, H, 2 * WALL_Z), Vector3.new(xMin - T / 2, yInv, 0))
	invisible("TopeEste", Vector3.new(T, H, 2 * WALL_Z), Vector3.new(xMax + T / 2, yInv, 0))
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


-- Suelo de la Base: césped verde liso detrás y alrededor de las 4 parcelas (que van en fila, mirando a +X), una plaza
-- crema delante de todas las entradas y el camino que sale de la plaza hacia la primera zona, con farolas, setos, flores y
-- el arco "BASE". Las parcelas (cada una con su color pastel) las coloca PlotService encima.
function WorldBuilder.buildBase(parent: Instance)
	local rng = Random.new(SEED + 99)
	local P = Config.Plot
	local len = Config.World.BaseLength
	local x0, x1, zExt = Config.World.BaseStartX, len, 100
	local front = P.FrontX
	local rowHalf = P.Count * P.CellSize / 2 -- medio ancho de la fila de parcelas
	fillBox(x0, x1, -8, 0, -zExt, zExt, C.Grass)
	-- Plaza delante de las entradas (de lado a lado de la fila) y camino hacia la primera zona
	local plazaEnd = front + 14
	fillBox(front, plazaEnd, -0.5, 0.1, -rowHalf, rowHalf, C.Sidewalk)
	fillBox(plazaEnd, x1, -0.5, ROAD_TOP, -ROAD_HALF, ROAD_HALF, C.Pavement)

	local decor = Instance.new("Folder")
	decor.Name = "BaseDecor"
	decor.Parent = parent
	local neon = rgb(120, 220, 255)
	local flat = { CanCollide = false, CastShadow = false, CanTouch = false }
	-- Bordes de colores del camino (rosa / amarillo / celeste / lila)
	local curbColors = { rgb(255, 130, 180), rgb(255, 224, 90), rgb(100, 200, 255), rgb(190, 140, 255) }
	for _, side in { -1, 1 } do
		local k = 0
		for x = plazaEnd, len - 6, 6 do
			k += 1
			Props.part(decor, "Bordillo", Enum.PartType.Block, Vector3.new(6, 0.3, 1.2), CFrame.new(x + 3, 0.15, side * (ROAD_HALF - 0.6)), curbColors[k % #curbColors + 1], SP, flat)
		end
	end
	-- Borde de la plaza (bordillos de colores a lo largo del frente)
	local k = 0
	for z = -rowHalf, rowHalf - 6, 6 do
		k += 1
		if math.abs(z + 3) > ROAD_HALF then -- sin bordillo donde empieza el camino
			Props.part(decor, "Bordillo", Enum.PartType.Block, Vector3.new(1.2, 0.3, 6), CFrame.new(plazaEnd - 0.6, 0.15, z + 3), curbColors[k % #curbColors + 1], SP, flat)
		end
	end
	-- Farolas en la plaza, entre parcelas
	for i = 0, P.Count do
		local z = (i - P.Count / 2) * P.CellSize
		if math.abs(z) < ROAD_HALF + 2 then
			continue -- sin farola delante del camino
		end
		Props.lamp(decor, Vector3.new(front + 3, 0, math.clamp(z, -rowHalf + 2, rowHalf - 2)), neon)
	end
	-- Setos y flores a los lados del camino, delante de la plaza
	for x = plazaEnd + 4, x1 - 4, 7 do
		for _, side in { -1, 1 } do
			Props.bush(decor, Vector3.new(x, 0, side * (zExt - 6)), rng, rgb(70, 214, 100))
		end
	end
	for _ = 1, 20 do
		local z = (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(ROAD_HALF + 4, zExt - 10)
		Props.flower(decor, Vector3.new(rng:NextNumber(plazaEnd + 3, x1 - 3), 0, z), rng)
	end
	-- Fuente en el centro de la plaza (entre las parcelas 2 y 3, sin tapar ninguna entrada)
	local fx, fz = front + 7, 0
	local upright = CFrame.Angles(0, 0, math.rad(90))
	Props.part(decor, "FuenteBorde", Enum.PartType.Cylinder, Vector3.new(1.4, 10, 10), CFrame.new(fx, 0.7, fz) * upright, rgb(255, 250, 240), SP)
	Props.part(decor, "FuenteAgua", Enum.PartType.Cylinder, Vector3.new(0.3, 8.6, 8.6), CFrame.new(fx, 1.25, fz) * upright, rgb(90, 210, 255), M.Glass, { CanCollide = false, CastShadow = false, Transparency = 0.25 })
	Props.part(decor, "FuentePilar", Enum.PartType.Cylinder, Vector3.new(4, 1.4, 1.4), CFrame.new(fx, 3, fz) * upright, rgb(255, 250, 240), SP)
	Props.part(decor, "FuenteCuenco", Enum.PartType.Cylinder, Vector3.new(0.8, 4.4, 4.4), CFrame.new(fx, 5, fz) * upright, rgb(255, 225, 120), SP, { CastShadow = false })
	local spout = Props.part(decor, "FuenteChorro", Enum.PartType.Ball, Vector3.new(1.4, 1.4, 1.4), CFrame.new(fx, 5.8, fz), rgb(140, 230, 255), M.Neon, { CanCollide = false, CastShadow = false, Transparency = 0.2 })
	local water = Instance.new("ParticleEmitter")
	water.Color = ColorSequence.new(rgb(170, 235, 255), rgb(90, 200, 255))
	water.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.2) })
	water.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.8) })
	water.Lifetime = NumberRange.new(0.9, 1.2)
	water.Speed = NumberRange.new(8, 10)
	water.SpreadAngle = Vector2.new(18, 18)
	water.Acceleration = Vector3.new(0, -22, 0)
	water.Rate = 40
	water.EmissionDirection = Enum.NormalId.Top
	water.Parent = spout
	-- Fila de árboles redondos detrás de las parcelas (la franja de césped junto a la pared)
	for z = -rowHalf + 4, rowHalf - 4, 12 do
		Props.jungleTree(decor, Vector3.new(x0 + 5, 0, z + rng:NextNumber(-2, 2)), rng)
	end

	-- Arco de la Base al final de la plaza, donde empieza el camino hacia los jefes
	local theme = { Pillar = rgb(255, 255, 255), PillarMaterial = SP, Trim = neon }
	Props.arch(decor, CFrame.lookAt(Vector3.new(plazaEnd + 6, 0, 0), Vector3.new(plazaEnd + 100, 0, 0)), "JEFES", "Sigue el camino para luchar", theme, rgb(255, 140, 190), rgb(120, 110, 255), Config.World.RoadWidth + 6)
end

return WorldBuilder
