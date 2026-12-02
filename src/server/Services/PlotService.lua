--!nonstrict
-- Parcelas visuales: asigna una parcela libre a cada jugador al entrar y la libera al salir.
-- Los pedestales visibles son los espacios (BaseSlots + SlotsPerRebirth x rebirths); cada objeto colocado
-- aparece sobre su pedestal como un modelo simple (forma/material/color por rareza, partículas y luz en Épico+,
-- cartel con nombre y "$X/s"). Cada Config.Plot.GrowthEvery rebirths la parcela crece (más área).
--
-- Contrato de un mapa propio: Workspace.Plots/<cualquier nombre> (Model o Folder) con una BasePart "Floor"
-- (el centro, la orientación y el tamaño X/Z de la parcela; el frente/entrada es +Z local, el cartel va atrás).
-- Si no existe Workspace.Plots se genera la Base: 4 parcelas en fila, una al lado de otra, todas mirando hacia delante
-- (hacia el camino de los jefes). Al crecer, la entrada se queda fija y la parcela crece hacia atrás.
--
-- APARECER EN LA PARCELA (robusto, no depende del orden de eventos):
--   1. La parcela se asigna en PlayerAdded (sin esperar a la carga de datos).
--   2. Cada parcela tiene su SpawnLocation (Neutral, Duration 0): se activa al asignarla y se pone en
--      player.RespawnLocation, así el motor ya hace aparecer al jugador allí, también tras morir. Los SpawnLocation
--      globales se desactivan (solo se activa el de respaldo si no hay parcela libre).
--   3. Red de seguridad: en cada CharacterAdded (espera HumanoidRootPart) y al asignar la parcela con un personaje ya
--      existente se hace PivotTo a la parcela, comprobando y reintentando unos instantes por si el motor recoloca al
--      personaje después de CharacterAdded.
-- Junto a la entrada está la máquina personal (banco de pesas, fuerza; data.PlotMachineLevel) con su placa de mejora
-- (lógica en PlotUpgradePad, definición en PlotMachines). Pisar la placa (solo el dueño) sube un nivel pagando monedas.
-- Estar junto a la máquina hace entrenar solo (repeticiones, remote TrainRep validado aquí por distancia).
-- Las máquinas y placas se construyen al iniciar el servidor para TODAS las parcelas (con o sin dueño, nivel 0); el dueño solo
-- cambia el texto/estado y el nivel (refresh). Liberar una parcela la devuelve a nivel 0 sin borrar nada.
-- Estilo cartoon: todo SmoothPlastic, suelo de cada parcela de un color pastel propio y borde blanco.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ItemSkins = require(ReplicatedStorage.Shared.ItemSkins)
local DataService = require(script.Parent.DataService)
local IncomeService = require(script.Parent.IncomeService)
local WorldBuilder = require(script.Parent.WorldBuilder)
local PlotUpgradePad = require(script.Parent.PlotUpgradePad)
local PlotMachines = require(script.Parent.PlotMachines)
local TrainingService = require(script.Parent.TrainingService)
local Sfx = require(script.Parent.Parent.Sfx)

local PlotService = {}

local teleportRemote = Remotes.getEvent("TeleportToPlot")
local notifyRemote = Remotes.getEvent("Notify")
local cashRemote = Remotes.getEvent("CashCollected")

local SP = Enum.Material.SmoothPlastic
-- Estilo cartoon: cada parcela generada tiene su color pastel brillante (rosa, celeste, amarillo, lila) y borde blanco.
-- Libre = pastel claro; con dueño = el color pleno.
local PLOT_COLORS = {
	Color3.fromRGB(255, 160, 200), -- rosa
	Color3.fromRGB(120, 205, 255), -- celeste
	Color3.fromRGB(255, 232, 100), -- amarillo
	Color3.fromRGB(200, 160, 255), -- lila
}
local FREE_LIGHTEN = 0.35 -- cuánto se aclara el color de la parcela libre hacia el blanco
local WOOD = Color3.fromRGB(255, 196, 110) -- valla y poste del cartel: madera de dibujo animado (SmoothPlastic)
local WOOD_DARK = Color3.fromRGB(235, 140, 80)
local PATH_COLOR = Color3.fromRGB(255, 244, 200)
local SPAWN_LOCAL_X = 0 -- el SpawnLocation está dentro de la parcela, centrado tras la puerta (las placas quedan a los lados)
local SPAWN_FROM_FRONT = 7 -- studs hacia dentro desde el borde de la entrada
local FRONT_RESERVE = 12 -- studs libres delante (entrada, máquina personal y placa)
local ENTRANCE_HALF = 4 -- medio ancho de la puerta de la valla
local BORDER_COLOR = Color3.fromRGB(255, 255, 255) -- borde blanco
local CAP_FREE_COLOR = Color3.fromRGB(215, 220, 235)
local CAP_OWNED_COLOR = Color3.fromRGB(70, 230, 255)
local PEDESTAL_COLOR = Color3.fromRGB(255, 255, 255)
local PEDESTAL_HEIGHT = 1.5
local MIN_SPACING = 5
local WALL_HEIGHT = 4.5 -- muros de la parcela
local PAD_COLOR = Color3.fromRGB(90, 220, 110) -- botón de cobro de cada pedestal
local PAD_DEBOUNCE = 0.35

