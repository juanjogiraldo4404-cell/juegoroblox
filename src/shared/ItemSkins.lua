--!nonstrict
-- Skins de los objetos de botín: cada objeto tiene su propio modelito hecho de Parts (sin assets), con la forma de lo que
-- es (concha, ancla, corona, cofre, cristal, dragón...). Lo usan el servidor (pedestales de la parcela) y el cliente
-- (iconos 3D del inventario y aviso de botín en el centro de la pantalla).
--
-- ItemSkins.build(itemId, height) -> Model con la base en (0, 0, 0) y WorldPivot ahí: el llamador hace PivotTo.
-- Las piezas van ancladas, sin colisión ni consultas. Cada forma se diseña en una caja de ~2x2x2 y se escala a `height`.

local ItemSkins = {}

local M = Enum.Material
local BLOCK, BALL, CYL, WEDGE = Enum.PartType.Block, Enum.PartType.Ball, Enum.PartType.Cylinder, Enum.PartType.Wedge

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local WHITE, BLACK, GOLD = rgb(255, 255, 255), rgb(30, 30, 35), rgb(255, 205, 60)

-- Recetas: nombre del objeto -> { forma, color principal }
local RECIPES = {
	-- Playa
	["Concha Rota"] = { "shell", rgb(255, 205, 185) },
	["Estrella de Mar Seca"] = { "star", rgb(235, 140, 80) },
	["Cubo de Arena"] = { "bucket", rgb(255, 90, 90) },
	["Perla Azul"] = { "pearl", rgb(120, 190, 255) },
	["Ancla Oxidada"] = { "anchor", rgb(160, 95, 60) },
	["Caracola Cantora"] = { "conch", rgb(255, 175, 200) },
	["Tridente de Coral"] = { "trident", rgb(255, 120, 110) },
	["Corona de Algas"] = { "crown", rgb(60, 170, 90) },
	["Cofre del Pirata"] = { "chest", rgb(140, 90, 50) },
	["Brújula Dorada"] = { "compass", GOLD },
	["Pinza Imperial"] = { "claw", rgb(255, 90, 70) },
	["Kraken Embotellado"] = { "bottle", rgb(150, 80, 210) },
	["Moneda de Atlantis"] = { "coin", rgb(80, 230, 220) },
	["Sirena Fantasma"] = { "ghost", rgb(150, 240, 255) },
	-- Selva
	["Hoja Gigante"] = { "leaf", rgb(70, 190, 80) },
	["Banana Madura"] = { "banana", rgb(255, 220, 60) },
	["Liana Trenzada"] = { "coil", rgb(80, 150, 60) },
	["Máscara Tribal"] = { "mask", rgb(200, 120, 60) },
	["Colmillo de Jaguar"] = { "fang", rgb(250, 245, 230) },
	["Orquídea Rara"] = { "flower", rgb(230, 110, 220) },
	["Tótem Musgoso"] = { "totem", rgb(120, 150, 90) },
	["Tambor Ancestral"] = { "drum", rgb(170, 100, 60) },
	["Ídolo Dorado"] = { "idol", GOLD },
	["Corazón de la Selva"] = { "heart", rgb(80, 210, 110) },
	["Puño del Gorila"] = { "fist", rgb(90, 70, 60) },
	["Árbol Milenario"] = { "tree", rgb(60, 170, 70) },
	["Espíritu de Kong"] = { "ghost", rgb(120, 255, 160) },
	["Ojo del Templo Perdido"] = { "eye", rgb(60, 230, 120) },
	-- Volcán
	["Ceniza Ardiente"] = { "rocks", rgb(95, 85, 85) },
	["Piedra Pómez"] = { "rocks", rgb(205, 200, 185) },
	["Carbón Candente"] = { "rocks", rgb(45, 40, 40) },
	["Obsidiana Pulida"] = { "crystal", rgb(55, 40, 80) },
	["Azufre Brillante"] = { "crystal", rgb(240, 230, 60) },
	["Gota de Magma"] = { "drop", rgb(255, 100, 30) },
	["Núcleo de Basalto"] = { "core", rgb(85, 75, 75) },
	["Martillo Fundido"] = { "hammer", rgb(255, 120, 40) },
	["Corazón de Magma"] = { "heart", rgb(255, 80, 30) },
	["Yelmo de Obsidiana"] = { "helmet", rgb(55, 45, 75) },
	["Cráter Eterno"] = { "volcano", rgb(120, 65, 55) },
	["Dragón de Ceniza"] = { "dragon", rgb(95, 85, 95) },
	["Alma del Volcán"] = { "flame", rgb(255, 120, 30) },
	["Fragmento de Ragnarok"] = { "crystal", rgb(255, 60, 40) },
	-- Glaciar
	["Copo de Nieve"] = { "snowflake", rgb(220, 240, 255) },
	["Carámbano"] = { "icicle", rgb(170, 220, 255) },
	["Bola de Nieve"] = { "snowball", WHITE },
	["Cristal de Hielo"] = { "crystal", rgb(140, 210, 255) },
	["Bufanda Polar"] = { "coil", rgb(230, 70, 70) },
	["Piel de Yeti"] = { "pelt", rgb(240, 240, 250) },
	["Garra Congelada"] = { "claw", rgb(150, 210, 255) },
	["Lanza de Escarcha"] = { "spear", rgb(150, 220, 255) },
	["Corona de Ventisca"] = { "crown", rgb(190, 230, 255) },
	["Zafiro Ártico"] = { "gem", rgb(40, 90, 255) },
	["Aliento de Invierno"] = { "swirl", rgb(190, 240, 255) },
	["Mamut Congelado"] = { "beast", rgb(150, 110, 90) },
	["Aurora Eterna"] = { "swirl", rgb(100, 255, 180) },
	["Corazón del Cero Absoluto"] = { "heart", rgb(150, 230, 255) },
	-- Cielo
	["Pluma de Tormenta"] = { "feather", rgb(120, 130, 165) },
	["Nube Gris"] = { "cloud", rgb(175, 175, 190) },
	["Chispa Estática"] = { "spark", rgb(255, 240, 80) },
	["Gota de Trueno"] = { "drop", rgb(120, 160, 255) },
	["Viento Embotellado"] = { "bottle", rgb(200, 240, 255) },
	["Pluma Plateada"] = { "feather", rgb(215, 220, 235) },
	["Relámpago Enjaulado"] = { "cage", rgb(255, 230, 60) },
	["Ala de Tempestad"] = { "wing", rgb(150, 170, 255) },
	["Huevo de Fénix"] = { "egg", rgb(255, 140, 40) },
	["Cetro del Rayo"] = { "scepter", rgb(255, 220, 60) },
	["Ojo del Huracán"] = { "eye", rgb(130, 180, 255) },
	["Trono de Nubes"] = { "throne", rgb(245, 245, 255) },
	["Ceniza Renacida"] = { "flame", rgb(255, 100, 40) },
	["Tormenta Primordial"] = { "storm", rgb(90, 90, 140) },
	-- Espacio
	["Polvo Estelar"] = { "dust", rgb(255, 230, 150) },
	["Fragmento de Meteorito"] = { "rocks", rgb(115, 90, 80) },
	["Roca Lunar"] = { "rocks", rgb(190, 190, 200) },
	["Cristal Cósmico"] = { "crystal", rgb(200, 100, 255) },
	["Casco de Astronauta"] = { "helmet", rgb(240, 240, 250) },
	["Cometa Pequeño"] = { "comet", rgb(120, 220, 255) },
	["Núcleo de Nebulosa"] = { "core", rgb(220, 90, 255) },
	["Anillo de Saturno"] = { "planet", rgb(240, 200, 130) },
	["Corona del Titán"] = { "crown", rgb(160, 100, 255) },
	["Estrella Fugaz"] = { "star", rgb(255, 230, 80) },
	["Corazón de Supernova"] = { "heart", rgb(255, 180, 60) },
	["Singularidad Embotellada"] = { "bottle", rgb(40, 25, 60) },
	["Universo en Miniatura"] = { "universe", rgb(90, 60, 200) },
	["Origen de las Galaxias"] = { "swirl", rgb(180, 120, 255) },
}

