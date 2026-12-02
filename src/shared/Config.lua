--!strict
-- Configuración central del juego. Todo valor "de balance" vive aquí.

local NumberFormat = require(script.Parent.NumberFormat)

local Config = {}

-- Estadísticas visibles (leaderstats)
Config.Stats = {
	Strength = { DisplayName = "Fuerza" },
	Coins = { DisplayName = "Monedas" },
	Rebirths = { DisplayName = "Rebirths" },
}

-- Entrenamiento (solo da Fuerza; las monedas vienen del botín de jefes)
Config.Training = {
	StrengthPerClick = 1, -- fuerza base por clic
	MinCooldown = 0.15, -- segundos mínimos entre entrenamientos (validado en servidor)
	CooldownTolerance = 0.9, -- tolerancia por jitter de red (0.9 = 90% del cooldown)
	-- Entrenar en la máquina de tu parcela: estando cerca haces repeticiones solo (animación + "¡HUSS!")
	RepSeconds = 1.0, -- duración de una repetición
	RepStrength = 15, -- cada repetición vale lo que 15 clics (x multiplicadores de máquina, rebirth y pociones)
	RepRange = 12, -- distancia máxima a tu máquina para entrenar en ella
}

-- Medidas del banco de press (marco local de la máquina: Z = largo del banco, la cabeza va hacia -Z, X = eje de la
-- barra). Las usan el servidor (modelo, PlotMachines) y el cliente (tumbarse y mover la barra, MachineTraining).
Config.Bench = {
	PadTop = 2.0, -- altura de la cara superior del acolchado
	PadZ0 = -2.6, PadZ1 = 2.2, -- extremos del acolchado
	BarZ = -1.3, -- la barra queda encima del pecho
	BarRackY = 4.6, -- altura de la barra apoyada en los soportes (brazos estirados)
	BarLowY = 3.0, -- altura de la barra en el punto bajo (tocando el pecho)
	RootZ = -0.2, -- dónde queda el centro del cuerpo tumbado (cabeza hacia -Z, bajo la barra)
}

-- Rarezas. Chance = probabilidad base de la tirada de botín (suman 1).
-- MoneyMultiplier multiplica el dinero/s del objeto (x MoneyBase de la zona).
-- CinematicLevel: 0 = sin cinemática (solo aviso con el color de rareza); 2-5 = cinemática cada vez más épica.
Config.Rarities = {
	Order = { "Comun", "Raro", "Epico", "Legendario", "Mitico", "Secreto" },
	Comun = { DisplayName = "Común", Color = Color3.fromRGB(180, 180, 180), Chance = 0.60, MoneyMultiplier = 1, CinematicLevel = 0 },
	Raro = { DisplayName = "Raro", Color = Color3.fromRGB(70, 140, 255), Chance = 0.25, MoneyMultiplier = 5, CinematicLevel = 0 },
	Epico = { DisplayName = "Épico", Color = Color3.fromRGB(160, 70, 255), Chance = 0.10, MoneyMultiplier = 25, CinematicLevel = 2 },
	Legendario = { DisplayName = "Legendario", Color = Color3.fromRGB(255, 170, 0), Chance = 0.04, MoneyMultiplier = 150, CinematicLevel = 3 },
	Mitico = { DisplayName = "Mítico", Color = Color3.fromRGB(255, 60, 90), Chance = 0.009, MoneyMultiplier = 1000, CinematicLevel = 4 },
	Secreto = { DisplayName = "Secreto", Color = Color3.fromRGB(20, 20, 20), Chance = 0.001, MoneyMultiplier = 10000, CinematicLevel = 5 },
}
-- Color legible sobre fondos oscuros (el Secreto es casi negro)
for _, rarityId in Config.Rarities.Order do
	local r: any = (Config.Rarities :: any)[rarityId]
	r.UiColor = r.Color
end
(Config.Rarities :: any).Secreto.UiColor = Color3.fromRGB(235, 235, 235)

-- Probabilidades de la tirada. Con suerte (LuckX2) se multiplican Épico, Legendario, Mítico y Secreto
-- y la diferencia se quita de Común (Raro no cambia). luckPlus (pase Suerte+) multiplica esas mismas rarezas
-- por Config.Passes.LuckPlus.Multiplier y se combina por producto con LuckX2.
function Config.getRarityChances(luck: boolean, luckPlus: boolean?): { [string]: number }
	local chances: { [string]: number } = {}
	local multiplier = (if luck then Config.Boosts.LuckX2.Multiplier else 1)
		* (if luckPlus then Config.Passes.LuckPlus.Multiplier else 1)
	local others = 0
	for _, rarityId in Config.Rarities.Order do
		local r: any = (Config.Rarities :: any)[rarityId]
		if rarityId ~= "Comun" then
			local chance = r.Chance * (if r.CinematicLevel >= 2 then multiplier else 1)
			chances[rarityId] = chance
			others += chance
		end
	end
	chances.Comun = math.max(0, 1 - others)
	return chances