local plots = {} -- lista de { Model, Floor, Content, Sign, Board, BaseSize, Generated, Owner, SlotOf, Level }
local plotOf = {} -- [Player] = plot
local lastTeleport = {} -- [Player] = os.clock()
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

local makePart, makeBillboard = PlotUpgradePad.makePart, PlotUpgradePad.makeBillboard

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
	local color = if plot.Owner then CAP_OWNED_COLOR else CAP_FREE_COLOR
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
		border.Color = BORDER_COLOR
	end
	local corners = { { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } }
	for i, c in corners do
		plot.Posts[i].CFrame = floor.CFrame * CFrame.new(c[1] * sx / 2, top + 1.4, c[2] * sz / 2)
		plot.Posts[i].Color = if plot.Owner then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(228, 230, 242)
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
	-- Muro liso del color de la parcela con una franja de neón encima (pocas piezas grandes: más fluido que una valla).
	-- axis "x": de (a, c) a (b, c); "z": de (c, a) a (c, b)
	local wallColor = (plot.BaseColor or Color3.fromRGB(200, 200, 220)):Lerp(Color3.new(1, 1, 1), 0.25)
	local stripColor = (plot.BaseColor or Color3.fromRGB(120, 200, 255)):Lerp(Color3.new(0, 0, 0), 0.1)
	local function run(axis: string, a: number, b: number, c: number)
		local len = b - a + 0.9
		local mid = (a + b) / 2
		local size = if axis == "x" then Vector3.new(len, WALL_HEIGHT, 0.9) else Vector3.new(0.9, WALL_HEIGHT, len)
		local cf = if axis == "x" then at(mid, WALL_HEIGHT / 2, c) else at(c, WALL_HEIGHT / 2, mid)
		makePart("Muro", size, cf, wallColor, SP, fence)
		local stripSize = if axis == "x" then Vector3.new(len, 0.35, 1.05) else Vector3.new(1.05, 0.35, len)
		local strip = makePart("MuroNeon", stripSize, cf + floor.CFrame.UpVector * (WALL_HEIGHT / 2 + 0.17), stripColor, Enum.Material.Neon, fence)
		strip.CanCollide = false
		strip.CastShadow = false
	end
	run("x", -ix, ix, -iz) -- atrás
	run("z", -iz, iz, -ix) -- izquierda
	run("z", -iz, iz, ix) -- derecha
	run("x", -ix, -ENTRANCE_HALF, iz) -- frente, a cada lado de la puerta
	run("x", ENTRANCE_HALF, ix, iz)
	-- Pilares de la puerta con remate de neón
	for _, side in { -1, 1 } do
		local pillar = makePart("PilarPuerta", Vector3.new(1.6, WALL_HEIGHT + 1.5, 1.6), at(side * ENTRANCE_HALF, (WALL_HEIGHT + 1.5) / 2, iz), Color3.fromRGB(255, 255, 255), SP, fence)
		local cap = makePart("RematePuerta", Vector3.new(1.4, 1.4, 1.4), at(side * ENTRANCE_HALF, WALL_HEIGHT + 2.2, iz), color, Enum.Material.Neon, fence)
		cap.Shape = Enum.PartType.Ball
		cap.CanCollide = false
		cap.CastShadow = false
		table.insert(plot.GateCaps, cap)
	end
	-- Plaza de entrada: adoquín claro (0.1 de alto apoyado sobre el suelo, sin solaparse con él)
	local plaza = makePart("Camino", Vector3.new(ENTRANCE_HALF * 2, 0.1, FRONT_RESERVE), at(0, 0.05, sz / 2 - FRONT_RESERVE / 2), PATH_COLOR, SP, fence)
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
	if plot.BaseColor then
		plot.Floor.Color = if owner then plot.BaseColor else plot.BaseColor:Lerp(Color3.new(1, 1, 1), FREE_LIGHTEN)
	end
	if plot.Borders then
		updateBorders(plot)
	end
	local top, bottom = if owner then "Parcela de" else "Parcela", if owner then owner.DisplayName else "libre"
	for _, pair in plot.BoardLabels do
		pair[1].Text = top
		pair[2].Text = bottom
	end
	plot.NameLabel.Text = if owner then owner.DisplayName else "Parcela libre"
	if plot.IncomeLabel and not owner then
		plot.IncomeLabel.Text = ""
	end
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