-- Formas. `a(shape, size, pos, color, material?, rotDeg?, transparency?)` añade una pieza (unidades de la caja 2x2x2,
-- base en y = 0). c = color principal, d = oscuro, l = claro, r = color de la rareza.
local SHAPES = {}

SHAPES.shell = function(a, c, d, l)
	a(BALL, Vector3.new(1.9, 1.1, 1.7), Vector3.new(0, 0.55, 0), c)
	for i = -2, 2 do
		a(BLOCK, Vector3.new(0.14, 1.05, 0.3), Vector3.new(i * 0.34, 0.62, -0.62), l, nil, Vector3.new(0, 0, i * 16))
	end
	a(BLOCK, Vector3.new(0.7, 0.4, 0.5), Vector3.new(0, 0.2, 0.75), d)
end

SHAPES.conch = function(a, c, d, l)
	for i = 0, 3 do
		local s = 1.5 - i * 0.32
		a(BALL, Vector3.new(s, s, s), Vector3.new(i * 0.18, 0.4 + i * 0.42, 0), if i % 2 == 0 then c else l)
	end
	a(CYL, Vector3.new(0.9, 0.8, 0.8), Vector3.new(-0.75, 0.55, 0), l, nil, Vector3.new(0, 0, 15))
end

SHAPES.star = function(a, c, d, l, r, info)
	for i = 0, 4 do
		local ang = i * 72
		a(WEDGE, Vector3.new(0.35, 0.3, 1.0), Vector3.new(math.sin(math.rad(ang)) * 0.6, 1 + math.cos(math.rad(ang)) * 0.6, 0), c, info.Glow, Vector3.new(90, 0, -ang + 180))
	end
	a(BALL, Vector3.new(0.75, 0.75, 0.4), Vector3.new(0, 1, 0), l, info.Glow)
	if info.Trail then
		a(WEDGE, Vector3.new(0.2, 0.5, 1.6), Vector3.new(0, 0.7, 1.0), l, M.Neon, Vector3.new(0, 0, 0), 0.4)
	end
	a(CYL, Vector3.new(0.4, 0.15, 0.15), Vector3.new(0, 0.2, 0), d, nil, Vector3.new(0, 0, 90))
end

SHAPES.bucket = function(a, c, d, l)
	a(CYL, Vector3.new(1.3, 1.4, 1.4), Vector3.new(0, 0.65, 0), c, nil, Vector3.new(0, 0, 90))
	a(CYL, Vector3.new(0.2, 1.5, 1.5), Vector3.new(0, 1.3, 0), d, nil, Vector3.new(0, 0, 90))
	a(BALL, Vector3.new(1.3, 0.6, 1.3), Vector3.new(0, 1.35, 0), rgb(240, 210, 140), M.Sand)
	a(BLOCK, Vector3.new(0.1, 0.9, 0.1), Vector3.new(0, 1.7, 0.7), d, nil, Vector3.new(30, 0, 0))
	a(BLOCK, Vector3.new(0.1, 0.9, 0.1), Vector3.new(0, 1.7, -0.7), d, nil, Vector3.new(-30, 0, 0))
end

SHAPES.pearl = function(a, c, d, l)
	a(BALL, Vector3.new(1.9, 0.5, 1.6), Vector3.new(0, 0.25, 0), rgb(240, 220, 210))
	a(BALL, Vector3.new(1.9, 0.5, 1.6), Vector3.new(0.5, 1.2, 0), rgb(240, 220, 210), nil, Vector3.new(0, 0, 60))
	a(BALL, Vector3.new(0.95, 0.95, 0.95), Vector3.new(0, 0.85, 0), c, M.Glass)
end

SHAPES.anchor = function(a, c, d, l)
	a(BLOCK, Vector3.new(0.25, 1.7, 0.25), Vector3.new(0, 1.05, 0), c, M.Metal)
	a(BLOCK, Vector3.new(1.1, 0.2, 0.2), Vector3.new(0, 1.6, 0), c, M.Metal)
	a(CYL, Vector3.new(0.15, 0.5, 0.5), Vector3.new(0, 2.0, 0), d, M.Metal)
	a(BLOCK, Vector3.new(1.6, 0.25, 0.25), Vector3.new(0, 0.25, 0), c, M.Metal)
	a(WEDGE, Vector3.new(0.25, 0.5, 0.35), Vector3.new(0, 0.5, 0.75), c, M.Metal)
	a(WEDGE, Vector3.new(0.25, 0.5, 0.35), Vector3.new(0, 0.5, -0.75), c, M.Metal, Vector3.new(0, 180, 0))
end

SHAPES.trident = function(a, c, d, l)
	a(CYL, Vector3.new(2.0, 0.18, 0.18), Vector3.new(0, 1.0, 0), d, nil, Vector3.new(0, 0, 90))
	a(BLOCK, Vector3.new(0.18, 0.15, 1.0), Vector3.new(0, 1.9, 0), c)
	for _, z in { -0.45, 0, 0.45 } do
		a(WEDGE, Vector3.new(0.16, 0.6, 0.2), Vector3.new(0, 2.25, z), c, nil, Vector3.new(0, 0, 0))
	end
end

SHAPES.spear = function(a, c, d, l)
	a(CYL, Vector3.new(2.0, 0.16, 0.16), Vector3.new(0, 1.0, 0), rgb(120, 140, 160), nil, Vector3.new(0, 0, 90))
	a(BLOCK, Vector3.new(0.12, 0.8, 0.45), Vector3.new(0, 2.25, 0), c, M.Ice, Vector3.new(0, 0, 0), 0.15)
	a(WEDGE, Vector3.new(0.12, 0.4, 0.23), Vector3.new(0, 2.85, 0.11), c, M.Ice)
	a(WEDGE, Vector3.new(0.12, 0.4, 0.23), Vector3.new(0, 2.85, -0.11), c, M.Ice, Vector3.new(0, 180, 0))
