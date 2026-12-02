--!nonstrict
-- Clasificaciones globales con OrderedDataStore: Fuerza máxima total, Rebirths y Dinero/s.
-- Cada Config.Leaderboards.UpdateInterval segundos se escribe el valor de los jugadores conectados
-- (clave = UserId) y se lee el top y se pinta en tableros físicos (SurfaceGui).
--
-- Tableros: si existe Workspace.Leaderboards/<Id> (BasePart, Id de Config.Leaderboards.Boards) se usa esa parte;
-- si no, se generan junto a las parcelas: tres tableros en el extremo de la Base donde empieza el camino (x < 0),
-- mirando hacia +X (hacia el camino y las parcelas).

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local DataService = require(script.Parent.DataService)
local IncomeService = require(script.Parent.IncomeService)

local LeaderboardService = {}

local MAX_VALUE = 2 ^ 53 -- los OrderedDataStore guardan enteros
local CANVAS = Vector2.new(560, 360)

local stores = {} -- [boardId] = OrderedDataStore
local boards = {} -- [boardId] = { Rows = { { Rank, Name, Value } }, Title }
local nameCache = {} -- [userId] = nombre
local warned = false

local function warnOnce(message: string)
	if not warned then
		warned = true
		warn("[LeaderboardService] " .. message .. " (¿API de DataStore desactivada en Studio?)")
	end
end

-- Valor actual de un jugador para una clasificación
local function valueFor(boardId: string, player, data): number
	if boardId == "MaxStrength" then
		return data.MaxStrength
	elseif boardId == "Rebirths" then
		return data.Rebirths
	elseif boardId == "Income" then
		return IncomeService.getIncomePerSecond(player, data)
	end
	return 0
end

local function formatValue(boardId: string, value: number): string
	if boardId == "Income" then
		return NumberFormat.format(value) .. "/s"
	end
	return NumberFormat.format(value)
end

local function nameFor(userId: number): string
	local online = Players:GetPlayerByUserId(userId)
	if online then
		return online.DisplayName
	end
	if nameCache[userId] then
		return nameCache[userId]
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	nameCache[userId] = if ok then name else "Jugador " .. userId
	return nameCache[userId]
end

-- ---------------------------------------------------------------------------
-- Tableros físicos
-- ---------------------------------------------------------------------------

local function makePart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Crea las filas de un tablero dentro de su SurfaceGui (título + Size puestos)
local function buildGui(part: BasePart, boardDef): { TextLabel }
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Leaderboard"
	gui.Face = Enum.NormalId.Back -- +Z local: los tableros generados se giran para que +Z mire hacia +X (el camino)
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = CANVAS
	gui.LightInfluence = 0
	gui.Parent = part

	local background = Instance.new("Frame")
	background.Size = UDim2.fromScale(1, 1)
	background.BackgroundColor3 = Color3.fromRGB(20, 22, 30)
	background.Parent = gui

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 50)
	title.BackgroundColor3 = Color3.fromRGB(230, 170, 30)
	title.TextColor3 = Color3.fromRGB(25, 25, 30)
	title.Font = Enum.Font.FredokaOne
	title.TextSize = 32
	title.Text = "TOP " .. Config.Leaderboards.Size .. " · " .. boardDef.Title
	title.Parent = background

	local rows = {}
	local rowHeight = (CANVAS.Y - 50) / Config.Leaderboards.Size
	for rank = 1, Config.Leaderboards.Size do
		local row = Instance.new("TextLabel")
		row.Position = UDim2.fromOffset(0, 50 + (rank - 1) * rowHeight)
		row.Size = UDim2.new(1, 0, 0, rowHeight)
		row.BackgroundColor3 = if rank % 2 == 0 then Color3.fromRGB(32, 35, 46) else Color3.fromRGB(26, 28, 38)
		row.BorderSizePixel = 0
		row.TextColor3 = if rank == 1 then Color3.fromRGB(255, 215, 0) else Color3.fromRGB(235, 235, 240)
		row.Font = Enum.Font.FredokaOne
		row.TextSize = 22
		row.TextXAlignment = Enum.TextXAlignment.Left
		row.Text = ("  %d.  ---"):format(rank)
		row.Parent = background
		rows[rank] = row
	end
	return rows
