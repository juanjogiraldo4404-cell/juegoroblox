--!nonstrict
-- Parcelas visuales: asigna una parcela libre a cada jugador al entrar y la libera al salir.
-- Los pedestales visibles son los espacios (BaseSlots + SlotsPerRebirth x rebirths); cada objeto colocado
-- aparece sobre su pedestal como un modelo simple (forma/material/color por rareza, partículas y luz en Épico+,
-- cartel con nombre y "$X/s"). Cada Config.Plot.GrowthEvery rebirths la parcela crece (más área).
--
-- Contrato de un mapa propio: Workspace.Plots/<cualquier nombre> (Model o Folder) con una BasePart "Floor"
-- (el centro, la orientación y el tamaño X/Z de la parcela; el frente es +Z local, el cartel va atrás).
-- Si no existe Workspace.Plots se genera la zona "Base" junto al spawn de la Playa.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local IncomeService = require(script.Parent.IncomeService)
local WorldBuilder = require(script.Parent.WorldBuilder)

local PlotService = {}

local teleportRemote = Remotes.getEvent("TeleportToPlot")
local notifyRemote = Remotes.getEvent("Notify")

local FLOOR_FREE_COLOR = Color3.fromRGB(170, 175, 190)
local FLOOR_OWNED_COLOR = Color3.fromRGB(150, 205, 245)
local BORDER_FREE_COLOR = Color3.fromRGB(110, 115, 130)
local BORDER_OWNED_COLOR = Color3.fromRGB(70, 220, 255)
local PEDESTAL_COLOR = Color3.fromRGB(235, 235, 245)
local PEDESTAL_HEIGHT = 1.5
local MIN_SPACING = 5

local plots = {} -- lista de { Model, Floor, Content, Sign, Board, BaseSize, Generated, Owner, SlotOf, Level }
local plotOf = {} -- [Player] = plot
local lastTeleport = {} -- [Player] = os.clock()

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

-- Cartel BillboardGui con una o dos líneas de texto. Devuelve las etiquetas { top, bottom? }
local function makeBillboard(parent: BasePart, offset: Vector3, width: number, height: number, maxDistance: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "Info"
	gui.Size = UDim2.fromOffset(width, height)
	gui.StudsOffset = offset
	gui.MaxDistance = maxDistance
	gui.Parent = parent
	local labels = {}
	for i = 1, 2 do
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 0.5, 0)
		label.Position = UDim2.fromScale(0, (i - 1) * 0.5)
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

-- Bordes de neón y postes en las esquinas (siguen al tamaño de la suelo; crecen con los rebirths)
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
end

local function levelFor(rebirths: number): number
	return math.floor(rebirths / Config.Plot.GrowthEvery)
end

local function setSize(plot, level: number)
	local grow = Config.Plot.GrowthStep * level
	local floor = plot.Floor
	local x, z = plot.BaseSize.X + grow, plot.BaseSize.Z + grow
	if plot.Generated then
		x, z = math.min(x, Config.Plot.MaxSize), math.min(z, Config.Plot.MaxSize)
	end
	floor.Size = Vector3.new(x, floor.Size.Y, z)
	if plot.Borders then
		updateBorders(plot)
	end
end

local function placeSign(plot)
	local floor = plot.Floor
	local pos = floor.CFrame:PointToWorldSpace(Vector3.new(-floor.Size.X / 2 + 2, floor.Size.Y / 2 + 4, -floor.Size.Z / 2 + 2))
	plot.Sign.CFrame = CFrame.new(pos)
end

local function setOwnerVisuals(plot)
	local owner = plot.Owner
	plot.Model:SetAttribute("OwnerUserId", owner and owner.UserId or nil)
	plot.Floor.Color = if owner then FLOOR_OWNED_COLOR else FLOOR_FREE_COLOR
	if plot.Borders then
		updateBorders(plot)
	end
	plot.Board[1].Text = if owner then "Parcela de" else "Parcela"
	plot.Board[2].Text = if owner then owner.DisplayName else "libre"
end