end

SHAPES.crown = function(a, c, d, l, r)
	a(CYL, Vector3.new(0.7, 1.7, 1.7), Vector3.new(0, 0.35, 0), c, M.SmoothPlastic, Vector3.new(0, 0, 90))
	for i = 0, 5 do
		local ang = math.rad(i * 60)
		a(WEDGE, Vector3.new(0.3, 0.7, 0.4), Vector3.new(math.cos(ang) * 0.72, 1.05, math.sin(ang) * 0.72), c, nil, Vector3.new(0, -i * 60 + 90, 0))
		a(BALL, Vector3.new(0.22, 0.22, 0.22), Vector3.new(math.cos(ang) * 0.86, 0.4, math.sin(ang) * 0.86), r, M.Neon)
	end
end

SHAPES.chest = function(a, c, d, l)
	a(BLOCK, Vector3.new(1.8, 0.9, 1.2), Vector3.new(0, 0.45, 0), c, M.WoodPlanks)
	a(CYL, Vector3.new(1.8, 1.2, 1.2), Vector3.new(0, 0.95, 0), d, M.WoodPlanks)
	for _, x in { -0.65, 0.65 } do
		a(BLOCK, Vector3.new(0.18, 1.0, 1.26), Vector3.new(x, 0.5, 0), GOLD, M.Metal)
	end
	a(BLOCK, Vector3.new(0.3, 0.35, 0.12), Vector3.new(0, 0.85, -0.62), GOLD, M.Metal)
	a(BALL, Vector3.new(1.3, 0.5, 0.8), Vector3.new(0, 1.35, 0), GOLD, M.Neon)
end

SHAPES.compass = function(a, c, d, l)
	a(CYL, Vector3.new(0.35, 1.8, 1.8), Vector3.new(0, 0.9, 0), c, M.Metal, Vector3.new(0, 90, 0))
	a(CYL, Vector3.new(0.38, 1.45, 1.45), Vector3.new(0, 0.9, 0), rgb(250, 245, 230), nil, Vector3.new(0, 90, 0))
	a(WEDGE, Vector3.new(0.1, 0.55, 0.2), Vector3.new(0, 1.2, -0.22), rgb(230, 50, 50), M.Neon)
	a(WEDGE, Vector3.new(0.1, 0.55, 0.2), Vector3.new(0, 0.6, -0.22), rgb(60, 60, 70), nil, Vector3.new(180, 0, 0))
	a(CYL, Vector3.new(0.25, 0.35, 0.35), Vector3.new(0, 1.9, 0), c, M.Metal, Vector3.new(0, 90, 0))
end

SHAPES.claw = function(a, c, d, l)
	a(BALL, Vector3.new(1.0, 1.1, 1.0), Vector3.new(0, 0.55, 0), c)
	a(WEDGE, Vector3.new(0.6, 1.4, 0.8), Vector3.new(0, 1.55, 0.25), c, nil, Vector3.new(0, 0, 0))
	a(WEDGE, Vector3.new(0.55, 1.1, 0.7), Vector3.new(0, 1.35, -0.4), l, nil, Vector3.new(15, 180, 0))
	a(BALL, Vector3.new(0.3, 0.3, 0.3), Vector3.new(0, 0.7, 0.4), d)
end

SHAPES.bottle = function(a, c, d, l)
	a(CYL, Vector3.new(1.4, 1.2, 1.2), Vector3.new(0, 0.7, 0), rgb(210, 240, 255), M.Glass, Vector3.new(0, 0, 90), 0.5)
	a(CYL, Vector3.new(0.6, 0.5, 0.5), Vector3.new(0, 1.65, 0), rgb(210, 240, 255), M.Glass, Vector3.new(0, 0, 90), 0.5)
	a(CYL, Vector3.new(0.3, 0.55, 0.55), Vector3.new(0, 2.05, 0), rgb(150, 100, 60), M.Wood, Vector3.new(0, 0, 90))
	a(BALL, Vector3.new(0.85, 0.85, 0.85), Vector3.new(0, 0.75, 0), c, M.Neon)
	for i = 0, 2 do
		a(BLOCK, Vector3.new(0.12, 0.6, 0.12), Vector3.new(math.cos(i * 2.1) * 0.3, 0.35, math.sin(i * 2.1) * 0.3), d, nil, Vector3.new(i * 25, 0, 20))
	end
end

SHAPES.coin = function(a, c, d, l)
	a(CYL, Vector3.new(0.3, 1.8, 1.8), Vector3.new(0, 0.95, 0), c, M.Neon, Vector3.new(0, 90, 0))
	a(CYL, Vector3.new(0.34, 1.3, 1.3), Vector3.new(0, 0.95, 0), d, nil, Vector3.new(0, 90, 0))
	a(WEDGE, Vector3.new(0.1, 0.6, 0.2), Vector3.new(0, 1.05, -0.2), l, M.Neon)
end

SHAPES.ghost = function(a, c, d, l)
	a(BALL, Vector3.new(1.4, 1.4, 1.4), Vector3.new(0, 1.35, 0), c, M.Neon, nil, 0.35)
	a(CYL, Vector3.new(0.9, 1.3, 1.3), Vector3.new(0, 0.75, 0), c, M.Neon, Vector3.new(0, 0, 90), 0.4)
	a(WEDGE, Vector3.new(0.6, 0.6, 1.0), Vector3.new(0, 0.2, 0.2), c, M.Neon, Vector3.new(180, 0, 0), 0.45)
	for _, z in { -0.25, 0.25 } do
		a(BALL, Vector3.new(0.25, 0.35, 0.25), Vector3.new(-0.6, 1.45, z), BLACK)
	end
end

SHAPES.leaf = function(a, c, d, l)
	a(BALL, Vector3.new(0.2, 2.1, 1.3), Vector3.new(0, 1.15, 0), c, M.SmoothPlastic, Vector3.new(0, 0, 15))
	a(BLOCK, Vector3.new(0.24, 2.1, 0.08), Vector3.new(0, 1.15, 0), d, nil, Vector3.new(0, 0, 15))
	a(CYL, Vector3.new(0.5, 0.12, 0.12), Vector3.new(0.05, 0.12, 0), d, nil, Vector3.new(0, 0, 90))
end

SHAPES.feather = function(a, c, d, l)
	a(BALL, Vector3.new(0.15, 2.0, 0.9), Vector3.new(0, 1.15, 0), c, nil, Vector3.new(0, 0, 20))
	a(BLOCK, Vector3.new(0.18, 2.3, 0.08), Vector3.new(0, 1.05, 0), l, nil, Vector3.new(0, 0, 20))
	a(BALL, Vector3.new(0.17, 0.7, 0.6), Vector3.new(0.3, 2.0, 0), l, M.Neon, Vector3.new(0, 0, 20), 0.3)
end