end

-- Pociones / boosts temporales. Duraciones en minutos.
-- En los datos del jugador se guardan SEGUNDOS RESTANTES por boost (solo corren con el jugador conectado).
Config.Boosts = {
	StrengthX2 = { DisplayName = "Poción x2 Fuerza", Multiplier = 2, DurationsMinutes = { 15, 30, 60 } },
	-- LuckX2 duplicará la probabilidad de rarezas altas (Fase 2+)
	LuckX2 = { DisplayName = "Poción x2 Suerte", Multiplier = 2, DurationsMinutes = { 15, 30, 60 } },
}

-- Mundo generado por código (ZoneService/WorldBuilder/PlotService). Todo el mapa es UNA RECTA a lo largo del eje X con
-- un camino central de RoadWidth studs de ancho (z entre -RoadWidth/2 y +RoadWidth/2):
--   x = BaseStartX .. BaseLength   la Base: 4 parcelas en fila mirando hacia delante + plaza (Config.Plot; servidores de 4)
--   x = BaseLength + (i-1) x ZoneLength ..  el tramo de la zona i (Playa, Selva, Volcán, Glaciar, Cielo, Espacio),
--                                   con su arco de entrada y la arena de su jefe a un lado del camino.
Config.World = {
	ZoneLength = 170, -- largo de cada tramo en el eje X (etapas cortas)
	ZoneWidth = 200, -- ancho del terreno de cada tramo (eje Z, +-100 desde el camino)
	RoadWidth = 40, -- ancho del camino central (nada bloquea esta franja)
	BaseLength = 0, -- se calcula más abajo: Config.Plot.FrontX + Config.Plot.PlazaLength
	ArenaRadius = 30, -- radio de la arena circular del jefe (a un lado del camino, al final del tramo)
	TeleportCooldown = 1, -- segundos mínimos entre teletransportes pedidos por el cliente
	Seed = 20250601, -- semilla de la decoración procedural (WorldBuilder): mismo mapa en cada servidor
	WallColor = Color3.fromRGB(96, 196, 104), -- color de respaldo de la pared (cada zona usa el suyo: WALL_COLORS en WorldBuilder)
	StartingCoins = 200, -- monedas al empezar y tras cada rebirth (alcanzan para la primera mejora de cada máquina)
	WallHeight = 70,
	DecorLights = false, -- luces de la decoración (setas, cristales, lava...): apagadas = más FPS, sobre todo en móvil
	DecorDensity = 1.4, -- multiplicador de la cantidad de decoración repartida (1 = toda; menos = más fluido) -- alto de la pared visible (encima hay una pared invisible para que no se pueda saltar)
}

-- Zonas ordenadas por progresión. Son de libre recorrido: no hay barreras. Una zona se "descubre"
-- al derrotar al jefe de la anterior (Playa siempre) y entonces se puede viajar a ella desde el panel.
-- RecommendedStrength es solo informativa. MoneyBase = dinero/s de un objeto Común de la zona.
-- Ya no hay máquinas en las zonas: la única máquina es la personal de la parcela (Config.PlotMachine).
Config.Zones = {
	{
		Id = "Playa", Name = "Playa", RecommendedStrength = 300, MoneyBase = 1,
		Color = Color3.fromRGB(240, 220, 150),
	},
	{
		Id = "Selva", Name = "Selva", RecommendedStrength = 2500, MoneyBase = 10,
		Color = Color3.fromRGB(70, 205, 100),
	},
	{
		Id = "Volcan", Name = "Volcán", RecommendedStrength = 20000, MoneyBase = 100,
		Color = Color3.fromRGB(255, 110, 50),
	},
	{
		Id = "Glaciar", Name = "Glaciar", RecommendedStrength = 160000, MoneyBase = 1000,
		Color = Color3.fromRGB(150, 220, 255),
	},
	{
		Id = "Cielo", Name = "Cielo", RecommendedStrength = 1300000, MoneyBase = 10000,
		Color = Color3.fromRGB(130, 170, 255),
	},
	{
		Id = "Espacio", Name = "Espacio", RecommendedStrength = 10000000, MoneyBase = 100000,
		Color = Color3.fromRGB(150, 90, 240),
	},
}

-- Índices derivados
Config.ZoneById = {} :: { [string]: any }
Config.ZoneIndexById = {} :: { [string]: number }
for index, zone in Config.Zones do
	Config.ZoneById[zone.Id] = zone
	Config.ZoneIndexById[zone.Id] = index
end

Config.DefaultZoneId = "Playa"

-- Texto informativo de la fuerza recomendada de una zona
function Config.describeRecommended(zone: any): string
	return "Fuerza recomendada: " .. NumberFormat.format(zone.RecommendedStrength)
end

