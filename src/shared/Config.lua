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

-- Mundo generado por código (ZoneService) si no existe Workspace.Zones
Config.World = {
	ZoneLength = 200, -- largo de cada zona en el eje X
	ZoneWidth = 120, -- ancho (eje Z)
	MaxInteractDistance = 18, -- distancia máxima jugador-máquina validada en servidor
	TeleportCooldown = 1, -- segundos mínimos entre teletransportes pedidos por el cliente
	Seed = 20250601, -- semilla de la decoración procedural (WorldBuilder): mismo mapa en cada servidor
}

-- Zonas ordenadas por progresión. Son de libre recorrido: no hay barreras. Una zona se "descubre"
-- al derrotar al jefe de la anterior (Playa siempre) y entonces se puede viajar a ella desde el panel.
-- RecommendedStrength es solo informativa. MoneyBase = dinero/s de un objeto Común de la zona.
-- Máquinas: Multiplier de fuerza por entrenamiento, Cost en monedas (3 por zona).
-- Costes: MoneyBase x {1000, 3000, 9000} (Playa: gratis, x1000, x3000). Ver notas de economía en el README.
Config.Zones = {
	{
		Id = "Playa", Name = "Playa", RecommendedStrength = 300, MoneyBase = 1,
		Color = Color3.fromRGB(240, 220, 150),
		Machines = {
			{ Name = "Arena", Multiplier = 1, Cost = 0 },
			{ Name = "Pesas de Playa", Multiplier = 2, Cost = 1000 },
			{ Name = "Remo Costero", Multiplier = 4, Cost = 3000 },
		},
	},
	{
		Id = "Selva", Name = "Selva", RecommendedStrength = 2500, MoneyBase = 10,
		Color = Color3.fromRGB(60, 170, 80),
		Machines = {
			{ Name = "Tronco", Multiplier = 8, Cost = 10000 },
			{ Name = "Liana", Multiplier = 16, Cost = 30000 },
			{ Name = "Piedra Ancestral", Multiplier = 32, Cost = 90000 },
		},
	},
	{
		Id = "Volcan", Name = "Volcán", RecommendedStrength = 20000, MoneyBase = 100,
		Color = Color3.fromRGB(230, 80, 30),
		Machines = {
			{ Name = "Roca", Multiplier = 64, Cost = 100000 },
			{ Name = "Magma", Multiplier = 128, Cost = 300000 },
			{ Name = "Obsidiana", Multiplier = 256, Cost = 900000 },
		},
	},
	{
		Id = "Glaciar", Name = "Glaciar", RecommendedStrength = 160000, MoneyBase = 1000,
		Color = Color3.fromRGB(150, 220, 255),
		Machines = {
			{ Name = "Hielo", Multiplier = 512, Cost = 1000000 },
			{ Name = "Cristal", Multiplier = 1024, Cost = 3000000 },
			{ Name = "Iceberg", Multiplier = 2048, Cost = 9000000 },
		},
	},
	{
		Id = "Cielo", Name = "Cielo", RecommendedStrength = 1300000, MoneyBase = 10000,
		Color = Color3.fromRGB(130, 170, 255),
		Machines = {
			{ Name = "Nube", Multiplier = 4096, Cost = 10000000 },
			{ Name = "Rayo", Multiplier = 8192, Cost = 30000000 },
			{ Name = "Tormenta", Multiplier = 16384, Cost = 90000000 },
		},
	},
	{
		Id = "Espacio", Name = "Espacio", RecommendedStrength = 10000000, MoneyBase = 100000,
		Color = Color3.fromRGB(120, 60, 200),
		Machines = {
			{ Name = "Meteorito", Multiplier = 32768, Cost = 100000000 },
			{ Name = "Agujero Negro", Multiplier = 65536, Cost = 300000000 },
			{ Name = "Supernova", Multiplier = 131072, Cost = 900000000 },
		},
	},
}

-- Índices derivados. Id de máquina = "<ZonaId>_<n>" (p.ej. "Selva_2").
Config.ZoneById = {} :: { [string]: any }
Config.ZoneIndexById = {} :: { [string]: number }
Config.MachineById = {} :: { [string]: any } -- { Id, Name, Multiplier, Cost, ZoneId }
for index, zone in Config.Zones do
	Config.ZoneById[zone.Id] = zone
	Config.ZoneIndexById[zone.Id] = index
	for n, machine in zone.Machines do
		local m: any = machine
		m.Id = zone.Id .. "_" .. n
		m.ZoneId = zone.Id
		Config.MachineById[m.Id] = m
	end
end

Config.DefaultZoneId = "Playa"
Config.DefaultMachineId = "Playa_1"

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
	BaseSlots = 6,
	SlotsPerRebirth = 2, -- cada rebirth añade espacios
	-- Parcelas generadas por código (zona "Base", junto al spawn de la Playa) si no existe Workspace.Plots
	Count = 8,
	Columns = 4, -- parcelas por fila (2 filas)
	CellSize = 50, -- lado de la celda de cada parcela (studs)
	BaseSize = 30, -- lado inicial de la parcela
	GrowthEvery = 5, -- cada N rebirths la parcela crece
	GrowthStep = 5, -- studs que crece el lado en cada salto
	MaxSize = 48, -- no puede superar la celda
	PedestalSpacing = 9, -- separación máxima entre pedestales (se reduce si hay muchos)
	TeleportCooldown = 2,
}