SHAPES.banana = function(a, c, d, l)
	for i = -1, 1 do
		a(CYL, Vector3.new(1.4, 0.45, 0.45), Vector3.new(i * 0.12, 0.9 + math.abs(i) * 0.15, i * 0.35), c, nil, Vector3.new(i * 15, 0, 70 + i * 10))
	end
	a(CYL, Vector3.new(0.35, 0.2, 0.2), Vector3.new(0.3, 1.6, 0), rgb(110, 80, 40), nil, Vector3.new(0, 0, 70))
	a(BALL, Vector3.new(0.3, 0.3, 0.3), Vector3.new(-0.25, 0.25, 0), rgb(90, 60, 30))
end

SHAPES.coil = function(a, c, d, l)
	for i = 0, 6 do
		local ang = i * 1.1
		a(BALL, Vector3.new(0.55, 0.55, 0.55), Vector3.new(math.cos(ang) * 0.55, 0.3 + i * 0.25, math.sin(ang) * 0.55), if i % 2 == 0 then c else l)
	end
	a(BLOCK, Vector3.new(0.4, 0.5, 0.15), Vector3.new(0.6, 2.0, 0), d)
end

SHAPES.mask = function(a, c, d, l, r)
	a(BLOCK, Vector3.new(0.3, 2.0, 1.4), Vector3.new(0, 1.05, 0), c, M.Wood)
	a(WEDGE, Vector3.new(0.3, 0.4, 1.4), Vector3.new(0, 2.25, 0), c, M.Wood)
	for _, z in { -0.35, 0.35 } do
		a(BLOCK, Vector3.new(0.34, 0.3, 0.35), Vector3.new(0, 1.45, z), BLACK)
		a(BLOCK, Vector3.new(0.34, 0.6, 0.12), Vector3.new(0, 0.95, z * 1.3), r, M.Neon)
	end
	a(BLOCK, Vector3.new(0.34, 0.2, 0.8), Vector3.new(0, 0.5, 0), BLACK)
	for i = -1, 1 do
		a(BLOCK, Vector3.new(0.1, 0.6, 0.2), Vector3.new(0.2, 2.3, i * 0.5), rgb(230, 70, 60), nil, Vector3.new(i * 20, 0, 0))
	end
end

SHAPES.fang = function(a, c, d, l)
	a(WEDGE, Vector3.new(0.5, 1.9, 0.5), Vector3.new(0, 1.0, 0.12), c, nil, Vector3.new(0, 0, 0))
	a(WEDGE, Vector3.new(0.5, 1.9, 0.5), Vector3.new(0, 1.0, -0.12), c, nil, Vector3.new(0, 180, 0))
	a(CYL, Vector3.new(0.3, 0.8, 0.8), Vector3.new(0, 0.15, 0), rgb(130, 80, 40), nil, Vector3.new(0, 0, 90))
	a(CYL, Vector3.new(0.1, 1.0, 1.0), Vector3.new(0, 0.35, 0), rgb(200, 60, 50), nil, Vector3.new(0, 0, 90))
end

SHAPES.flower = function(a, c, d, l)
	a(CYL, Vector3.new(1.4, 0.15, 0.15), Vector3.new(0, 0.7, 0), rgb(60, 150, 60), nil, Vector3.new(0, 0, 90))
	a(BALL, Vector3.new(0.15, 0.5, 0.9), Vector3.new(0.3, 0.6, 0), rgb(70, 180, 70), nil, Vector3.new(0, 0, -40))
	for i = 0, 4 do
		local ang = math.rad(i * 72)
		a(BALL, Vector3.new(0.3, 0.9, 0.55), Vector3.new(math.cos(ang) * 0.42, 1.6 + math.sin(ang) * 0.42, 0), c, nil, Vector3.new(0, 0, i * 72 - 90))
	end
	a(BALL, Vector3.new(0.45, 0.45, 0.45), Vector3.new(-0.05, 1.6, 0), rgb(255, 230, 80))
end

SHAPES.totem = function(a, c, d, l, r)
	for i = 0, 2 do
		local col = if i % 2 == 0 then c else d
		a(BLOCK, Vector3.new(1.0, 0.7, 1.0), Vector3.new(0, 0.35 + i * 0.7, 0), col, M.Wood)
		for _, z in { -0.22, 0.22 } do
			a(BLOCK, Vector3.new(0.1, 0.16, 0.16), Vector3.new(-0.5, 0.45 + i * 0.7, z), r, M.Neon)
		end
		a(BLOCK, Vector3.new(0.1, 0.1, 0.5), Vector3.new(-0.5, 0.22 + i * 0.7, 0), BLACK)
	end
	a(BLOCK, Vector3.new(0.4, 0.3, 1.8), Vector3.new(0, 1.9, 0), l, M.Wood)
	a(BALL, Vector3.new(0.9, 0.35, 0.9), Vector3.new(0, 2.15, 0), rgb(70, 160, 70), M.Grass)
end

SHAPES.drum = function(a, c, d, l)
	a(CYL, Vector3.new(1.4, 1.5, 1.5), Vector3.new(0, 0.7, 0), c, M.Wood, Vector3.new(0, 0, 90))
	a(CYL, Vector3.new(0.12, 1.55, 1.55), Vector3.new(0, 1.42, 0), rgb(240, 225, 190), nil, Vector3.new(0, 0, 90))
	for i = 0, 5 do
		local ang = i * 60
		a(BLOCK, Vector3.new(0.08, 1.3, 0.08), Vector3.new(math.cos(math.rad(ang)) * 0.76, 0.7, math.sin(math.rad(ang)) * 0.76), rgb(230, 70, 60), nil, Vector3.new(0, -ang, 20))
	end
	a(CYL, Vector3.new(1.0, 0.1, 0.1), Vector3.new(0.3, 1.8, 0.3), rgb(110, 70, 40), nil, Vector3.new(0, 30, 50))
	a(BALL, Vector3.new(0.2, 0.2, 0.2), Vector3.new(-0.05, 1.45, 0.1), rgb(240, 225, 190))
end

SHAPES.idol = function(a, c, d, l, r)
	a(BLOCK, Vector3.new(1.2, 0.3, 1.2), Vector3.new(0, 0.15, 0), d)
	a(BLOCK, Vector3.new(0.9, 0.9, 0.8), Vector3.new(0, 0.75, 0), c, M.Metal)
	a(BLOCK, Vector3.new(0.85, 0.75, 0.85), Vector3.new(0, 1.6, 0), c, M.Metal)
	for _, z in { -0.2, 0.2 } do
		a(BLOCK, Vector3.new(0.1, 0.15, 0.15), Vector3.new(-0.43, 1.7, z), r, M.Neon)
	end
	a(WEDGE, Vector3.new(0.85, 0.4, 0.5), Vector3.new(0, 2.15, 0), c, M.Metal)
	for _, z in { -0.55, 0.55 } do
		a(BLOCK, Vector3.new(0.3, 0.7, 0.25), Vector3.new(-0.1, 0.85, z), c, M.Metal, Vector3.new(0, 0, -20))
	end
end