-- Combate contra jefes
Config.BossCombat = {
	AttackCooldown = 0.8, -- segundos entre ataques de un jugador (cliente lo respeta; el servidor valida)
	CooldownTolerance = 0.7, -- el servidor acepta ataques separados >= AttackCooldown x esto (jitter de red)
	-- Las distancias se miden hasta el BORDE de la Part "Hitbox" del jefe (shared/BossRange.lua), no a su centro:
	-- los jefes miden 15-35 studs (escala 1.2-1.95) y el centro del Body está a 12-20 studs de altura, así que medir
	-- al centro hacía el alcance real distinto en cada zona.
	AttackRange = 18, -- distancia máxima jugador-borde del jefe para atacar
	RangeTolerance = 6, -- margen por latencia y por la animación (flotación) que solo existe en el cliente
	ShowRange = 90, -- a esta distancia el botón ATACAR aparece (gris si aún no llegas)
	AggroRange = 24, -- distancia (al borde) a la que el jefe golpea a los jugadores
	DamageFactor = 0.2, -- daño del jugador = Fuerza x DamageFactor (con la Fuerza recomendada de cada zona, ~17 golpes)
	MinDamage = 5, -- un jugador sin Fuerza no hace 1 de daño (parecía que el botón no funcionaba)
	CritChance = 0.1, -- probabilidad de golpe crítico
	CritMultiplier = 2, -- daño del golpe crítico
	LootDamageShare = 0.1, -- fracción de la vida total que hay que hacer para recibir botín (si nadie llega, el que más)
}

-- Un jefe por zona (todos reaparecen a los 60 s). Vida x8 por zona. Damage = daño por golpe a cada jugador cercano (Humanoid, 100 de vida).
-- Loot: nombres temáticos por rareza (2-3 objetos). ItemId = "<ZonaId>_<Rareza>_<n>".
Config.Bosses = {
	{
		ZoneId = "Playa", Name = "Cangrejo Rey", Health = 1000, Damage = 10, AttackInterval = 3, RespawnSeconds = 60,
		Loot = {
			Comun = { "Concha Rota", "Estrella de Mar Seca", "Cubo de Arena" },
			Raro = { "Perla Azul", "Ancla Oxidada", "Caracola Cantora" },
			Epico = { "Tridente de Coral", "Corona de Algas" },
			Legendario = { "Cofre del Pirata", "Brújula Dorada" },
			Mitico = { "Pinza Imperial", "Kraken Embotellado" },
			Secreto = { "Moneda de Atlantis", "Sirena Fantasma" },
		},
	},
	{
		ZoneId = "Selva", Name = "Gorila Ancestral", Health = 8000, Damage = 20, AttackInterval = 2.8, RespawnSeconds = 60,
		Loot = {
			Comun = { "Hoja Gigante", "Banana Madura", "Liana Trenzada" },
			Raro = { "Máscara Tribal", "Colmillo de Jaguar", "Orquídea Rara" },
			Epico = { "Tótem Musgoso", "Tambor Ancestral" },
			Legendario = { "Ídolo Dorado", "Corazón de la Selva" },
			Mitico = { "Puño del Gorila", "Árbol Milenario" },
			Secreto = { "Espíritu de Kong", "Ojo del Templo Perdido" },
		},
	},
	{
		ZoneId = "Volcan", Name = "Golem de Lava", Health = 64000, Damage = 35, AttackInterval = 2.6, RespawnSeconds = 60,
		Loot = {
			Comun = { "Ceniza Ardiente", "Piedra Pómez", "Carbón Candente" },
			Raro = { "Obsidiana Pulida", "Azufre Brillante", "Gota de Magma" },
			Epico = { "Núcleo de Basalto", "Martillo Fundido" },
			Legendario = { "Corazón de Magma", "Yelmo de Obsidiana" },
			Mitico = { "Cráter Eterno", "Dragón de Ceniza" },
			Secreto = { "Alma del Volcán", "Fragmento de Ragnarok" },
		},
	},
	{
		ZoneId = "Glaciar", Name = "Yeti Eterno", Health = 512000, Damage = 55, AttackInterval = 2.4, RespawnSeconds = 60,
		Loot = {
			Comun = { "Copo de Nieve", "Carámbano", "Bola de Nieve" },
			Raro = { "Cristal de Hielo", "Bufanda Polar", "Piel de Yeti" },
			Epico = { "Garra Congelada", "Lanza de Escarcha" },
			Legendario = { "Corona de Ventisca", "Zafiro Ártico" },
			Mitico = { "Aliento de Invierno", "Mamut Congelado" },
			Secreto = { "Aurora Eterna", "Corazón del Cero Absoluto" },
		},
	},
	{
		ZoneId = "Cielo", Name = "Fénix Tormenta", Health = 4000000, Damage = 80, AttackInterval = 2.2, RespawnSeconds = 60,
		Loot = {
			Comun = { "Pluma de Tormenta", "Nube Gris", "Chispa Estática" },
			Raro = { "Gota de Trueno", "Viento Embotellado", "Pluma Plateada" },
			Epico = { "Relámpago Enjaulado", "Ala de Tempestad" },
			Legendario = { "Huevo de Fénix", "Cetro del Rayo" },
			Mitico = { "Ojo del Huracán", "Trono de Nubes" },
			Secreto = { "Ceniza Renacida", "Tormenta Primordial" },
		},
	},
	{
		ZoneId = "Espacio", Name = "Titán Estelar", Health = 32000000, Damage = 120, AttackInterval = 2, RespawnSeconds = 60,
		Loot = {
			Comun = { "Polvo Estelar", "Fragmento de Meteorito", "Roca Lunar" },
			Raro = { "Cristal Cósmico", "Casco de Astronauta", "Cometa Pequeño" },
			Epico = { "Núcleo de Nebulosa", "Anillo de Saturno" },
			Legendario = { "Corona del Titán", "Estrella Fugaz" },
			Mitico = { "Corazón de Supernova", "Singularidad Embotellada" },
			Secreto = { "Universo en Miniatura", "Origen de las Galaxias" },
		},
	},
}

