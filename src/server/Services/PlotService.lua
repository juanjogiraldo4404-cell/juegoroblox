--!nonstrict
-- Parcelas visuales: asigna una parcela libre a cada jugador al entrar y la libera al salir.
-- Los pedestales visibles son los espacios (BaseSlots + SlotsPerRebirth x rebirths); cada objeto colocado
-- aparece sobre su pedestal como un modelo simple (forma/material/color por rareza, partículas y luz en Épico+,
-- cartel con nombre y "$X/s"). Cada Config.Plot.GrowthEvery rebirths la parcela crece (más área).
--
-- Contrato de un mapa propio: Workspace.Plots/<cualquier nombre> (Model o Folder) con una BasePart "Floor"
-- (el centro, la orientación y el tamaño X/Z de la parcela; el frente/entrada es +Z local, el cartel va atrás).
-- Si no existe Workspace.Plots se genera la Base: 4 parcelas a cada lado del camino recto (x = 0 .. BaseLength),
-- enfrentadas, todas iguales y con la entrada mirando al camino. Al crecer, la entrada se queda fija junto al camino.
--
-- APARECER EN LA PARCELA (robusto, no depende del orden de eventos):
--   1. La parcela se asigna en PlayerAdded (sin esperar a la carga de datos).
--   2. Cada parcela tiene su SpawnLocation (Neutral, Duration 0): se activa al asignarla y se pone en
--      player.RespawnLocation, así el motor ya hace aparecer al jugador allí, también tras morir. Los SpawnLocation
--      globales se desactivan (solo se activa el de respaldo si no hay parcela libre).
--   3. Red de seguridad: en cada CharacterAdded (espera HumanoidRootPart) y al asignar la parcela con un personaje ya
--      existente se hace PivotTo a la parcela, comprobando y reintentando unos instantes por si el motor recoloca al
--      personaje después de CharacterAdded.
-- Junto a la entrada (lado derecho) hay una máquina de entrenamiento personal (banco de pesas con discos) y, a su
-- lado, una placa de presión: pisarla (solo el dueño, debounce Config.PlotMachine.PlateCooldown) sube
-- data.PlotMachineLevel pagando monedas. Es la única máquina del juego y su multiplicador se aplica siempre
-- (TrainingService.getPlotMachineMultiplier).

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local IncomeService = require(script.Parent.IncomeService)
local WorldBuilder = require(script.Parent.WorldBuilder)
local TrainingService = require(script.Parent.TrainingService)
local Sfx = require(script.Parent.Parent.Sfx)

local PlotService = {}

local teleportRemote = Remotes.getEvent("TeleportToPlot")
local notifyRemote = Remotes.getEvent("Notify")

local FLOOR_FREE_COLOR = Color3.fromRGB(132, 150, 122)
local FLOOR_OWNED_COLOR = Color3.fromRGB(104, 168, 92)
local WOOD = Color3.fromRGB(150, 108, 68)
local WOOD_DARK = Color3.fromRGB(104, 74, 50)
local PATH_COLOR = Color3.fromRGB(176, 166, 150)
local PLATE_GOOD = Color3.fromRGB(70, 225, 105)
local PLATE_BAD = Color3.fromRGB(235, 75, 70)
local PLATE_MAX = Color3.fromRGB(255, 205, 70)
local SPAWN_LOCAL_X = -14 -- el SpawnLocation está dentro de la parcela, a la izquierda de la puerta
local SPAWN_FROM_FRONT = 7 -- studs hacia dentro desde el borde de la entrada
local FRONT_RESERVE = 12 -- studs libres delante (entrada, máquina personal y placa)
local ENTRANCE_HALF = 4 -- medio ancho de la puerta de la valla
local BORDER_FREE_COLOR = Color3.fromRGB(110, 115, 130)
local BORDER_OWNED_COLOR = Color3.fromRGB(70, 220, 255)
local PEDESTAL_COLOR = Color3.fromRGB(235, 235, 245)
local PEDESTAL_HEIGHT = 1.5
local MIN_SPACING = 5

local plots = {} -- lista de { Model, Floor, Content, Sign, Board, BaseSize, Generated, Owner, SlotOf, Level }
local plotOf = {} -- [Player] = plot
local lastTeleport = {} -- [Player] = os.clock()
local lastPlate = {} -- [Player] = os.clock() del último uso de la placa
local fallbackSpawns = {} -- SpawnLocation globales desactivados (respaldo si no hay parcela libre)
local hooked = {} -- [Player] = true si ya se conectó CharacterAdded

local function notify(player, text: string, kind: string)
	notifyRemote:FireClient(player, { Text = text, Kind = kind })
end

local function getRoot(player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart")
end

-- ---------------------------------------------------------------------------
-- Utilidades de construcción
-- ---------------------------------------------------------------------------

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Cartel BillboardGui con `rows` líneas de texto (2 por defecto). Devuelve las etiquetas { línea1, línea2... }
local function makeBillboard(parent: BasePart, offset: Vector3, width: number, height: number, maxDistance: number, rows: number?)
	rows = rows or 2
	local gui = Instance.new("BillboardGui")
	gui.Name = "Info"
	gui.Size = UDim2.fromOffset(width, height)
	gui.StudsOffset = offset
	gui.MaxDistance = maxDistance
	gui.Parent = parent
	local labels = {}
	for i = 1, rows do
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 1 / rows, 0)
		label.Position = UDim2.fromScale(0, (i - 1) / rows)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2.5
		stroke.Color = Color3.fromRGB(20, 20, 30)
		stroke.Parent = label
		label.Parent = gui
		labels[i] = label
	end
	return labels