SHAPES.heart = function(a, c, d, l, r, info)
	local mat = if info.Glow then M.Neon else M.SmoothPlastic
	a(BALL, Vector3.new(0.8, 1.0, 1.0), Vector3.new(0, 1.55, -0.38), c, mat)
	a(BALL, Vector3.new(0.8, 1.0, 1.0), Vector3.new(0, 1.55, 0.38), c, mat)
	a(BLOCK, Vector3.new(0.75, 1.05, 1.05), Vector3.new(0, 1.0, 0), c, mat, Vector3.new(45, 0, 0))
	a(BALL, Vector3.new(0.3, 0.3, 0.3), Vector3.new(-0.35, 1.7, -0.45), WHITE, M.Neon)
end

SHAPES.fist = function(a, c, d, l)
	a(BLOCK, Vector3.new(1.0, 1.0, 1.3), Vector3.new(0, 1.3, 0), c)
	for i = 0, 3 do
		a(BLOCK, Vector3.new(0.35, 0.3, 0.3), Vector3.new(-0.5, 1.55 - (i % 2) * 0.02, -0.48 + i * 0.32), d)
	end
	a(BLOCK, Vector3.new(0.4, 0.3, 0.6), Vector3.new(-0.4, 1.0, 0.55), d, nil, Vector3.new(0, 0, 20))
	a(CYL, Vector3.new(0.9, 0.9, 0.9), Vector3.new(0.1, 0.45, 0), l, nil, Vector3.new(0, 0, 90))
	a(CYL, Vector3.new(0.2, 1.0, 1.0), Vector3.new(0.1, 0.8, 0), rgb(230, 60, 60), nil, Vector3.new(0, 0, 90))
end

SHAPES.tree = function(a, c, d, l)
	a(CYL, Vector3.new(1.2, 0.45, 0.45), Vector3.new(0, 0.6, 0), rgb(120, 80, 45), M.Wood, Vector3.new(0, 0, 90))
	a(BALL, Vector3.new(1.6, 1.2, 1.6), Vector3.new(0, 1.55, 0), c, M.Grass)
	a(BALL, Vector3.new(1.0, 0.9, 1.0), Vector3.new(0.3, 2.05, 0.3), l, M.Grass)
	a(BALL, Vector3.new(0.9, 0.8, 0.9), Vector3.new(-0.4, 1.95, -0.35), d, M.Grass)
	a(CYL, Vector3.new(0.25, 1.1, 1.1), Vector3.new(0, 0.12, 0), rgb(120, 80, 45), M.Wood, Vector3.new(0, 0, 90))
end

SHAPES.eye = function(a, c, d, l)
	a(BALL, Vector3.new(1.6, 1.6, 1.6), Vector3.new(0, 1.0, 0), WHITE)
	a(CYL, Vector3.new(0.2, 0.95, 0.95), Vector3.new(-0.72, 1.0, 0), c, M.Neon)
	a(CYL, Vector3.new(0.22, 0.45, 0.45), Vector3.new(-0.77, 1.0, 0), BLACK)
	a(CYL, Vector3.new(0.3, 1.2, 1.2), Vector3.new(0, 0.12, 0), d, nil, Vector3.new(0, 0, 90))
end

SHAPES.rocks = function(a, c, d, l, r, info)
	a(BLOCK, Vector3.new(1.1, 0.9, 1.0), Vector3.new(0, 0.5, 0), c, M.Slate, Vector3.new(15, 30, 10))
	a(BLOCK, Vector3.new(0.8, 0.7, 0.7), Vector3.new(0.45, 1.1, 0.2), d, M.Slate, Vector3.new(-20, 10, 25))
	a(BLOCK, Vector3.new(0.6, 0.6, 0.6), Vector3.new(-0.45, 0.95, -0.3), l, M.Slate, Vector3.new(30, 45, 0))
	if info.Ember then
		a(BALL, Vector3.new(0.35, 0.35, 0.35), Vector3.new(-0.2, 1.3, 0.3), rgb(255, 130, 30), M.Neon)
		a(BLOCK, Vector3.new(0.1, 0.5, 0.1), Vector3.new(-0.56, 0.5, 0), rgb(255, 120, 30), M.Neon, Vector3.new(0, 0, 25))
	end
end

SHAPES.crystal = function(a, c, d, l)
	a(BLOCK, Vector3.new(0.6, 2.0, 0.6), Vector3.new(0, 1.0, 0), c, M.Glass, Vector3.new(0, 45, 0), 0.1)
	a(BLOCK, Vector3.new(0.45, 1.3, 0.45), Vector3.new(0.5, 0.65, 0.2), l, M.Glass, Vector3.new(0, 20, -25), 0.1)
	a(BLOCK, Vector3.new(0.4, 1.1, 0.4), Vector3.new(-0.45, 0.6, -0.2), d, M.Glass, Vector3.new(15, 10, 25), 0.1)
	a(WEDGE, Vector3.new(0.6, 0.45, 0.3), Vector3.new(0, 2.2, 0.15), c, M.Glass, Vector3.new(0, 0, 0), 0.1)
	a(WEDGE, Vector3.new(0.6, 0.45, 0.3), Vector3.new(0, 2.2, -0.15), c, M.Glass, Vector3.new(0, 180, 0), 0.1)
	a(BALL, Vector3.new(0.5, 0.5, 0.5), Vector3.new(0, 1.0, 0), l, M.Neon, nil, 0.3)
end

SHAPES.icicle = function(a, c, d, l)
	a(BLOCK, Vector3.new(1.6, 0.35, 0.6), Vector3.new(0, 2.0, 0), WHITE, M.Snow)
	for i = -1, 1 do
		local h = 1.6 - math.abs(i) * 0.5
		a(WEDGE, Vector3.new(0.4, h, 0.3), Vector3.new(i * 0.5, 1.85 - h / 2, 0.15), c, M.Ice, Vector3.new(180, 0, 0), 0.15)
		a(WEDGE, Vector3.new(0.4, h, 0.3), Vector3.new(i * 0.5, 1.85 - h / 2, -0.15), c, M.Ice, Vector3.new(180, 180, 0), 0.15)
	end
	a(BLOCK, Vector3.new(0.2, 0.2, 0.2), Vector3.new(0, 0.1, 0), c, M.Ice)
end

SHAPES.drop = function(a, c, d, l, r, info)
	local mat = if info.Glow then M.Neon else M.Glass
	a(BALL, Vector3.new(1.3, 1.3, 1.3), Vector3.new(0, 0.75, 0), c, mat)
	a(WEDGE, Vector3.new(0.75, 1.0, 0.45), Vector3.new(0, 1.75, 0.22), c, mat)
	a(WEDGE, Vector3.new(0.75, 1.0, 0.45), Vector3.new(0, 1.75, -0.22), c, mat, Vector3.new(0, 180, 0))
	a(BALL, Vector3.new(0.3, 0.3, 0.3), Vector3.new(-0.4, 1.0, -0.3), WHITE, M.Neon)
end