-- Skin del objeto sobre un pedestal (position = centro de la cara superior del pedestal). Una Part invisible en el
-- centro lleva el cartel, las partículas y la luz; el modelito (shared/ItemSkins) va encima del pedestal.
local function buildItem(plot, def, position: Vector3)
	local rarity = Config.Rarities[def.Rarity]
	local visual = Config.PlotVisuals[def.Rarity]
	local size = visual.Size
	local base = plot.Floor.CFrame.Rotation + position + Vector3.new(0, 0.15, 0)
	local skin = ItemSkins.build(def.Id, size * 1.6, rarity.UiColor)
	skin:PivotTo(base * CFrame.Angles(0, math.rad(90), 0)) -- el frente de la skin (-X) mira al frente de la parcela
	skin.Parent = plot.Content

	local part = makePart(def.Name, Vector3.new(size, size, size), base + Vector3.new(0, size / 2 + 0.4, 0), rarity.Color, SP, plot.Content)
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part:SetAttribute("Rarity", def.Rarity)

	-- Cartel de 3 líneas: nombre, rareza y dinero por segundo
	local labels = makeBillboard(part, Vector3.new(0, size * 1.1 + 2.5, 0), 190, 72, 70, 3)
	labels[1].Text = def.Name
	labels[1].TextColor3 = Color3.new(1, 1, 1)
	labels[2].Text = rarity.DisplayName
	labels[2].TextColor3 = rarity.UiColor
	labels[3].Text = ("$%s/s"):format(NumberFormat.format(def.Income))
	labels[3].TextColor3 = Color3.fromRGB(120, 230, 140)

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
	end
end

-- Texto "$X" sobre el botón de cobro de cada pedestal (solo cambia si cambió la cifra)
local function updateCashLabels(plot, cash)
	if not plot.CashLabels or not cash then
		return
	end
	for uid, label in plot.CashLabels do
		local text = "$" .. NumberFormat.format(math.floor(cash[uid] or 0))
		if label.Text ~= text then
			label.Text = text
		end
	end
end

-- ---------------------------------------------------------------------------
-- Máquinas personales (fuerza y velocidad): PlotUpgradePad
-- ---------------------------------------------------------------------------