end

-- ---------------------------------------------------------------------------
-- Parcela: tamaño, cartel y pedestales
-- ---------------------------------------------------------------------------

-- Cartel de dueño: tablón de madera sobre dos postes, atrás en el centro, con texto en ambas caras
local function placeSign(plot)
	local floor = plot.Floor
	local top = floor.Size.Y / 2
	local z = -floor.Size.Z / 2 + 2.4
	plot.Sign.CFrame = floor.CFrame * CFrame.new(0, top + 6.4, z)
	for i, side in { -1, 1 } do
		plot.SignPosts[i].CFrame = floor.CFrame * CFrame.new(side * 5.6, top + 3.1, z)
	end
end

-- Valla de madera con puerta al frente, pilares de la puerta, "plaza" de entrada, bordes de neón y postes de esquina.
-- Se reconstruye solo si cambia el tamaño; el color de neón/pilares sigue al dueño.
local function updateBorders(plot)
	local floor = plot.Floor
	local sx, sz, top = floor.Size.X, floor.Size.Z, floor.Size.Y / 2
	local color = if plot.Owner then BORDER_OWNED_COLOR else BORDER_FREE_COLOR
	local specs = {
		{ Vector3.new(sx + 0.8, 0.7, 0.8), Vector3.new(0, 0, sz / 2) },
		{ Vector3.new(sx + 0.8, 0.7, 0.8), Vector3.new(0, 0, -sz / 2) },
		{ Vector3.new(0.8, 0.7, sz + 0.8), Vector3.new(sx / 2, 0, 0) },
		{ Vector3.new(0.8, 0.7, sz + 0.8), Vector3.new(-sx / 2, 0, 0) },
	}
	for i, spec in specs do
		local border = plot.Borders[i]
		border.Size = spec[1]
		border.CFrame = floor.CFrame * CFrame.new(spec[2] + Vector3.new(0, top + 0.35, 0))
		border.Color = color
	end
	local corners = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
	for i, c in corners do
		plot.Posts[i].CFrame = floor.CFrame * CFrame.new(c[1] * sx / 2, top + 1.4, c[2] * sz / 2)
		plot.Posts[i].Color = if plot.Owner then Color3.fromRGB(245, 250, 255) else Color3.fromRGB(190, 190, 200)
	end
	for _, cap in plot.GateCaps do
		cap.Color = color
	end

	local key = sx .. "x" .. sz
	if plot.FenceKey == key then
		return
	end
	plot.FenceKey = key
	local fence = plot.Fence
	fence:ClearAllChildren()
	plot.GateCaps = {}
	local ix, iz = sx / 2 - 1.3, sz / 2 - 1.3 -- la valla va 1.3 studs hacia dentro del borde
	local function at(x: number, y: number, z: number)
		return floor.CFrame * CFrame.new(x, top + y, z)
	end
	local function post(x: number, z: number)
		makePart("Poste", Vector3.new(0.7, 3, 0.7), at(x, 1.5, z), WOOD_DARK, Enum.Material.WoodPlanks, fence)
	end
	-- Tramo recto: dos listones y postes cada <= 5 studs. axis "x": de (a, c) a (b, c); "z": de (c, a) a (c, b)
	local function run(axis: string, a: number, b: number, c: number)
		local len = b - a
		local mid = (a + b) / 2
		for _, h in { 1.1, 2.2 } do
			local size = if axis == "x" then Vector3.new(len, 0.3, 0.3) else Vector3.new(0.3, 0.3, len)
			local cf = if axis == "x" then at(mid, h, c) else at(c, h, mid)
			makePart("Liston", size, cf, WOOD, Enum.Material.WoodPlanks, fence)
		end
		local n = math.max(1, math.ceil(len / 5))
		for i = 0, n do
			local v = a + len * i / n
			if axis == "x" then post(v, c) else post(c, v) end
		end
	end
	run("x", -ix, ix, -iz) -- atrás
	run("z", -iz, iz, -ix) -- izquierda
	run("z", -iz, iz, ix) -- derecha
	run("x", -ix, -ENTRANCE_HALF, iz) -- frente, a cada lado de la puerta
	run("x", ENTRANCE_HALF, ix, iz)
	-- Pilares de la puerta con remate de neón
	for _, side in { -1, 1 } do
		local pillar = makePart("PilarPuerta", Vector3.new(1.3, 4, 1.3), at(side * ENTRANCE_HALF, 2, iz), Color3.fromRGB(235, 235, 245), Enum.Material.Marble, fence)
		local cap = makePart("RematePuerta", Vector3.new(1.1, 1.1, 1.1), at(side * ENTRANCE_HALF, 4.4, iz), color, Enum.Material.Neon, fence)
		cap.Shape = Enum.PartType.Ball
		cap.CanCollide = false
		cap.CastShadow = false
		table.insert(plot.GateCaps, cap)
	end
	-- Plaza de entrada: adoquín claro (0.1 de alto apoyado sobre el suelo, sin solaparse con él)
	local plaza = makePart("Camino", Vector3.new(ENTRANCE_HALF * 2, 0.1, FRONT_RESERVE), at(0, 0.05, sz / 2 - FRONT_RESERVE / 2), PATH_COLOR, Enum.Material.Cobblestone, fence)
	plaza.CanCollide = false
	plaza.CastShadow = false