SHAPES.core = function(a, c, d, l, r)
	a(BALL, Vector3.new(0.9, 0.9, 0.9), Vector3.new(0, 1.05, 0), r, M.Neon)
	for i = 0, 2 do
		a(CYL, Vector3.new(0.12, 1.7, 1.7), Vector3.new(0, 1.05, 0), c, M.Metal, Vector3.new(i * 60, 0, 0))
	end
	a(CYL, Vector3.new(0.2, 0.9, 0.9), Vector3.new(0, 0.1, 0), d, nil, Vector3.new(0, 0, 90))
end

SHAPES.hammer = function(a, c, d, l)
	a(CYL, Vector3.new(1.8, 0.22, 0.22), Vector3.new(0, 0.9, 0), rgb(110, 75, 45), M.Wood, Vector3.new(0, 0, 90))
	a(BLOCK, Vector3.new(0.8, 0.8, 1.5), Vector3.new(0, 1.85, 0), rgb(70, 60, 60), M.Metal)
	a(BLOCK, Vector3.new(0.84, 0.25, 1.54), Vector3.new(0, 1.85, 0), c, M.Neon)
	a(BLOCK, Vector3.new(0.3, 0.3, 0.3), Vector3.new(0, 0.05, 0), rgb(70, 60, 60), M.Metal)
end

SHAPES.helmet = function(a, c, d, l, r, info)
	a(BALL, Vector3.new(1.8, 1.8, 1.8), Vector3.new(0, 0.95, 0), c, if info.Space then M.SmoothPlastic else M.Metal)
	if info.Space then
		a(BALL, Vector3.new(0.8, 1.1, 1.3), Vector3.new(-0.55, 1.0, 0), rgb(255, 190, 60), M.Glass, nil, 0.1)
		a(CYL, Vector3.new(0.3, 1.5, 1.5), Vector3.new(0, 0.12, 0), rgb(180, 180, 190), nil, Vector3.new(0, 0, 90))
	else
		a(BLOCK, Vector3.new(0.3, 0.2, 1.3), Vector3.new(-0.8, 1.0, 0), BLACK)
		a(BLOCK, Vector3.new(0.6, 0.6, 0.15), Vector3.new(0.1, 2.0, 0), r, M.Neon)
		for _, z in { -0.9, 0.9 } do
			a(WEDGE, Vector3.new(0.25, 0.7, 0.35), Vector3.new(0, 1.7, z), d, nil, Vector3.new(0, if z > 0 then 0 else 180, 0))
		end
	end
end

SHAPES.volcano = function(a, c, d, l)
	a(CYL, Vector3.new(0.6, 2.0, 2.0), Vector3.new(0, 0.3, 0), c, M.Slate, Vector3.new(0, 0, 90))
	a(CYL, Vector3.new(0.6, 1.5, 1.5), Vector3.new(0, 0.85, 0), d, M.Slate, Vector3.new(0, 0, 90))
	a(CYL, Vector3.new(0.5, 1.05, 1.05), Vector3.new(0, 1.35, 0), c, M.Slate, Vector3.new(0, 0, 90))
	a(CYL, Vector3.new(0.1, 0.8, 0.8), Vector3.new(0, 1.62, 0), rgb(255, 120, 30), M.Neon, Vector3.new(0, 0, 90))
	a(BALL, Vector3.new(0.4, 0.4, 0.4), Vector3.new(0.1, 2.0, 0), rgb(255, 160, 40), M.Neon)
	a(BLOCK, Vector3.new(0.12, 1.0, 0.25), Vector3.new(-0.55, 0.9, 0.1), rgb(255, 110, 30), M.Neon, Vector3.new(0, 0, -30))
end

SHAPES.dragon = function(a, c, d, l, r)
	a(BALL, Vector3.new(1.4, 1.0, 1.0), Vector3.new(0.1, 0.7, 0), c)
	a(BALL, Vector3.new(0.75, 0.7, 0.7), Vector3.new(-0.75, 1.45, 0), c)
	a(BLOCK, Vector3.new(0.5, 0.35, 0.5), Vector3.new(-1.1, 1.35, 0), d)
	for _, z in { -0.2, 0.2 } do
		a(BALL, Vector3.new(0.14, 0.14, 0.14), Vector3.new(-1.05, 1.6, z), r, M.Neon)
		a(WEDGE, Vector3.new(0.15, 0.45, 0.2), Vector3.new(-0.6, 1.9, z), l)
	end
	a(WEDGE, Vector3.new(0.1, 0.8, 1.2), Vector3.new(0.2, 1.35, 0.7), d, nil, Vector3.new(-30, 0, 0))
	a(WEDGE, Vector3.new(0.1, 0.8, 1.2), Vector3.new(0.2, 1.35, -0.7), d, nil, Vector3.new(30, 180, 0))
	a(WEDGE, Vector3.new(0.3, 0.3, 1.0), Vector3.new(0.95, 0.5, 0), c, nil, Vector3.new(0, 90, 0))
	a(BLOCK, Vector3.new(0.25, 0.4, 0.25), Vector3.new(-0.25, 0.2, 0.3), d)
	a(BLOCK, Vector3.new(0.25, 0.4, 0.25), Vector3.new(-0.25, 0.2, -0.3), d)
end

SHAPES.beast = function(a, c, d, l)
	a(BLOCK, Vector3.new(2.2, 2.3, 1.7), Vector3.new(0, 1.15, 0), rgb(180, 225, 255), M.Ice, nil, 0.45)
	a(BALL, Vector3.new(1.3, 0.95, 0.9), Vector3.new(0.15, 1.05, 0), c, M.Fabric)
	a(BALL, Vector3.new(0.65, 0.65, 0.65), Vector3.new(-0.55, 1.25, 0), c, M.Fabric)
	a(CYL, Vector3.new(0.7, 0.18, 0.18), Vector3.new(-0.8, 0.85, 0), d, nil, Vector3.new(0, 0, 90))
	for _, z in { -0.25, 0.25 } do
		a(WEDGE, Vector3.new(0.1, 0.12, 0.6), Vector3.new(-0.85, 1.05, z), WHITE, nil, Vector3.new(0, 90, 0))
	end
	for _, x in { -0.3, 0.45 } do
		for _, z in { -0.25, 0.25 } do
			a(BLOCK, Vector3.new(0.25, 0.5, 0.25), Vector3.new(x, 0.4, z), d, M.Fabric)
		end
	end
end

SHAPES.flame = function(a, c, d, l)
	a(BALL, Vector3.new(1.4, 1.3, 1.4), Vector3.new(0, 0.75, 0), c, M.Neon, nil, 0.1)
	a(WEDGE, Vector3.new(0.9, 1.3, 0.5), Vector3.new(0, 1.85, 0.25), c, M.Neon, nil, 0.1)
	a(WEDGE, Vector3.new(0.9, 1.3, 0.5), Vector3.new(0, 1.85, -0.25), c, M.Neon, Vector3.new(0, 180, 0), 0.1)
	a(BALL, Vector3.new(0.8, 0.9, 0.8), Vector3.new(-0.1, 0.9, 0), rgb(255, 240, 150), M.Neon)