-- Índices derivados de jefes y objetos
Config.BossByZoneId = {} :: { [string]: any }
Config.ItemById = {} :: { [string]: any } -- { Id, Name, Rarity, ZoneId, Income }
Config.ItemsByZoneRarity = {} :: { [string]: { [string]: { any } } }
for _, boss in Config.Bosses do
	local b: any = boss
	local zone = Config.ZoneById[b.ZoneId]
	Config.BossByZoneId[b.ZoneId] = b
	Config.ItemsByZoneRarity[b.ZoneId] = {}
	for _, rarityId in Config.Rarities.Order do
		local list = {}
		for n, itemName in b.Loot[rarityId] do
			local item = {
				Id = b.ZoneId .. "_" .. rarityId .. "_" .. n,
				Name = itemName,
				Rarity = rarityId,
				ZoneId = b.ZoneId,
				Income = zone.MoneyBase * (Config.Rarities :: any)[rarityId].MoneyMultiplier, -- monedas/s colocado
			}
			Config.ItemById[item.Id] = item
			table.insert(list, item)
		end
		Config.ItemsByZoneRarity[b.ZoneId][rarityId] = list
	end
end

-- Parcela: objetos colocados que generan dinero/s
Config.Plot = {
	MaxInventory = 300, -- objetos máximos guardados (al pasarse se venden solos los de menos valor no colocados)
	BaseSlots = 6,
	SlotsPerRebirth = 2, -- cada rebirth añade espacios
	-- Parcelas generadas por código (la Base, al inicio del mapa) si no existe Workspace.Plots:
	-- las Count parcelas van EN FILA, una al lado de otra (a lo ancho, eje Z), todas mirando hacia delante (+X, hacia
	-- el camino de los jefes). Delante de ellas hay una plaza y luego empieza el camino.
	-- Servidores de 4 jugadores: Count = 4. Game Settings > Máximo de jugadores debe ser 4 (ver README).
	Count = 4, -- parcelas = jugadores máximos por servidor
	CellSize = 47, -- ancho de la celda de cada parcela (eje Z); 4 x 47 = 188 cabe entre las paredes (|z| <= 96)
	BaseSize = 42, -- lado inicial de la parcela
	GrowthEvery = 5, -- cada N rebirths la parcela crece
	GrowthStep = 2, -- studs que crece el lado en cada salto (la entrada se queda fija, crece hacia atrás)
	MaxSize = 44, -- no puede superar la celda (queda >= 3 studs entre parcelas vecinas)
	FrontX = 0, -- X del borde frontal (entrada) de todas las parcelas
	PlazaLength = 36, -- plaza delante de las parcelas antes de que empiece la primera zona
	PedestalSpacing = 9, -- separación máxima entre pedestales (se reduce si hay muchos)
	TeleportCooldown = 2,
}

-- Longitud de la Base y posición X de cada tramo de zona
Config.World.BaseLength = Config.Plot.FrontX + Config.Plot.PlazaLength
Config.World.BaseStartX = Config.Plot.FrontX - Config.Plot.MaxSize - 10 -- pared trasera de la Base (detrás de las parcelas)

-- X de inicio del tramo de la zona `index` (la Playa empieza justo donde acaba la Base)
function Config.getZoneX0(index: number): number
	return Config.World.BaseLength + (index - 1) * Config.World.ZoneLength
end