end

local function levelFor(rebirths: number): number
	return math.floor(rebirths / Config.Plot.GrowthEvery)
end

-- Punto de aparición: SpawnLocation invisible dentro de la parcela, junto a la entrada (frente = +Z local del suelo)
local function placeSpawn(plot)
	local floor = plot.Floor
	local top = floor.Size.Y / 2
	plot.Spawn.CFrame = floor.CFrame * CFrame.new(SPAWN_LOCAL_X, top + 0.2, floor.Size.Z / 2 - SPAWN_FROM_FRONT)
	local pos = plot.Spawn.Position + Vector3.new(0, 3.5, 0)
	plot.SpawnTarget = CFrame.lookAt(pos, pos + floor.CFrame.LookVector) -- mirando hacia dentro de la parcela
end

local function setSize(plot, level: number)
	local grow = Config.Plot.GrowthStep * level
	local floor = plot.Floor
	local x, z = plot.BaseSize.X + grow, plot.BaseSize.Z + grow
	if plot.Generated then
		x, z = math.min(x, Config.Plot.MaxSize), math.min(z, Config.Plot.MaxSize)
	end
	floor.Size = Vector3.new(x, floor.Size.Y, z)
	if plot.Generated and plot.Anchor then
		-- La entrada (borde frontal) se queda fija junto al camino: la parcela crece hacia atrás y a los lados
		floor.CFrame = plot.Anchor * CFrame.new(0, 0, -z / 2)
	end
	if plot.Spawn then
		placeSpawn(plot)
	end
	if plot.Borders then
		updateBorders(plot)
	end
end

local function setOwnerVisuals(plot)
	local owner = plot.Owner
	plot.Model:SetAttribute("OwnerUserId", owner and owner.UserId or nil)
	plot.Floor.Color = if owner then FLOOR_OWNED_COLOR else FLOOR_FREE_COLOR
	if plot.Borders then
		updateBorders(plot)
	end
	local top, bottom = if owner then "Parcela de" else "Parcela", if owner then owner.DisplayName else "libre"
	for _, pair in plot.BoardLabels do
		pair[1].Text = top
		pair[2].Text = bottom
	end
	plot.NameLabel.Text = if owner then owner.DisplayName else "Parcela libre"
end

-- Posiciones locales (x, z) de los pedestales: cuadrícula centrada, separación adaptada al espacio
local function pedestalLayout(floorSize: Vector3, slots: number): ({ Vector2 }, number)
	local width = floorSize.X - 6
	local depth = floorSize.Z - 8 - FRONT_RESERVE -- 8 atrás (cartel) + FRONT_RESERVE delante (entrada, máquina y placa)
	local centerZ = (-floorSize.Z / 2 + 8 + floorSize.Z / 2 - FRONT_RESERVE) / 2
	local spacing, cols = Config.Plot.PedestalSpacing, 1
	while true do
		cols = math.max(1, math.floor(width / spacing) + 1)
		local rows = math.ceil(slots / cols)
		if (rows - 1) * spacing <= depth or spacing <= MIN_SPACING then
			break
		end
		spacing = math.max(MIN_SPACING, spacing - 0.5)
	end
	cols = math.min(cols, slots)
	local rows = math.ceil(slots / cols)
	local positions = {}
	for k = 0, slots - 1 do
		local col, row = k % cols, k // cols
		local inRow = if row == rows - 1 then slots - row * cols else cols
		positions[k + 1] = Vector2.new((col - (inRow - 1) / 2) * spacing, centerZ + (row - (rows - 1) / 2) * spacing)
	end
	return positions, spacing
end

-- Modelo simple de un objeto sobre un pedestal (position = centro de la cara superior del pedestal)
local function buildItem(plot, def, position: Vector3)
	local rarity = Config.Rarities[def.Rarity]
	local visual = Config.PlotVisuals[def.Rarity]
	local size = visual.Size
	local center = position + Vector3.new(0, size / 2 + 0.4, 0)
	local cf = plot.Floor.CFrame.Rotation + center
	local partSize = Vector3.new(size, size, size)
	if visual.Shape == Enum.PartType.Cylinder then
		partSize = Vector3.new(size * 0.8, size, size) -- eje X = altura
		cf *= CFrame.Angles(0, 0, math.rad(90))
	elseif def.Rarity == "Legendario" then
		cf *= CFrame.Angles(math.rad(45), math.rad(45), 0) -- cubo apoyado en una arista
	end

	local part = makePart(def.Name, partSize, cf, rarity.Color, visual.Material, plot.Content)
	part.Shape = visual.Shape
	part.CanCollide = false
	part:SetAttribute("Rarity", def.Rarity)

	local labels = makeBillboard(part, Vector3.new(0, size / 2 + 2, 0), 170, 48, 70)
	labels[1].Text = def.Name
	labels[1].TextColor3 = rarity.UiColor
	labels[2].Text = ("$%s/s"):format(NumberFormat.format(def.Income))
	labels[2].TextColor3 = Color3.fromRGB(120, 230, 140)

	local level = rarity.CinematicLevel
	if level >= 2 then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Color = ColorSequence.new(rarity.UiColor)
		emitter.LightEmission = 0.8
		emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
		emitter.Lifetime = NumberRange.new(1, 2)
		emitter.Rate = 4 + level * 4
		emitter.Speed = NumberRange.new(1, 3)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Parent = part
		local light = Instance.new("PointLight")
		light.Color = rarity.UiColor
		light.Brightness = 0.6 + level * 0.4
		light.Range = 6 + level * 2
		light.Parent = part
	end