end

SHAPES.snowflake = function(a, c, d, l)
	for i = 0, 2 do
		a(BLOCK, Vector3.new(0.15, 2.0, 0.25), Vector3.new(0, 1.15, 0), c, M.Ice, Vector3.new(i * 60, 0, 0))
	end
	for i = 0, 5 do
		local ang = math.rad(i * 60)
		a(BLOCK, Vector3.new(0.12, 0.45, 0.12), Vector3.new(0, 1.15 + math.cos(ang) * 0.7, math.sin(ang) * 0.7), l, M.Neon, Vector3.new(i * 60 + 90, 0, 0))
	end
	a(BALL, Vector3.new(0.4, 0.4, 0.4), Vector3.new(0, 1.15, 0), WHITE, M.Neon)
end

SHAPES.snowball = function(a, c, d, l)
	a(BALL, Vector3.new(1.7, 1.7, 1.7), Vector3.new(0, 0.85, 0), WHITE, M.Snow)
	a(BALL, Vector3.new(0.7, 0.7, 0.7), Vector3.new(0.3, 1.75, 0.2), WHITE, M.Snow)
	a(BALL, Vector3.new(0.3, 0.3, 0.3), Vector3.new(-0.7, 1.1, -0.2), rgb(150, 210, 255), M.Ice)
end

SHAPES.pelt = function(a, c, d, l)
	a(BALL, Vector3.new(2.0, 0.5, 1.6), Vector3.new(0, 0.25, 0), c, M.Fabric)
	a(BALL, Vector3.new(1.5, 0.6, 1.2), Vector3.new(0.1, 0.55, 0), l, M.Fabric)
	a(BALL, Vector3.new(0.7, 0.6, 0.7), Vector3.new(-0.8, 0.75, 0), c, M.Fabric)
	for _, z in { -0.18, 0.18 } do
		a(BALL, Vector3.new(0.12, 0.12, 0.12), Vector3.new(-1.1, 0.85, z), rgb(60, 140, 220), M.Neon)
	end
end

SHAPES.gem = function(a, c, d, l)
	a(BLOCK, Vector3.new(1.2, 1.2, 1.2), Vector3.new(0, 1.1, 0), c, M.Glass, Vector3.new(45, 0, 45), 0.05)
	a(BALL, Vector3.new(0.6, 0.6, 0.6), Vector3.new(0, 1.1, 0), l, M.Neon, nil, 0.2)
	a(CYL, Vector3.new(0.2, 0.9, 0.9), Vector3.new(0, 0.1, 0), WHITE, M.Ice, Vector3.new(0, 0, 90))
end

SHAPES.swirl = function(a, c, d, l)
	for i = 0, 4 do
		local s = 1.9 - i * 0.3
		a(CYL, Vector3.new(0.16, s, s), Vector3.new(0, 0.3 + i * 0.4, 0), if i % 2 == 0 then c else l, M.Neon, Vector3.new(i * 12, i * 35, 90), 0.2)
	end
	a(BALL, Vector3.new(0.55, 0.55, 0.55), Vector3.new(0, 1.2, 0), WHITE, M.Neon)
end

SHAPES.cloud = function(a, c, d, l)
	a(BALL, Vector3.new(1.2, 1.0, 1.1), Vector3.new(0, 1.0, 0), c)
	a(BALL, Vector3.new(0.9, 0.8, 0.9), Vector3.new(0.1, 1.0, 0.7), l)
	a(BALL, Vector3.new(0.9, 0.8, 0.9), Vector3.new(0.1, 0.95, -0.7), l)
	a(BALL, Vector3.new(0.8, 0.8, 0.8), Vector3.new(0.2, 1.45, 0.2), l)
	for _, z in { -0.3, 0, 0.3 } do
		a(BLOCK, Vector3.new(0.06, 0.35, 0.06), Vector3.new(0, 0.3, z), rgb(120, 180, 255), M.Neon)
	end
end

SHAPES.storm = function(a, c, d, l)
	SHAPES.cloud(a, c, d, l)
	a(BLOCK, Vector3.new(0.15, 0.6, 0.15), Vector3.new(-0.2, 0.45, 0.1), rgb(255, 235, 60), M.Neon, Vector3.new(25, 0, 0))
	a(BLOCK, Vector3.new(0.15, 0.6, 0.15), Vector3.new(-0.2, 0.1, -0.05), rgb(255, 235, 60), M.Neon, Vector3.new(-25, 0, 0))
end

SHAPES.spark = function(a, c, d, l)
	local pts = { { 0.3, 1.9, 25 }, { -0.1, 1.35, -35 }, { 0.25, 0.8, 25 }, { -0.1, 0.3, -35 } }
	for _, p in pts do
		a(BLOCK, Vector3.new(0.25, 0.75, 0.25), Vector3.new(0, p[2], p[1]), c, M.Neon, Vector3.new(p[3], 0, 0))
	end
	a(BALL, Vector3.new(0.6, 0.6, 0.6), Vector3.new(0, 1.35, 0), WHITE, M.Neon, nil, 0.4)
end

SHAPES.cage = function(a, c, d, l)
	a(CYL, Vector3.new(0.2, 1.5, 1.5), Vector3.new(0, 0.1, 0), rgb(120, 110, 100), M.Metal, Vector3.new(0, 0, 90))
	a(CYL, Vector3.new(0.2, 1.5, 1.5), Vector3.new(0, 2.0, 0), rgb(120, 110, 100), M.Metal, Vector3.new(0, 0, 90))
	for i = 0, 5 do
		local ang = math.rad(i * 60)
		a(BLOCK, Vector3.new(0.08, 1.8, 0.08), Vector3.new(math.cos(ang) * 0.68, 1.05, math.sin(ang) * 0.68), rgb(150, 140, 130), M.Metal)
	end
	a(BLOCK, Vector3.new(0.2, 0.7, 0.2), Vector3.new(0, 1.35, 0.1), c, M.Neon, Vector3.new(25, 0, 0))
	a(BLOCK, Vector3.new(0.2, 0.7, 0.2), Vector3.new(0, 0.8, -0.05), c, M.Neon, Vector3.new(-25, 0, 0))
end

SHAPES.wing = function(a, c, d, l)
	for k = 1, 4 do
		a(WEDGE, Vector3.new(0.15, 0.5 + k * 0.1, 2.0 - k * 0.3), Vector3.new(0, 0.3 + k * 0.4, (k - 1) * 0.15), if k % 2 == 0 then c else l, if k == 4 then M.Neon else nil, Vector3.new(0, 0, 0))
	end
	a(BALL, Vector3.new(0.5, 0.5, 0.5), Vector3.new(0, 1.9, 0.3), WHITE, M.Neon)
end