-- Construye/actualiza las máquinas y placas de una parcela. `data` = nil -> nivel 0 y cartel neutro (parcela sin dueño).
-- Cada pad va en su propio pcall (y PlotUpgradePad:update protege además cada pieza): un fallo avisa con warn y no rompe el resto.
local function updateMachines(plot, data)
	for _, pad in PlotMachines.List do
		local ok, err = pcall(pad.update, pad, plot, data)
		if not ok then
			warn(("[PlotService] Falló la construcción de la %s en %s: %s"):format(pad.Def.MachineName, plot.Model.Name, tostring(err)))
		end
	end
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

	if plot.IncomeLabel then
		plot.IncomeLabel.Text = ("💰 $%s/s"):format(NumberFormat.format(IncomeService.getIncomePerSecond(player, data)))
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

	updateMachines(plot, data)

	-- Reconstrucción de pedestales e ítems SOLO si cambió algo visible (tamaño, espacios u objeto de algún pedestal):
	-- el loot nuevo va al inventario, vender, amigos o pases llaman aquí y no deben recrear (y replicar) la parcela.
	local floor = plot.Floor
	local itemAt = {}
	for uid, index in plot.SlotOf do
		itemAt[index] = data.Inventory[uid]
	end
	local keyParts = { tostring(floor.Size), tostring(floor.CFrame.Position), tostring(slots) }
	for index = 1, slots do
		local item = itemAt[index]
		keyParts[#keyParts + 1] = if item then item.ItemId .. ":" .. item.Rarity else "-"
	end
	local contentKey = table.concat(keyParts, "|")
	if plot.ContentKey == contentKey and #plot.Content:GetChildren() > 0 then
		return
	end
	plot.ContentKey = contentKey
	plot.Content:ClearAllChildren()
	plot.CashLabels = {}
	local uidAt = {}
	for uid, index in plot.SlotOf do
		uidAt[index] = uid
	end
	local positions, spacing = pedestalLayout(floor.Size, slots)
	local width = math.max(3, spacing * 0.6)
	local padDepth = math.clamp(spacing - width - 0.4, 1, 2.2)
	for index, pos in positions do
		-- Pedestal: plataforma oscura + podio teñido de la rareza con borde de neón
		local baseCf = floor.CFrame * CFrame.new(pos.X, floor.Size.Y / 2 + 0.25, pos.Y)
		makePart("PedestalBase", Vector3.new(width + 0.6, 0.5, width + 0.6), baseCf, Color3.fromRGB(60, 62, 78), SP, plot.Content).CastShadow = false
		local pedestalCf = floor.CFrame * CFrame.new(pos.X, floor.Size.Y / 2 + 0.5 + PEDESTAL_HEIGHT / 2, pos.Y)
		local pedestal = makePart("Pedestal" .. index, Vector3.new(width, PEDESTAL_HEIGHT, width), pedestalCf, PEDESTAL_COLOR, SP, plot.Content)
		local item = itemAt[index]
		local def = item and Config.ItemById[item.ItemId]
		if def then
			local rarity = Config.Rarities[def.Rarity]
			pedestal.Color = rarity.UiColor:Lerp(Color3.new(1, 1, 1), 0.55)
			local edge = makePart("BordeNeon", Vector3.new(width + 0.15, 0.25, width + 0.15), pedestalCf * CFrame.new(0, PEDESTAL_HEIGHT / 2 - 0.1, 0), rarity.UiColor, Enum.Material.Neon, plot.Content)
			edge.CanCollide = false
			edge.CastShadow = false
			buildItem(plot, def, pedestal.Position + floor.CFrame.UpVector * (PEDESTAL_HEIGHT / 2))
			-- Botón de cobro delante del pedestal (hacia la entrada): el dinero se acumula y se recoge pisándolo
			local uid = uidAt[index]
			if uid then
				local padCf = floor.CFrame * CFrame.new(pos.X, floor.Size.Y / 2 + 0.2, pos.Y + width / 2 + 0.3 + padDepth / 2)
				local pad = makePart("BotonCobro", Vector3.new(width * 0.85, 0.4, padDepth), padCf, PAD_COLOR, Enum.Material.Neon, plot.Content)
				pad.CanCollide = false
				pad.CastShadow = false
				pad.CanTouch = true
				local cashLabel = makeBillboard(pad, Vector3.new(0, 2.2, 0), 150, 34, 70, 1)[1]
				cashLabel.TextColor3 = Color3.fromRGB(120, 255, 140)
				cashLabel.Text = "$0"
				plot.CashLabels[uid] = cashLabel
				local lastTouch = 0
				pad.Touched:Connect(function(hit)
					local owner = plot.Owner
					if not owner or os.clock() - lastTouch < PAD_DEBOUNCE then
						return
					end
					local character = owner.Character
					if not character or not hit:IsDescendantOf(character) then
						return
					end
					lastTouch = os.clock()
					local amount = IncomeService.collect(owner, uid)
					if amount > 0 then
						cashRemote:FireClient(owner, { Amount = amount, Position = pad.Position })
						cashLabel.Text = "$0"
					end
				end)
			end
		else
			pedestal.Transparency = 0.35
		end
	end
	updateCashLabels(plot, data.PlotCash)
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
	local sign = makePart("Sign", Vector3.new(13, 3.6, 0.5), floor.CFrame, WOOD_DARK, SP, model)
	local signPosts = {}
	for i = 1, 2 do
		signPosts[i] = makePart("SignPost", Vector3.new(0.8, 6.2, 0.8), floor.CFrame, WOOD, SP, model)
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
	-- Nombre del dueño y, debajo, el dinero por segundo de la parcela (se ve de lejos, como en los simuladores)
	local signLabels = makeBillboard(sign, Vector3.new(0, 5.4, 0), 380, 120, 260, 2)
	local nameLabel, incomeLabel = signLabels[1], signLabels[2]
	incomeLabel.TextColor3 = Color3.fromRGB(255, 220, 70)
	incomeLabel.Text = ""

	-- Suelo de césped natural (parcelas generadas); los mapas propios conservan su material
	local baseColor = nil
	if generated then
		floor.Material = SP
		baseColor = floor.Color -- color propio de la parcela (ver generatePlots)
	end
	local fence = Instance.new("Folder")
	fence.Name = "Fence"
	fence.Parent = model
	local borders, posts = {}, {}
	for i = 1, 4 do
		local border = makePart("Borde", Vector3.new(1, 1, 1), floor.CFrame, BORDER_COLOR, SP, model)
		border.CanCollide = false
		border.CastShadow = false
		borders[i] = border
		local post = makePart("Poste", Vector3.new(1.6, 2.8, 1.6), floor.CFrame, Color3.new(1, 1, 1), SP, model)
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
		NameLabel = nameLabel, IncomeLabel = incomeLabel, Borders = borders, Posts = posts, Fence = fence, GateCaps = {},
		BaseSize = Vector3.new(floor.Size.X, 0, floor.Size.Z), Generated = generated,
		Owner = nil, SlotOf = {}, Level = 0, BaseColor = baseColor,
	}
	for _, pad in PlotMachines.List do
		pad:attach(plot, model) -- carpetas de la placa y la máquina (plot.Pads)
	end
	placeSpawn(plot)
	updateBorders(plot)
	placeSign(plot)
	setOwnerVisuals(plot)
	table.insert(plots, plot)
	-- Las máquinas y placas se construyen YA, para todas las parcelas, con o sin dueño (nivel 0). Antes solo se creaban en
	-- refresh(), es decir, tras cargar los datos de un dueño y se borraban al liberar.
	updateMachines(plot, nil)