end

-- ---------------------------------------------------------------------------
-- Máquina personal y placa de mejora
-- ---------------------------------------------------------------------------

local PM = Config.PlotMachine

-- Texto/colores de la placa según el estado del dueño (monedas, nivel)
local function updatePlateGui(plot, data)
	local labels = plot.PlateLabels
	if not labels or not plot.Owner or not data then
		return
	end
	local level = data.PlotMachineLevel or 0
	local state
	if level >= PM.MaxLevel then
		state = "max"
		labels[2].Text = ("Nivel %d (máximo)"):format(level)
		labels[3].Text = ("Fuerza x%s en todo el mapa"):format(NumberFormat.format(Config.getPlotMachineMultiplier(level)))
		labels[4].Text = "NIVEL MÁXIMO"
	else
		local cost = Config.getPlotMachineCost(level)
		state = if data.Coins >= cost then "good" else "bad"
		labels[2].Text = ("Nivel %d  >  %d"):format(level, level + 1)
		labels[3].Text = ("Bonus x%s  >  x%s"):format(NumberFormat.format(Config.getPlotMachineMultiplier(level)), NumberFormat.format(Config.getPlotMachineMultiplier(level + 1)))
		labels[4].Text = ("Coste: %s"):format(NumberFormat.format(cost))
	end
	if plot.PlateState ~= state then
		plot.PlateState = state
		local color = if state == "good" then PLATE_GOOD elseif state == "bad" then PLATE_BAD else PLATE_MAX
		labels[4].TextColor3 = color
		if plot.PlatePad then
			plot.PlatePad.Color = color
		end
		if plot.PlateRing then
			plot.PlateRing.Color = color
		end
	end
end

local updateMachine -- se define más abajo

-- Sube un nivel si el dueño puede pagarlo (lo llama la placa; todo se valida aquí)
local function upgradeMachine(plot, player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local level = data.PlotMachineLevel or 0
	if level >= PM.MaxLevel then
		notify(player, "Tu máquina ya está al nivel máximo", "Info")
		return
	end
	local cost = Config.getPlotMachineCost(level)
	if data.Coins < cost then
		notify(player, ("Te faltan %s monedas para mejorar la máquina"):format(NumberFormat.format(cost - data.Coins)), "Error")
		return
	end
	data.Coins -= cost
	data.PlotMachineLevel = level + 1
	TrainingService.syncStats(player)
	Sfx.fire(player, "Purchase")
	local _, stageNow = Config.getPlotMachineStage(level + 1)
	local _, stageBefore = Config.getPlotMachineStage(level)
	notify(player, ("Máquina mejorada: nivel %d (fuerza x%s)%s"):format(
		level + 1, NumberFormat.format(Config.getPlotMachineMultiplier(level + 1)),
		if stageNow > stageBefore then " - ¡nuevo aspecto!" else ""
	), "Success")

	-- La placa se hunde y vuelve; partículas en la placa y en la máquina
	local pad = plot.PlatePad
	if pad and pad.Parent then
		local up = pad.CFrame
		TweenService:Create(pad, TweenInfo.new(0.12), { CFrame = up - Vector3.new(0, 0.25, 0) }):Play()
		task.delay(0.7, function()
			if pad.Parent then
				TweenService:Create(pad, TweenInfo.new(0.2), { CFrame = up }):Play()
			end
		end)
		local burst = pad:FindFirstChild("Burst")
		if burst then
			burst:Emit(25)
		end
	end
	plot.MachineKey = nil -- fuerza reconstruir con el nuevo nivel
	updateMachine(plot, data)
	if plot.MachineBurst then
		plot.MachineBurst:Emit(45)
	end
end

local function onPlateTouched(plot, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player then
		return
	end
	local now = os.clock()
	if lastPlate[player] and now - lastPlate[player] < PM.PlateCooldown then
		return
	end
	lastPlate[player] = now
	if plot.Owner ~= player then
		if plot.Owner then
			notify(player, ("Esta máquina es de %s"):format(plot.Owner.DisplayName), "Error")
		end
		return
	end
	upgradeMachine(plot, player)
end

local function buildPlate(plot)
	local floor = plot.Floor
	local folder = plot.PlateFolder
	folder:ClearAllChildren()
	plot.PlatePad, plot.PlateRing, plot.PlateLabels, plot.PlateState = nil, nil, nil, nil
	local top = floor.Size.Y / 2
	local cx, cz = floor.Size.X / 2 - 11.5, floor.Size.Z / 2 - 5.5
	local function at(y: number)
		return floor.CFrame * CFrame.new(cx, top + y, cz) * CFrame.Angles(0, 0, math.rad(90)) -- cilindro vertical
	end
	local function disc(name: string, diameter: number, height: number, y: number, color: Color3, material: Enum.Material)
		local p = makePart(name, Vector3.new(height, diameter, diameter), at(y), color, material, folder)
		p.Shape = Enum.PartType.Cylinder
		p.CanCollide = false
		p.CastShadow = false
		return p
	end
	local ring = disc("PlacaAnillo", 5.8, 0.12, 0.06, PLATE_BAD, Enum.Material.Neon)
	disc("PlacaBase", 5.2, 0.35, 0.175, Color3.fromRGB(52, 56, 68), Enum.Material.Concrete)
	local pad = disc("Placa", 4.2, 0.2, 0.45, PLATE_BAD, Enum.Material.Neon)
	pad.CanCollide = false
	local burst = Instance.new("ParticleEmitter")
	burst.Name = "Burst"
	burst.Rate = 0
	burst.Enabled = false
	burst.Color = ColorSequence.new(PLATE_GOOD, Color3.fromRGB(255, 240, 120))
	burst.LightEmission = 0.8
	burst.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 0) })
	burst.Lifetime = NumberRange.new(0.6, 1.2)
	burst.Speed = NumberRange.new(8, 14)
	burst.SpreadAngle = Vector2.new(40, 40)
	burst.EmissionDirection = Enum.NormalId.Right -- tras girar el cilindro, la cara "arriba" es X local
	burst.Acceleration = Vector3.new(0, -12, 0)
	burst.Parent = pad

	-- Zona de toque invisible (más alta que la placa para que Touched sea fiable al caminar)
	local trigger = makePart("PlacaZona", Vector3.new(4.6, 2.5, 4.6), floor.CFrame * CFrame.new(cx, top + 1.25, cz), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, folder)
	trigger.Transparency = 1
	trigger.CanCollide = false
	trigger.CanQuery = false
	trigger.CastShadow = false
	trigger.Touched:Connect(function(hit)
		onPlateTouched(plot, hit)
	end)

	plot.PlatePad, plot.PlateRing = pad, ring
	plot.PlateLabels = makeBillboard(trigger, Vector3.new(0, 3.2, 0), 260, 120, 60, 4)
	plot.PlateLabels[1].Text = "Mejorar máquina"
	plot.PlateLabels[1].TextColor3 = Color3.fromRGB(255, 225, 90)