SHAPES.egg = function(a, c, d, l, r)
	a(BALL, Vector3.new(1.4, 1.9, 1.4), Vector3.new(0, 1.0, 0), c)
	for i = 0, 2 do
		a(BLOCK, Vector3.new(1.42, 0.12, 0.5), Vector3.new(0, 0.6 + i * 0.4, 0), rgb(255, 220, 90), M.Neon, Vector3.new(0, i * 60, 10))
	end
	a(CYL, Vector3.new(0.2, 1.0, 1.0), Vector3.new(0, 0.1, 0), d, nil, Vector3.new(0, 0, 90))
end

SHAPES.scepter = function(a, c, d, l)
	a(CYL, Vector3.new(1.9, 0.18, 0.18), Vector3.new(0, 0.95, 0), GOLD, M.Metal, Vector3.new(0, 0, 90))
	a(BALL, Vector3.new(0.6, 0.6, 0.6), Vector3.new(0, 2.05, 0), rgb(120, 180, 255), M.Neon)
	SHAPES.spark(function(shape, size, pos, col, mat, rot, tr)
		a(shape, size * 0.45, Vector3.new(pos.X, 2.05 + (pos.Y - 1.1) * 0.45, pos.Z * 0.45), col, mat, rot, tr)
	end, c, d, l)
	a(CYL, Vector3.new(0.15, 0.5, 0.5), Vector3.new(0, 1.7, 0), GOLD, M.Metal, Vector3.new(0, 0, 90))
end

SHAPES.throne = function(a, c, d, l, r)
	a(BALL, Vector3.new(2.0, 0.8, 1.7), Vector3.new(0, 0.4, 0), c)
	a(BLOCK, Vector3.new(1.0, 0.3, 1.1), Vector3.new(-0.1, 0.85, 0), GOLD, M.Metal)
	a(BLOCK, Vector3.new(0.25, 1.4, 1.2), Vector3.new(0.45, 1.55, 0), GOLD, M.Metal)
	a(BALL, Vector3.new(0.5, 0.5, 0.5), Vector3.new(0.45, 2.3, 0), r, M.Neon)
	for _, z in { -0.6, 0.6 } do
		a(BALL, Vector3.new(0.7, 0.55, 0.5), Vector3.new(0, 1.05, z), l)
	end
end

SHAPES.dust = function(a, c, d, l)
	a(CYL, Vector3.new(0.2, 1.3, 1.3), Vector3.new(0, 0.1, 0), rgb(80, 60, 140), nil, Vector3.new(0, 0, 90))
	local rnd = Random.new(7)
	for i = 1, 12 do
		local s = rnd:NextNumber(0.15, 0.4)
		a(BALL, Vector3.new(s, s, s), Vector3.new(rnd:NextNumber(-0.7, 0.7), rnd:NextNumber(0.3, 2.0), rnd:NextNumber(-0.7, 0.7)), if i % 3 == 0 then WHITE else c, M.Neon)
	end
end

SHAPES.comet = function(a, c, d, l)
	a(BALL, Vector3.new(0.9, 0.9, 0.9), Vector3.new(-0.5, 1.5, 0), rgb(160, 150, 150), M.Slate)
	a(WEDGE, Vector3.new(0.6, 0.6, 1.8), Vector3.new(0.4, 1.0, 0), c, M.Neon, Vector3.new(0, 90, 35), 0.3)
	a(WEDGE, Vector3.new(0.3, 0.3, 1.2), Vector3.new(0.3, 1.25, 0.25), WHITE, M.Neon, Vector3.new(0, 90, 30), 0.4)
	a(CYL, Vector3.new(0.6, 0.15, 0.15), Vector3.new(0.3, 0.3, 0), rgb(120, 120, 140), nil, Vector3.new(0, 0, 90))
end

SHAPES.planet = function(a, c, d, l)
	a(BALL, Vector3.new(1.3, 1.3, 1.3), Vector3.new(0, 1.1, 0), c)
	a(CYL, Vector3.new(0.08, 2.2, 2.2), Vector3.new(0, 1.1, 0), l, M.Neon, Vector3.new(0, 0, 70), 0.2)
	a(BLOCK, Vector3.new(1.32, 0.2, 1.32), Vector3.new(0, 1.3, 0), d, nil, nil)
end

SHAPES.universe = function(a, c, d, l)
	a(BALL, Vector3.new(1.8, 1.8, 1.8), Vector3.new(0, 1.0, 0), rgb(200, 220, 255), M.Glass, nil, 0.55)
	a(BALL, Vector3.new(0.5, 0.5, 0.5), Vector3.new(0, 1.0, 0), rgb(255, 230, 120), M.Neon)
	a(CYL, Vector3.new(0.06, 1.2, 1.2), Vector3.new(0, 1.0, 0), c, M.Neon, Vector3.new(0, 0, 80), 0.2)
	local rnd = Random.new(3)
	for i = 1, 8 do
		a(BALL, Vector3.new(0.12, 0.12, 0.12), Vector3.new(rnd:NextNumber(-0.6, 0.6), rnd:NextNumber(0.4, 1.6), rnd:NextNumber(-0.6, 0.6)), if i % 2 == 0 then WHITE else rgb(255, 120, 220), M.Neon)
	end
end

-- Datos extra por objeto (detalles de una misma forma)
local INFO = {
	["Estrella Fugaz"] = { Glow = M.Neon, Trail = true },
	["Carbón Candente"] = { Ember = true },
	["Ceniza Ardiente"] = { Ember = true },
	["Fragmento de Meteorito"] = { Ember = true },
	["Gota de Magma"] = { Glow = true },
	["Corazón de Magma"] = { Glow = true },
	["Corazón de Supernova"] = { Glow = true },
	["Corazón del Cero Absoluto"] = { Glow = true },
	["Casco de Astronauta"] = { Space = true },
}

function ItemSkins.recipeOf(itemName: string)
	return RECIPES[itemName]
end

-- Construye el modelo del objeto. `height` = altura aproximada final en studs. `rarityColor` tiñe gemas/ojos.
function ItemSkins.build(itemId: string, height: number, rarityColor: Color3?): Model
	local Config = require(script.Parent.Config)
	local def = Config.ItemById[itemId]
	local name = def and def.Name or "?"
	local recipe = RECIPES[name] or { "gem", rgb(200, 200, 200) }
	local shape = SHAPES[recipe[1]] or SHAPES.gem
	local c = recipe[2]
	local d = c:Lerp(BLACK, 0.3)
	local l = c:Lerp(WHITE, 0.35)
	local r = rarityColor or (def and Config.Rarities[def.Rarity].UiColor) or WHITE
	local s = height / 2

	local model = Instance.new("Model")
	model.Name = name
	local function a(partType, size: Vector3, pos: Vector3, color: Color3, material, rot: Vector3?, transparency: number?)
		local p = Instance.new("Part")
		p.Shape = partType
		p.Size = size * s
		local cf = CFrame.new(pos * s)
		if rot then
			cf *= CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		end
		p.CFrame = cf
		p.Color = color
		p.Material = if typeof(material) == "EnumItem" then material else M.SmoothPlastic
		p.Transparency = transparency or 0
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	shape(a, c, d, l, r, INFO[name] or {})
	model.WorldPivot = CFrame.new()
	return model
end

return ItemSkins