end

local guiRows = {} -- [boardId] = { TextLabel }

local function buildBoards()
	local custom = Workspace:FindFirstChild("Leaderboards")
	local folder = custom
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Leaderboards"
		folder.Parent = Workspace
	end
	-- Orientación: +Z local = -X del mundo (giro de -90 grados en Y): miran hacia la plaza y las parcelas.
	-- Van en el césped a los lados del camino, entre la plaza y la primera zona.
	local facing = CFrame.Angles(0, math.rad(-90), 0)
	local boardX = Config.World.BaseLength - 8
	local boardZ = { -38, 38, 70, -70 }
	for index, def in Config.Leaderboards.Boards do
		local part = folder:FindFirstChild(def.Id)
		if not part and not custom then
			local z = boardZ[(index - 1) % #boardZ + 1]
			local legs = Vector3.new(1, 10, 1)
			makePart(def.Id .. "_LegL", legs, CFrame.new(boardX, 5, z - 12), Color3.fromRGB(60, 60, 65), folder)
			makePart(def.Id .. "_LegR", legs, CFrame.new(boardX, 5, z + 12), Color3.fromRGB(60, 60, 65), folder)
			part = makePart(def.Id, Vector3.new(28, 18, 1), CFrame.new(boardX, 18, z) * facing, Color3.fromRGB(15, 15, 20), folder)
		end
		if part and part:IsA("BasePart") then
			guiRows[def.Id] = buildGui(part, def)
		else
			warn("[LeaderboardService] No se encontró la parte del tablero " .. def.Id)
		end
	end
end

local function render(boardId: string, rows)
	local labels = guiRows[boardId]
	if not labels then
		return
	end
	for rank, label in labels do
		local row = rows[rank]
		label.Text = if row
			then ("  %d.  %s  -  %s"):format(rank, row.Name, formatValue(boardId, row.Value))
			else ("  %d.  ---"):format(rank)
	end
end

-- ---------------------------------------------------------------------------
-- Escritura / lectura
-- ---------------------------------------------------------------------------

local function writeAll()
	for _, def in Config.Leaderboards.Boards do
		local store = stores[def.Id]
		for _, player in Players:GetPlayers() do
			local data = DataService.get(player)
			if data then
				local value = math.floor(math.min(valueFor(def.Id, player, data), MAX_VALUE))
				if value > 0 then
					local ok, err = pcall(function()
						store:SetAsync(tostring(player.UserId), value)
					end)
					if not ok then
						warnOnce("Error escribiendo " .. def.Id .. ": " .. tostring(err))
					end
				end
			end
		end
	end
end

local function readAll()
	for _, def in Config.Leaderboards.Boards do
		local ok, result = pcall(function()
			return stores[def.Id]:GetSortedAsync(false, Config.Leaderboards.Size):GetCurrentPage()
		end)
		if ok then
			local rows = {}
			for _, entry in result do
				local userId = tonumber(entry.key)
				if userId then
					table.insert(rows, { Name = nameFor(userId), Value = entry.value })
				end
			end
			boards[def.Id] = rows
			render(def.Id, rows)
		else
			warnOnce("Error leyendo " .. def.Id .. ": " .. tostring(result))
		end
	end
end

function LeaderboardService.update()
	writeAll()
	readAll()
end

function LeaderboardService.init()
	for _, def in Config.Leaderboards.Boards do
		local ok, store = pcall(function()
			return DataStoreService:GetOrderedDataStore(def.StoreName)
		end)
		if ok then
			stores[def.Id] = store
		end
	end
	buildBoards()
	task.spawn(function()
		task.wait(10) -- deja que entren los primeros jugadores
		while true do
			LeaderboardService.update()
			task.wait(Config.Leaderboards.UpdateInterval)
		end
	end)
end

return LeaderboardService