end

local function buildMachine(plot, level: number)
	local floor = plot.Floor
	local folder = plot.MachineFolder
	folder:ClearAllChildren()
	plot.MachineBurst = nil
	local stage = Config.getPlotMachineStage(level)
	local top = floor.Size.Y / 2
	local origin = floor.CFrame * CFrame.new(floor.Size.X / 2 - 4.5, top, floor.Size.Z / 2 - 5.5) * CFrame.Angles(0, math.rad(90), 0)
	-- Marco local: X = eje de la barra, Z = largo del banco, Y = arriba (origen en el suelo)
	local function P(name: string, shape: Enum.PartType, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material, extra: CFrame?)
		local p = makePart(name, size, origin * CFrame.new(offset) * (extra or CFrame.new()), color, material, folder)
		p.Shape = shape
		p.CastShadow = false
		return p
	end
	local steel, dark = Color3.fromRGB(205, 208, 214), Color3.fromRGB(48, 50, 60)
	local accent = stage.Color
	local BLOCK, CYL = Enum.PartType.Block, Enum.PartType.Cylinder

	P("Base", BLOCK, Vector3.new(7.8, 0.3, 5), Vector3.new(0, 0.15, 0), dark, Enum.Material.Concrete)
	-- Tiras de aspecto sobre la base (apoyadas encima, no coplanares con ella)
	for _, side in { -1, 1 } do
		local strip = P("Tira", BLOCK, Vector3.new(7.4, 0.08, 0.18), Vector3.new(0, 0.34, side * 2.3), accent, if stage.Glow then Enum.Material.Neon else Enum.Material.Metal)
		strip.CanCollide = false
	end
	-- Banco: patas, asiento y respaldo acolchado
	for _, z in { -1.5, 1.5 } do
		P("Pata", BLOCK, Vector3.new(0.5, 1.3, 0.5), Vector3.new(0, 0.95, z), steel, Enum.Material.Metal)
	end
	P("Asiento", BLOCK, Vector3.new(1.5, 0.6, 4.2), Vector3.new(0, 1.9, 0.2), Color3.fromRGB(170, 45, 50), Enum.Material.Fabric)
	P("Respaldo", BLOCK, Vector3.new(1.5, 0.5, 1.6), Vector3.new(0, 2.45, 2.0), Color3.fromRGB(150, 38, 44), Enum.Material.Fabric, CFrame.Angles(math.rad(-35), 0, 0))
	-- Soportes y barra
	for _, side in { -1, 1 } do
		P("Soporte", BLOCK, Vector3.new(0.5, 3.4, 0.5), Vector3.new(side * 1.5, 2.0, -1.7), steel, Enum.Material.Metal)
		P("Gancho", BLOCK, Vector3.new(0.5, 0.3, 0.9), Vector3.new(side * 1.5, 3.2, -1.3), dark, Enum.Material.Metal)
	end
	local bar = P("Barra", CYL, Vector3.new(7.6, 0.3, 0.3), Vector3.new(0, 3.4, -1.1), steel, Enum.Material.Metal)
	-- Discos: más grandes, más numerosos y de mejor material a más nivel
	for _, side in { -1, 1 } do
		for k = 1, stage.Count do
			local d = stage.Disc * (1 - (k - 1) * 0.12)
			local disc = P("Disco", CYL, Vector3.new(0.5, d, d), Vector3.new(side * (2.4 + (k - 1) * 0.58), 3.4, -1.1), stage.Color, stage.Material)
			if stage.Material == Enum.Material.Neon then
				disc.CastShadow = false
			end
		end
		P("Tope", CYL, Vector3.new(0.3, 0.6, 0.6), Vector3.new(side * (2.5 + stage.Count * 0.58), 3.4, -1.1), steel, Enum.Material.Metal)
	end

	-- Brillo y partículas
	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(accent, Color3.new(1, 1, 1))
	emitter.LightEmission = 0.9
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	emitter.Lifetime = NumberRange.new(0.8, 1.6)
	emitter.Speed = NumberRange.new(5, 10)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rate = 0
	emitter.Parent = bar
	plot.MachineBurst = emitter
	if stage.Glow then
		local light = Instance.new("PointLight")
		light.Color = accent
		light.Brightness = 1.2
		light.Range = 14
		light.Shadows = false
		light.Parent = bar
		local sparkle = Instance.new("ParticleEmitter")
		sparkle.Color = ColorSequence.new(accent)
		sparkle.LightEmission = 1
		sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) })
		sparkle.Lifetime = NumberRange.new(1, 2)
		sparkle.Speed = NumberRange.new(1, 3)
		sparkle.Rate = 5
		sparkle.SpreadAngle = Vector2.new(180, 180)
		sparkle.Parent = bar
	end

	-- Cartel sobre la máquina
	plot.MachineLabels = makeBillboard(bar, Vector3.new(0, 4.2, 0), 230, 80, 70, 2)
	plot.MachineLabels[1].Text = "Mi máquina"
	plot.MachineLabels[1].TextColor3 = Color3.fromRGB(255, 225, 90)
	plot.MachineLabels[2].Text = ("Nv. %d %s  -  fuerza x%s"):format(level, stage.Name, NumberFormat.format(Config.getPlotMachineMultiplier(level)))