-- Índice de zona según la X (antes de la Playa cuenta como Playa; tras el Espacio, como Espacio)
function Config.getZoneIndexAtX(x: number): number
	return math.clamp(math.floor((x - Config.World.BaseLength) / Config.World.ZoneLength) + 1, 1, #Config.Zones)
end

-- Aspecto de los objetos colocados por rareza (Shape/Material/Scale). Color = Config.Rarities[r].Color
-- Partículas y PointLight desde CinematicLevel >= 2 (Épico+).
Config.PlotVisuals = {
	Comun = { Shape = Enum.PartType.Block, Material = Enum.Material.SmoothPlastic, Size = 2 },
	Raro = { Shape = Enum.PartType.Ball, Material = Enum.Material.SmoothPlastic, Size = 2.2 },
	Epico = { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Glass, Size = 2.4 },
	Legendario = { Shape = Enum.PartType.Block, Material = Enum.Material.SmoothPlastic, Size = 2.6 },
	Mitico = { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Size = 3 },
	Secreto = { Shape = Enum.PartType.Ball, Material = Enum.Material.Glass, Size = 3.4 },
}

-- Índice (colección): cada objeto encontrado se marca. Completar los objetos de una zona (sin contar los Secretos,
-- que son casi imposibles) da +BonusPerZone de dinero/s para siempre.
Config.Index = { BonusPerZone = 0.1 }

-- Objetos que cuentan para completar el índice de una zona (todos menos Secreto)
function Config.indexItemsOf(zoneId: string): { any }
	local list = {}
	for _, rarityId in Config.Rarities.Order do
		if rarityId ~= "Secreto" then
			for _, item in Config.ItemsByZoneRarity[zoneId][rarityId] do
				table.insert(list, item)
			end
		end
	end
	return list
end

function Config.isIndexZoneComplete(discovered, zoneId: string): boolean
	for _, item in Config.indexItemsOf(zoneId) do
		if not discovered[item.Id] then
			return false
		end
	end
	return true
end

-- Multiplicador de dinero por zonas del índice completadas
function Config.getIndexMultiplier(discovered): number
	local n = 0
	for _, zone in Config.Zones do
		if Config.isIndexZoneComplete(discovered or {}, zone.Id) then
			n += 1
		end
	end
	return 1 + n * Config.Index.BonusPerZone
end

-- Venta de objetos del almacén: dinero/s x SellSeconds
Config.SellSeconds = 60

-- Sonidos. Id 0 = sin sonido (el código no reproduce nada si el id es 0).
-- Para activar uno: subir el mp3 indicado a Roblox (Creator Hub > Audio) y pegar aquí el id numérico.
-- Bonus de amigos: cada amigo de Roblox en el mismo servidor da +10% de dinero (máximo 3 amigos = +30%)
Config.FriendBonus = {
	PerFriend = 0.1,
	MaxFriends = 3,
}

Config.Sounds = {
	LootEpic = 0, -- subir assets/sounds/loot_epic.mp3 a Roblox y pegar el id
	LootLegendary = 0, -- subir assets/sounds/loot_legendary.mp3 a Roblox y pegar el id
	LootMythic = 0, -- subir assets/sounds/loot_mythic.mp3 a Roblox y pegar el id
	LootSecret = 0, -- subir assets/sounds/loot_secret.mp3 a Roblox y pegar el id
	SecretAnnouncement = 0, -- subir assets/sounds/secret_announcement.mp3 a Roblox y pegar el id
	BossHit = 0, -- ya no se usa: golpear a un jefe no suena
	BossDefeated = 0, -- subir assets/sounds/boss_defeated.mp3 a Roblox y pegar el id
	Train = 0, -- press de banca: descargar el "huss" del flow de ElevenLabs, subirlo a Roblox y pegar el id
	Purchase = 0, -- subir assets/sounds/purchase.mp3 a Roblox y pegar el id
	Rebirth = 0, -- subir assets/sounds/rebirth.mp3 a Roblox y pegar el id
	Click = 0, -- clic de botones de la UI (assets/sounds/click.mp3)
	-- Música/ambiente por zona (bucle con crossfade, lo reproduce src/client/Ambience.lua). TODO: pegar ids.
	AmbiencePlaya = 0, -- TODO: olas y gaviotas
	AmbienceSelva = 0, -- TODO: pájaros y grillos
	AmbienceVolcan = 0, -- TODO: lava y retumbos
	AmbienceGlaciar = 0, -- TODO: viento helado
	AmbienceCielo = 0, -- TODO: viento suave y coros
	AmbienceEspacio = 0, -- TODO: zumbido espacial
}

-- Máquina personal de la parcela (banco de pesas junto a la entrada) + placa de mejora en el suelo.
-- Es la ÚNICA máquina del juego (las máquinas de las zonas se eliminaron). Pisar la placa (solo el dueño) sube el
-- nivel: coste = BaseCost x CostGrowth^nivelActual (monedas). Multiplicador de fuerza = BonusBase^nivel, que se aplica
-- SIEMPRE a cada entrenamiento (en cualquier parte del mapa) y se multiplica con el rebirth y los boosts.
-- Se reinicia a 0 con cada rebirth (cada rebirth vuelve a exigir la inversión).
-- Escala pensada para sustituir a las máquinas de zona: la vida de los jefes (y la fuerza recomendada) crece x8 por zona,
-- el dinero/s x10 por zona; con mult 1.25^n y coste 1.45^n, x8 de fuerza = ~9.3 niveles = ~x24 de coste (< x10 de ingresos
-- por zona + objetos acumulados). Tabla comprobada en el README (sección Economía de la máquina personal).
Config.PlotMachine = {
	BaseCost = 100,
	CostGrowth = 1.45,
	BonusBase = 1.25,
	MaxLevel = 100,
	PlateCooldown = 1, -- segundos entre usos de la placa por jugador (debounce del servidor)
	StageEvery = 20, -- el aspecto cambia cada N niveles
	-- Aspecto por etapa (0 = niveles 0-19, 1 = 20-39...): material y color de los discos, tamaño, discos por lado, brillo
	Stages = {
		[0] = { Name = "Hierro", Color = Color3.fromRGB(150, 165, 205), Material = Enum.Material.SmoothPlastic, Disc = 2.6, Count = 1, Glow = false },
		[1] = { Name = "Bronce", Color = Color3.fromRGB(255, 150, 85), Material = Enum.Material.SmoothPlastic, Disc = 3.0, Count = 2, Glow = false },
		[2] = { Name = "Plata", Color = Color3.fromRGB(215, 228, 255), Material = Enum.Material.SmoothPlastic, Disc = 3.4, Count = 2, Glow = false },
		[3] = { Name = "Oro", Color = Color3.fromRGB(255, 215, 60), Material = Enum.Material.SmoothPlastic, Disc = 3.8, Count = 3, Glow = true },
		[4] = { Name = "Titán", Color = Color3.fromRGB(90, 255, 230), Material = Enum.Material.Neon, Disc = 4.2, Count = 3, Glow = true },
	},
}

function Config.getPlotMachineCost(level: number): number
	return math.floor(Config.PlotMachine.BaseCost * Config.PlotMachine.CostGrowth ^ level)
end

function Config.getPlotMachineMultiplier(level: number): number
	return Config.PlotMachine.BonusBase ^ level
end

function Config.getPlotMachineStage(level: number): any
	local stage = math.min(math.floor(level / Config.PlotMachine.StageEvery), #Config.PlotMachine.Stages)
	return Config.PlotMachine.Stages[stage], stage
end

-- Máquina de VELOCIDAD de la parcela (cinta de correr, al otro lado de la entrada que la de fuerza). Su nivel sube
-- Humanoid.WalkSpeed (SpeedService, en servidor): BaseWalkSpeed + nivel x SpeedPerLevel (nivel 30 -> 76). Se reinicia con
-- el rebirth, igual que la de fuerza. Más barata que la de fuerza (50 x 1.4^n frente a 100 x 1.45^n): es comodidad, no
-- progreso obligatorio. Coste acumulado hasta el nivel máximo ~3M (la de fuerza llega a 15M en el nivel 30).
Config.SpeedMachine = {
	BaseCost = 50,
	CostGrowth = 1.4,
	BaseWalkSpeed = 16, -- velocidad de Roblox por defecto
	SpeedPerLevel = 2,
	MaxLevel = 30,
	PlateCooldown = 1,
	StageEvery = 10, -- el aspecto cambia cada N niveles
	-- Aspecto por etapa (0 = niveles 0-9, 1 = 10-19...): color del acento de la cinta y brillo
	Stages = {
		[0] = { Name = "Básica", Color = Color3.fromRGB(150, 165, 255), Glow = false },
		[1] = { Name = "Turbo", Color = Color3.fromRGB(80, 190, 255), Glow = false },
		[2] = { Name = "Pro", Color = Color3.fromRGB(60, 225, 255), Glow = true },
		[3] = { Name = "Rayo", Color = Color3.fromRGB(190, 255, 255), Glow = true },
	},
}

function Config.getSpeedMachineCost(level: number): number
	return math.floor(Config.SpeedMachine.BaseCost * Config.SpeedMachine.CostGrowth ^ level)
end

function Config.getWalkSpeed(level: number): number
	local SM = Config.SpeedMachine
	return SM.BaseWalkSpeed + math.clamp(level, 0, SM.MaxLevel) * SM.SpeedPerLevel
end

function Config.getSpeedMachineStage(level: number): any
	local stage = math.min(math.floor(level / Config.SpeedMachine.StageEvery), #Config.SpeedMachine.Stages)
	return Config.SpeedMachine.Stages[stage], stage
end

-- Rebirth. El rebirth n (n = rebirths actuales) exige:
--   monedas >= BaseCost x CostFactor^n, fuerza >= BaseStrength x StrengthFactor^n
--   y haber derrotado al jefe de la zona de índice min(n+1, #Zones).
-- Al hacerlo se reinician Fuerza, Monedas y el nivel de la máquina personal; se mantienen objetos, inventario, zonas y mascotas.
Config.Rebirth = {
	BaseCost = 10000, -- monedas del primer rebirth
	CostFactor = 2.5,
	BaseStrength = 2500, -- fuerza mínima del primer rebirth
	StrengthFactor = 4,
	StrengthBonusPerRebirth = 0.5, -- multiplicador permanente de fuerza = 1 + bonus * rebirths
}

-- Requisitos del siguiente rebirth para un jugador con `rebirths` rebirths
function Config.getRebirthRequirements(rebirths: number)
	local zoneIndex = math.min(rebirths + 1, #Config.Zones)
	return {
		Coins = math.floor(Config.Rebirth.BaseCost * Config.Rebirth.CostFactor ^ rebirths),
		Strength = math.floor(Config.Rebirth.BaseStrength * Config.Rebirth.StrengthFactor ^ rebirths),
		BossZoneId = Config.Zones[zoneIndex].Id,
	}
end

-- Intercambios entre jugadores (solo objetos, sin monedas)
Config.Trade = {
	MinRebirths = 1, -- ambos jugadores necesitan al menos este número de rebirths
	MaxItems = 8, -- objetos máximos por lado
	RequestTimeout = 30, -- segundos hasta que caduca una solicitud
	RequestCooldown = 5, -- segundos mínimos entre solicitudes de un mismo jugador
	MaxRequestsPerMinute = 6,
	MaxIncomingRequests = 5, -- solicitudes pendientes simultáneas que puede recibir un jugador
	CountdownSeconds = 5, -- cuenta atrás tras aceptar ambos (luego ambos deben pulsar Confirmar)
	HistorySize = 20, -- últimos trades en data.TradeHistory
	LogStoreName = "TradeLog", -- DataStore con el registro de trades (si falla, print)
	ActionCooldown = 0.1,
}

-- Developer Products (pociones). Id 0 = sin crear: la tienda muestra "Próximamente" y no se puede comprar.
-- Cada compra suma Minutes x 60 segundos al boost (el tiempo solo corre con el jugador conectado).
Config.Products = {
	Order = { "StrengthX2_15", "StrengthX2_30", "StrengthX2_60", "LuckX2_15", "LuckX2_30", "LuckX2_60" },
	StrengthX2_15 = { Id = 0, Boost = "StrengthX2", Minutes = 15, Price = 49 }, -- TODO: crear en Creator Hub y pegar id
	StrengthX2_30 = { Id = 0, Boost = "StrengthX2", Minutes = 30, Price = 89 }, -- TODO: crear en Creator Hub y pegar id
	StrengthX2_60 = { Id = 0, Boost = "StrengthX2", Minutes = 60, Price = 159 }, -- TODO: crear en Creator Hub y pegar id
	LuckX2_15 = { Id = 0, Boost = "LuckX2", Minutes = 15, Price = 49 }, -- TODO: crear en Creator Hub y pegar id
	LuckX2_30 = { Id = 0, Boost = "LuckX2", Minutes = 30, Price = 89 }, -- TODO: crear en Creator Hub y pegar id
	LuckX2_60 = { Id = 0, Boost = "LuckX2", Minutes = 60, Price = 159 }, -- TODO: crear en Creator Hub y pegar id
}
Config.ProductById = {} :: { [number]: any } -- [Id de Roblox] = definición (solo ids distintos de 0)
for _, key in Config.Products.Order do
	local product: any = (Config.Products :: any)[key]
	product.Key = key
	product.Name = ("%s (%d min)"):format(Config.Boosts[product.Boost].DisplayName, product.Minutes)
	if product.Id ~= 0 then
		Config.ProductById[product.Id] = product
	end
end

-- Game Passes (permanentes). Id 0 = sin crear ("Próximamente").
Config.Passes = {
	Order = { "AutoTrain", "MoneyX2", "ExtraSlots", "LuckPlus" },
	AutoTrain = { -- TODO: crear en Creator Hub y pegar id
		Id = 0, Name = "Auto-entrenar", Description = "Entrena solo, con el mismo límite de velocidad que el clic manual.",
	},
	MoneyX2 = { -- TODO: crear en Creator Hub y pegar id
		Id = 0, Name = "x2 Dinero", Description = "Duplica para siempre el dinero/s de tus objetos.", Multiplier = 2,
	},
	ExtraSlots = { -- TODO: crear en Creator Hub y pegar id
		Id = 0, Name = "+4 Espacios de parcela", Description = "4 espacios más para colocar objetos.", Extra = 4,
	},
	LuckPlus = { -- TODO: crear en Creator Hub y pegar id
		Id = 0, Name = "Suerte+", Description = "x1.5 de probabilidad en Épico o superior. Se multiplica con la Poción x2 Suerte.", Multiplier = 1.5,
	},
}
Config.PassById = {} :: { [number]: string } -- [Id de Roblox] = clave del pase
for _, key in Config.Passes.Order do
	local pass: any = (Config.Passes :: any)[key]
	pass.Key = key
	if pass.Id ~= 0 then
		Config.PassById[pass.Id] = key
	end
end

-- Recompensas (retención). Una recompensa es { CoinsScale = n, Boost = "StrengthX2" | "LuckX2", BoostMinutes = m }.
-- Monedas = MoneyBase de la zona más alta descubierta x CoinsScale (escalan con el progreso del jugador;
-- ya no hay máquinas de zona).
Config.Retention = {
	-- Racha de 7 días: si pasan más de ResetAfterHours desde el último cobro, la racha vuelve al día 1.
	-- Se puede cobrar una vez por día UTC.
	DailyResetAfterHours = 48,
	Daily = {
		{ CoinsScale = 100 },
		{ CoinsScale = 150 },
		{ CoinsScale = 200 },
		{ CoinsScale = 300 },
		{ CoinsScale = 400 },
		{ CoinsScale = 600 },
		{ CoinsScale = 1000, Boost = "StrengthX2", BoostMinutes = 5 }, -- día 7
	},
	-- Por tiempo jugado en la sesión actual (no se guarda: se reinicia al entrar)
	Playtime = {
		{ Minutes = 5, CoinsScale = 50 },
		{ Minutes = 15, CoinsScale = 150 },
		{ Minutes = 30, CoinsScale = 300 },
		{ Minutes = 60, CoinsScale = 600 },
	},
	-- Misiones diarias (UTC): cada jugador recibe MissionsPerDay distintas del pool.
	-- Type: Train (entrenamientos), Boss (jefes derrotados con botín), Epic (objetos Épico o superior), Place (objetos colocados a mano)
	MissionsPerDay = 3,
	Missions = {
		{ Id = "Train100", Type = "Train", Target = 100, Text = "Entrena %d veces", Reward = { CoinsScale = 100 } },
		{ Id = "Train500", Type = "Train", Target = 500, Text = "Entrena %d veces", Reward = { CoinsScale = 250 } },
		{ Id = "Boss2", Type = "Boss", Target = 2, Text = "Derrota %d jefes", Reward = { CoinsScale = 150 } },
		{ Id = "Boss5", Type = "Boss", Target = 5, Text = "Derrota %d jefes", Reward = { CoinsScale = 400 } },
		{ Id = "Epic1", Type = "Epic", Target = 1, Text = "Consigue %d objeto Épico o superior", Reward = { CoinsScale = 300, Boost = "LuckX2", BoostMinutes = 5 } },
		{ Id = "Place3", Type = "Place", Target = 3, Text = "Coloca %d objetos en tu parcela", Reward = { CoinsScale = 80 } },
		{ Id = "Place8", Type = "Place", Target = 8, Text = "Coloca %d objetos en tu parcela", Reward = { CoinsScale = 200 } },
	},
	-- Códigos canjeables una vez por jugador. Expires (opcional) = timestamp UTC (os.time) tras el cual dejan de valer.
	-- Los códigos se escriben en mayúsculas aquí; el jugador puede usar cualquier capitalización.
	Codes = {
		LANZAMIENTO = { Reward = { Boost = "LuckX2", BoostMinutes = 10 } },
		TITAN = { Reward = { CoinsScale = 1000 } },
		-- EJEMPLO = { Reward = { CoinsScale = 500 }, Expires = 1893456000 }, -- caduca el 2030-01-01 UTC
	},
	CodeCooldown = 1.5, -- segundos mínimos entre intentos de canje de un jugador
}
Config.MissionById = {} :: { [string]: any }
for _, mission in Config.Retention.Missions do
	Config.MissionById[(mission :: any).Id] = mission
end

-- Clasificaciones globales (OrderedDataStore). Se actualizan cada UpdateInterval segundos y se pintan
-- en tableros físicos (SurfaceGui) en la Playa.
Config.Leaderboards = {
	UpdateInterval = 180, -- segundos (2-5 min)
	Size = 10, -- puestos mostrados
	Boards = {
		{ Id = "MaxStrength", Title = "Fuerza máxima", StoreName = "AscensoTitan_LB_MaxStrength_v1" },
		{ Id = "Rebirths", Title = "Rebirths", StoreName = "AscensoTitan_LB_Rebirths_v1" },
		{ Id = "Income", Title = "Dinero/s", StoreName = "AscensoTitan_LB_Income_v1" },
	},
}

-- Datos
Config.Data = {
	StoreName = "AscensoTitan_Players_v1",
	AutosaveInterval = 60,
	LoadRetries = 5,
	LockTimeout = 120, -- segundos tras los cuales un lock de otro servidor se considera caducado
}

return Config