end

-- La Base: Count parcelas EN FILA a lo ancho (eje Z), todas iguales y mirando hacia delante (+X, hacia el camino de los
-- jefes). El frente (+Z local del suelo) queda en x = Config.Plot.FrontX y la parcela se extiende hacia atrás (-X).
local function generatePlots(): Folder
	local P = Config.Plot
	local folder = Instance.new("Folder")
	folder.Name = "Plots"

	WorldBuilder.buildBase(folder) -- césped, plaza, camino, farolas y arco

	-- Girar 90° en Y lleva el +Z local (frente) a +X del mundo
	local facing = CFrame.Angles(0, math.pi / 2, 0)
	for i = 1, P.Count do
		local z = (i - (P.Count + 1) / 2) * P.CellSize
		local center = Vector3.new(P.FrontX - P.BaseSize / 2, 0.2, z)
		local model = Instance.new("Model")
		model.Name = "Plot" .. i
		makePart("Floor", Vector3.new(P.BaseSize, 0.4, P.BaseSize), CFrame.new(center) * facing, PLOT_COLORS[(i - 1) % #PLOT_COLORS + 1], SP, model)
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
			updateMachines(plot, DataService.get(player)) -- cartel de las placas: "Cargando..." hasta tener datos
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
	plot.ContentKey = nil
	setOwnerVisuals(plot)
	updateMachines(plot, nil) -- la máquina NO se borra: vuelve a nivel 0 y a cartel neutro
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
		if (child:IsA("Model") or child:IsA("Folder")) and child.Name ~= "BaseDecor" then -- BaseDecor: decoración de la Base, no es una parcela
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

	-- Repeticiones en la máquina de la parcela: solo el dueño, junto a SU máquina y al ritmo de Config.Training.RepSeconds
	local lastRep = {}
	Remotes.getEvent("TrainRep").OnServerEvent:Connect(function(player)
		local now = os.clock()
		local T = Config.Training
		if lastRep[player] and now - lastRep[player] < T.RepSeconds * 0.8 then
			return
		end
		local plot = plotOf[player]
		local root = getRoot(player)
		local machinePos = plot and PlotMachines.Strength:machinePosition(plot)
		if not root or not machinePos or (root.Position - machinePos).Magnitude > T.RepRange + 4 then
			return
		end
		lastRep[player] = now
		TrainingService.trainRep(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastRep[player] = nil
	end)
	IncomeService.Changed:Connect(onReady)
	IncomeService.CashChanged:Connect(function(player, cash)
		local plot = plotOf[player]
		if plot then
			updateCashLabels(plot, cash)
		end
	end)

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
		for _, pad in PlotMachines.List do
			pad:forget(player)
		end
	end)

	-- Color verde/rojo de las placas según las monedas del dueño (las monedas cambian cada segundo por los ingresos)
	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, plot in plots do
				local owner = plot.Owner
				local data = owner and DataService.get(owner)
				if data then
					for _, pad in PlotMachines.List do
						pad:updateGui(plot, data)
					end
				end
			end
		end
	end)
	teleportRemote.OnServerEvent:Connect(onTeleport)
end

return PlotService