end

-- Reconstruye placa y máquina solo cuando cambia algo (tamaño de la parcela / nivel) y refresca el cartel de la placa
updateMachine = function(plot, data)
	local level = data.PlotMachineLevel or 0
	local sizeKey = plot.Floor.Size.X .. "x" .. plot.Floor.Size.Z
	if plot.PlateKey ~= sizeKey then
		plot.PlateKey = sizeKey
		buildPlate(plot)
	end
	local machineKey = sizeKey .. ":" .. level
	if plot.MachineKey ~= machineKey then
		plot.MachineKey = machineKey
		buildMachine(plot, level)
	end
	updatePlateGui(plot, data)
end

local function clearMachine(plot)
	plot.PlateFolder:ClearAllChildren()
	plot.MachineFolder:ClearAllChildren()
	plot.PlateKey, plot.MachineKey, plot.PlateLabels, plot.PlatePad, plot.PlateRing, plot.PlateState = nil, nil, nil, nil, nil, nil
end

-- Mueve al personaje (PivotTo) al punto de aparición de su parcela. Devuelve true si había personaje con raíz.
local function pivotToPlot(player, plot, target: CFrame?): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not plot.SpawnTarget then
		return false
	end
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(target or plot.SpawnTarget)
	return true
end

-- Red de seguridad de la aparición: espera HumanoidRootPart y comprueba varias veces (el motor puede recolocar al
-- personaje en su SpawnLocation justo después de CharacterAdded); si no está junto al punto de su parcela, lo mueve.
-- Si aún no tiene parcela (no debería ocurrir: se asigna en PlayerAdded) no hace nada: assign() lo reintenta.
local function ensureAtPlot(player, character)
	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if not root then
			return
		end
		for _, delay in { 0, 0.1, 0.25, 0.5 } do
			task.wait(delay)
			local plot = plotOf[player]
			if not player.Parent or player.Character ~= character or not character.Parent or not plot then
				return
			end
			if not plot.SpawnTarget or (root.Position - plot.SpawnTarget.Position).Magnitude > 25 then
				pivotToPlot(player, plot)
			end
		end
	end)
end

local function refresh(player)
	local plot = plotOf[player]
	local data = DataService.get(player)
	if not plot or not data then
		return
	end

	-- Crecimiento
	local level = levelFor(data.Rebirths)
	setSize(plot, level)
	placeSign(plot)
	plot.Level = level

	-- Espacios estables: cada Uid conserva su pedestal mientras siga colocado
	local slots = IncomeService.getSlots(player, data)
	local placed = {}
	for _, uid in data.PlotItems do
		placed[uid] = true
	end
	local used = {}
	for uid, index in plot.SlotOf do
		if placed[uid] and index <= slots then
			used[index] = true
		else
			plot.SlotOf[uid] = nil
		end
	end
	for _, uid in data.PlotItems do
		if not plot.SlotOf[uid] then
			for index = 1, slots do
				if not used[index] then
					used[index] = true
					plot.SlotOf[uid] = index
					break
				end
			end
		end
	end

	updateMachine(plot, data)

	-- Reconstrucción de pedestales e ítems
	plot.Content:ClearAllChildren()
	local floor = plot.Floor
	local positions, spacing = pedestalLayout(floor.Size, slots)
	local width = math.max(3, spacing * 0.6)
	local itemAt = {}
	for uid, index in plot.SlotOf do
		itemAt[index] = data.Inventory[uid]
	end
	for index, pos in positions do
		local pedestalCf = floor.CFrame * CFrame.new(pos.X, floor.Size.Y / 2 + PEDESTAL_HEIGHT / 2, pos.Y)
		local pedestal = makePart("Pedestal" .. index, Vector3.new(width, PEDESTAL_HEIGHT, width), pedestalCf, PEDESTAL_COLOR, Enum.Material.Marble, plot.Content)
		local item = itemAt[index]
		local def = item and Config.ItemById[item.ItemId]
		if def then
			-- Marble teñido por rareza; desde Épico un aro de Neón en la base
			local rarity = Config.Rarities[def.Rarity]
			pedestal.Color = rarity.UiColor:Lerp(Color3.new(1, 1, 1), 0.8)
			if rarity.CinematicLevel >= 2 then
				local ring = makePart("Aro", Vector3.new(0.35, width + 0.6, width + 0.6), pedestalCf * CFrame.new(0, -PEDESTAL_HEIGHT / 2 + 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)), rarity.UiColor, Enum.Material.Neon, plot.Content)
				ring.Shape = Enum.PartType.Cylinder
				ring.CanCollide = false
				ring.CastShadow = false
			end
			buildItem(plot, def, pedestal.Position + floor.CFrame.UpVector * (PEDESTAL_HEIGHT / 2))
		else
			pedestal.Transparency = 0.35
		end
	end