-- Aspecto de los objetos colocados por rareza (Shape/Material/Scale). Color = Config.Rarities[r].Color
-- Partículas y PointLight desde CinematicLevel >= 2 (Épico+).
Config.PlotVisuals = {
	Comun = { Shape = Enum.PartType.Block, Material = Enum.Material.Slate, Size = 2 },
	Raro = { Shape = Enum.PartType.Ball, Material = Enum.Material.SmoothPlastic, Size = 2.2 },
	Epico = { Shape = Enum.PartType.Cylinder, Material = Enum.Material.Glass, Size = 2.4 },
	Legendario = { Shape = Enum.PartType.Block, Material = Enum.Material.Metal, Size = 2.6 },
	Mitico = { Shape = Enum.PartType.Ball, Material = Enum.Material.Neon, Size = 3 },
	Secreto = { Shape = Enum.PartType.Ball, Material = Enum.Material.Glass, Size = 3.4 },
}

-- Venta de objetos del almacén: dinero/s x SellSeconds
Config.SellSeconds = 60

-- Sonidos. Id 0 = sin sonido (el código no reproduce nada si el id es 0).
-- Para activar uno: subir el mp3 indicado a Roblox (Creator Hub > Audio) y pegar aquí el id numérico.
Config.Sounds = {
	LootEpic = 0, -- subir assets/sounds/loot_epic.mp3 a Roblox y pegar el id
	LootLegendary = 0, -- subir assets/sounds/loot_legendary.mp3 a Roblox y pegar el id
	LootMythic = 0, -- subir assets/sounds/loot_mythic.mp3 a Roblox y pegar el id
	LootSecret = 0, -- subir assets/sounds/loot_secret.mp3 a Roblox y pegar el id
	SecretAnnouncement = 0, -- subir assets/sounds/secret_announcement.mp3 a Roblox y pegar el id
	BossHit = 0, -- subir assets/sounds/boss_hit.mp3 a Roblox y pegar el id
	BossDefeated = 0, -- subir assets/sounds/boss_defeated.mp3 a Roblox y pegar el id
	Train = 0, -- subir assets/sounds/train.mp3 a Roblox y pegar el id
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
-- Pisar la placa (solo el dueño) sube el nivel: coste = BaseCost x CostGrowth^nivelActual (monedas).
-- Bonus: multiplicador de fuerza = 1 + nivel x BonusPerLevel, que se aplica a CADA entrenamiento mientras el
-- jugador esté dentro de SU parcela (se multiplica con el rebirth, la máquina de zona y los boosts).
-- Se reinicia a 0 con cada rebirth (así cada rebirth vuelve a exigir la inversión; ver README).
-- Economía (nivel: coste acumulado / multiplicador): 1: 100 / x1.5, 5: ~1.6K / x3.5, 10: ~18K / x6, 20: ~2M / x11.
-- Para comparar: la máquina Playa x2 cuesta 1.000 y el primer rebirth pide 10.000 monedas.
Config.PlotMachine = {
	BaseCost = 100,
	CostGrowth = 1.6,
	BonusPerLevel = 0.5,
	MaxLevel = 20,
	PlateCooldown = 1, -- segundos entre usos de la placa por jugador (debounce del servidor)
	StageEvery = 5, -- el aspecto cambia cada N niveles
	-- Aspecto por etapa (0 = niveles 0-4, 1 = 5-9...): material y color de los discos, tamaño, discos por lado, brillo
	Stages = {
		[0] = { Name = "Hierro", Color = Color3.fromRGB(95, 100, 110), Material = Enum.Material.Metal, Disc = 2.6, Count = 1, Glow = false },
		[1] = { Name = "Bronce", Color = Color3.fromRGB(190, 120, 70), Material = Enum.Material.Metal, Disc = 3.0, Count = 2, Glow = false },
		[2] = { Name = "Plata", Color = Color3.fromRGB(205, 210, 222), Material = Enum.Material.DiamondPlate, Disc = 3.4, Count = 2, Glow = false },
		[3] = { Name = "Oro", Color = Color3.fromRGB(255, 205, 70), Material = Enum.Material.Metal, Disc = 3.8, Count = 3, Glow = true },
		[4] = { Name = "Titán", Color = Color3.fromRGB(90, 255, 230), Material = Enum.Material.Neon, Disc = 4.2, Count = 3, Glow = true },
	},
}

function Config.getPlotMachineCost(level: number): number
	return math.floor(Config.PlotMachine.BaseCost * Config.PlotMachine.CostGrowth ^ level)
end

function Config.getPlotMachineMultiplier(level: number): number
	return 1 + level * Config.PlotMachine.BonusPerLevel
end

function Config.getPlotMachineStage(level: number): any
	local stage = math.min(math.floor(level / Config.PlotMachine.StageEvery), #Config.PlotMachine.Stages)
	return Config.PlotMachine.Stages[stage], stage
end

-- Rebirth. El rebirth n (n = rebirths actuales) exige:
--   monedas >= BaseCost x CostFactor^n, fuerza >= BaseStrength x StrengthFactor^n
--   y haber derrotado al jefe de la zona de índice min(n+1, #Zones).
-- Al hacerlo se reinician Fuerza y Monedas (y las máquinas); se mantienen objetos, inventario, zonas y mascotas.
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
-- una máquina cuesta MoneyBase x 1000 / 3000 / 9000).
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