-- Posiciones locales (x, z) de los pedestales: cuadrícula centrada, separación adaptada al espacio
local function pedestalLayout(floorSize: Vector3, slots: number): ({ Vector2 }, number)
	local width = floorSize.X - 6
	local depth = floorSize.Z - 14 -- 8 atrás (cartel) + 6 delante (entrada)
	local centerZ = (-floorSize.Z / 2 + 8 + floorSize.Z / 2 - 6) / 2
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

	local sign = makePart("Sign", Vector3.new(1, 8, 1), floor.CFrame, Color3.fromRGB(60, 60, 65), Enum.Material.Metal, model)
	sign.CanCollide = false
	local board = makeBillboard(sign, Vector3.new(0, 6, 0), 240, 80, 150)

	-- Suelo de material bonito + bordes de neón y postes (los crea registerPlot también para parcelas propias)
	if generated then
		floor.Material = Enum.Material.Marble
	end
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

	local plot = {
		Model = model, Floor = floor, Content = content, Sign = sign, Board = board, Borders = borders, Posts = posts,
		BaseSize = Vector3.new(floor.Size.X, 0, floor.Size.Z), Generated = generated,
		Owner = nil, SlotOf = {}, Level = 0,
	}
	updateBorders(plot)
	placeSign(plot)
	setOwnerVisuals(plot)
	table.insert(plots, plot)
end

-- Zona "Base": plataforma pegada a la Playa (lado -Z) con 2 filas de parcelas
local function generatePlots(): Folder
	local P = Config.Plot
	local folder = Instance.new("Folder")
	folder.Name = "Plots"
	local rows = math.ceil(P.Count / P.Columns)
	local playa = Config.World.ZoneWidth / 2
	local totalX, totalZ = P.Columns * P.CellSize, rows * P.CellSize
	local origin = Vector3.new(0, 0, -playa) -- esquina de la Base (x = inicio de la Playa)

	WorldBuilder.buildBase(origin, totalX, totalZ, folder) -- terreno de césped, senderos, farolas y setos
	local banner = makePart("BaseSignPole", Vector3.new(1, 10, 1), CFrame.new(origin + Vector3.new(totalX / 2, 5, 3)), Color3.fromRGB(235, 235, 245), Enum.Material.Marble, folder)
	banner.CanCollide = false
	local labels = makeBillboard(banner, Vector3.new(0, 7, 0), 320, 90, 200)
	labels[1].Text = "BASE"
	labels[2].Text = "Tus parcelas"

	for i = 1, P.Count do
		local col, row = (i - 1) % P.Columns, (i - 1) // P.Columns
		local center = origin + Vector3.new((col + 0.5) * P.CellSize, 0, -(row + 0.5) * P.CellSize)
		local model = Instance.new("Model")
		model.Name = "Plot" .. i
		makePart("Floor", Vector3.new(P.BaseSize, 0.4, P.BaseSize), CFrame.new(center + Vector3.new(0, 0.2, 0)), FLOOR_FREE_COLOR, Enum.Material.Marble, model)
		model.Parent = folder
	end
	folder.Parent = Workspace
	return folder
end

-- ---------------------------------------------------------------------------
-- Asignación
-- ---------------------------------------------------------------------------

local function assign(player)
	if plotOf[player] then
		return plotOf[player]
	end
	for _, plot in plots do
		if not plot.Owner then
			plot.Owner = player
			plot.SlotOf = {}
			plotOf[player] = plot
			setOwnerVisuals(plot)
			return plot
		end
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
	plot.Content:ClearAllChildren()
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
	local floor = plot.Floor
	local pos = floor.CFrame:PointToWorldSpace(Vector3.new(0, floor.Size.Y / 2 + 4, floor.Size.Z / 2 - 3))
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = CFrame.lookAt(pos, pos + floor.CFrame.LookVector)
end

function PlotService.init()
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

	local function onReady(player)
		if player.Parent and assign(player) then
			refresh(player)
		end
	end
	DataService.PlayerLoaded:Connect(onReady)
	IncomeService.Changed:Connect(onReady) -- inventario, parcela o espacios cambiaron (idempotente)
	Players.PlayerRemoving:Connect(function(player)
		release(player)
		lastTeleport[player] = nil
	end)
	teleportRemote.OnServerEvent:Connect(onTeleport)
end

return PlotService