end

-- ---------------------------------------------------------------------------
-- Registro / generación de parcelas
-- ---------------------------------------------------------------------------

local function registerPlot(model: Instance, generated: boolean)
	local floor = model:FindFirstChild("Floor")
	if not floor or not floor:IsA("BasePart") then
		warn("[PlotService] La parcela " .. model.Name .. " no tiene BasePart Floor")
		return
	end
	local content = Instance.new("Folder")
	content.Name = "Content"
	content.Parent = model

	-- Cartel de dueño grande: tablón de madera con texto en las dos caras (+ nombre grande visible de lejos)
	local sign = makePart("Sign", Vector3.new(13, 3.6, 0.5), floor.CFrame, WOOD_DARK, Enum.Material.WoodPlanks, model)
	local signPosts = {}
	for i = 1, 2 do
		signPosts[i] = makePart("SignPost", Vector3.new(0.8, 6.2, 0.8), floor.CFrame, WOOD, Enum.Material.WoodPlanks, model)
	end
	local boardLabels = {}
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local surface = Instance.new("SurfaceGui")
		surface.Face = face
		surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		surface.CanvasSize = Vector2.new(1300, 360)
		surface.LightInfluence = 0
		surface.Parent = sign
		local pair = {}
		for i = 1, 2 do
			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, -40, if i == 1 then 0.34 else 0.62, 0)
			label.Position = UDim2.new(0, 20, 0, if i == 1 then 0.03 * 360 else 0.36 * 360)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.FredokaOne
			label.TextScaled = true
			label.TextColor3 = if i == 1 then Color3.fromRGB(255, 235, 190) else Color3.new(1, 1, 1)
			local stroke = Instance.new("UIStroke")
			stroke.Thickness = 4
			stroke.Color = Color3.fromRGB(40, 28, 20)
			stroke.Parent = label
			label.Parent = surface
			pair[i] = label
		end
		table.insert(boardLabels, pair)
	end
	local nameLabel = makeBillboard(sign, Vector3.new(0, 4.2, 0), 380, 70, 260, 1)[1]

	-- Suelo de césped natural (parcelas generadas); los mapas propios conservan su material
	if generated then
		floor.Material = Enum.Material.Grass
	end
	local fence = Instance.new("Folder")
	fence.Name = "Fence"
	fence.Parent = model
	local plateFolder = Instance.new("Folder")
	plateFolder.Name = "Placa"
	plateFolder.Parent = model
	local machineFolder = Instance.new("Folder")
	machineFolder.Name = "Maquina"
	machineFolder.Parent = model
	local borders, posts = {}, {}
	for i = 1, 4 do
		local border = makePart("Borde", Vector3.new(1, 1, 1), floor.CFrame, BORDER_FREE_COLOR, Enum.Material.Neon, model)
		border.CanCollide = false
		border.CastShadow = false
		borders[i] = border
		local post = makePart("Poste", Vector3.new(1.6, 2.8, 1.6), floor.CFrame, Color3.new(1, 1, 1), Enum.Material.Marble, model)
		post.CanCollide = false
		post.CastShadow = false
		posts[i] = post
	end

	-- Punto fijo de la entrada (centro del borde frontal): las parcelas generadas crecen hacia atrás desde aquí
	local anchor = floor.CFrame * CFrame.new(0, 0, floor.Size.Z / 2)
	-- SpawnLocation propio de la parcela: desactivado hasta que tenga dueño (así nadie más aparece aquí)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "SpawnParcela"
	spawn.Size = Vector3.new(6, 0.4, 6)
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.AllowTeamChangeOnTouch = false
	spawn.Duration = 0
	spawn.Enabled = false
	spawn.TopSurface = Enum.SurfaceType.Smooth
	spawn.Parent = model

	local plot = {
		Model = model, Floor = floor, Content = content, Anchor = anchor, Spawn = spawn, Sign = sign, SignPosts = signPosts, BoardLabels = boardLabels,
		NameLabel = nameLabel, Borders = borders, Posts = posts, Fence = fence, GateCaps = {},
		PlateFolder = plateFolder, MachineFolder = machineFolder,
		BaseSize = Vector3.new(floor.Size.X, 0, floor.Size.Z), Generated = generated,
		Owner = nil, SlotOf = {}, Level = 0,
	}
	placeSpawn(plot)
	updateBorders(plot)
	placeSign(plot)
	setOwnerVisuals(plot)
	table.insert(plots, plot)
end

-- La Base: PerSide parcelas a cada lado del camino recto (eje X), enfrentadas. Las impares quedan en -Z y las pares en +Z;
-- todas iguales, con el frente (+Z local del suelo) mirando al camino y la entrada a RoadGap studs de su borde.
local function generatePlots(): Folder
	local P, W = Config.Plot, Config.World
	local folder = Instance.new("Folder")
	folder.Name = "Plots"

	WorldBuilder.buildBase(folder) -- terreno de césped, camino, aceras, farolas, setos y arco

	local entranceZ = W.RoadWidth / 2 + P.RoadGap -- |z| del borde frontal de cada parcela
	for i = 1, P.Count do
		local column = (i - 1) // 2
		local south = (i - 1) % 2 == 0 -- sur = -Z (frente hacia +Z); norte = +Z (frente hacia -Z)
		local x = (column + 0.5) * P.CellSize
		local center = Vector3.new(x, 0.2, (if south then -1 else 1) * (entranceZ + P.BaseSize / 2))
		local model = Instance.new("Model")
		model.Name = "Plot" .. i
		local cf = CFrame.new(center) * (if south then CFrame.new() else CFrame.Angles(0, math.pi, 0))
		makePart("Floor", Vector3.new(P.BaseSize, 0.4, P.BaseSize), cf, FLOOR_FREE_COLOR, Enum.Material.Marble, model)
		model.Parent = folder
	end
	folder.Parent = Workspace
	return folder
end

-- ---------------------------------------------------------------------------
-- Asignación
-- ---------------------------------------------------------------------------

-- Asigna una parcela libre, activa su SpawnLocation y la fija como RespawnLocation del jugador. Sin parcela libre
-- avisa y activa el spawn de respaldo (si existe) para que el jugador aparezca igualmente en el mapa.
local function assign(player)
	if plotOf[player] then
		return plotOf[player]
	end
	for _, plot in plots do
		if not plot.Owner then
			plot.Owner = player
			plot.SlotOf = {}
			plotOf[player] = plot
			plot.Spawn.Enabled = true
			player.RespawnLocation = plot.Spawn
			setOwnerVisuals(plot)
			if player.Character then
				ensureAtPlot(player, player.Character) -- el personaje ya existía: llevarlo a la parcela
			end
			return plot
		end
	end
	local fallback = fallbackSpawns[1]
	if fallback then
		fallback.Enabled = true
		player.RespawnLocation = fallback
	end
	notify(player, "No hay parcelas libres en este servidor", "Error")
	return nil
end

local function release(player)
	local plot = plotOf[player]
	if not plot then
		return
	end
	plotOf[player] = nil
	plot.Owner = nil
	plot.SlotOf = {}
	plot.Spawn.Enabled = false
	if player.RespawnLocation == plot.Spawn then
		player.RespawnLocation = nil
	end
	plot.Content:ClearAllChildren()
	clearMachine(plot)
	setOwnerVisuals(plot)
end

local function onTeleport(player)
	local now = os.clock()
	if lastTeleport[player] and now - lastTeleport[player] < Config.Plot.TeleportCooldown then
		return
	end
	lastTeleport[player] = now
	local plot = plotOf[player]
	local root = getRoot(player)
	if not plot or not root then
		notify(player, "No tienes parcela asignada", "Error")
		return
	end
	pivotToPlot(player, plot)
end

function PlotService.init()
	-- Spawns globales (del mapa generado o propios): se desactivan; solo valen como respaldo sin parcela libre
	for _, descendant in Workspace:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			descendant.Enabled = false
			table.insert(fallbackSpawns, descendant)
		end
	end

	local folder = Workspace:FindFirstChild("Plots")
	local generated = false
	if not folder then
		folder = generatePlots()
		generated = true
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Model") or child:IsA("Folder") then
			registerPlot(child, generated)
		end
	end
	if #plots == 0 then
		warn("[PlotService] No hay parcelas en Workspace.Plots")
	end

	-- Datos cargados o inventario/espacios cambiados: repintar la parcela (idempotente). La parcela ya está asignada
	-- desde PlayerAdded; assign() aquí solo cubre jugadores que llegaron antes de conectar los eventos.
	local function onReady(player)
		if not player.Parent then
			return
		end
		if assign(player) then
			refresh(player)
		end
	end
	DataService.PlayerLoaded:Connect(onReady)
	IncomeService.Changed:Connect(onReady)

	-- Cada aparición (inicial y tras morir): esperar HumanoidRootPart y llevar al jugador a su parcela
	local function onPlayerAdded(player)
		if not hooked[player] then
			hooked[player] = true
			player.CharacterAdded:Connect(function(character)
				ensureAtPlot(player, character)
			end)
		end
		assign(player) -- antes de que cargue el personaje (y sin esperar a los datos)
		if player.Character then
			ensureAtPlot(player, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)

	Players.PlayerRemoving:Connect(function(player)
		release(player)
		hooked[player] = nil
		lastTeleport[player] = nil
		lastPlate[player] = nil
	end)

	-- Color verde/rojo de la placa según las monedas del dueño (las monedas cambian cada segundo por los ingresos)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, plot in plots do
				local owner = plot.Owner
				local data = owner and DataService.get(owner)
				if data then
					updatePlateGui(plot, data)
				end
			end
		end
	end)
	teleportRemote.OnServerEvent:Connect(onTeleport)
end

return PlotService
