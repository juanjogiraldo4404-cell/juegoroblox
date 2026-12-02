--!nonstrict
-- Guía para jugadores nuevos (típica de los simuladores): un rayo de luz desde el personaje hasta el siguiente objetivo
-- y una flecha que rebota encima, con un texto corto. Solo para empezar; desaparece cuando ya no hace falta:
--   1. Máquina de fuerza a nivel 0 y monedas para mejorarla -> la placa de fuerza de TU parcela.
--   2. Loot en el inventario y huecos libres en la parcela -> el cartel de tu parcela ("abre el inventario").
--   3. Primer jefe (Config.DefaultZoneId) aún no derrotado -> la arena de ese jefe.
-- Si estás a menos de HIDE_DISTANCE del objetivo, solo se ve la flecha (sin rayo).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local Guide = {}

local player = Players.LocalPlayer
local HIDE_DISTANCE = 14
local COLOR = Color3.fromRGB(255, 225, 70)

local coins = 0
local defeated = {}
local canPlace = false -- hay objetos en el almacén y huecos libres en la parcela
local current = nil -- { Part, Text }
local beam, a0, a1, marker, markerLabel = nil, nil, nil, nil, nil

local function myPlot(): Instance?
	local plots = Workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			return plot
		end
	end
	return nil
end

local function pickTarget()
	local plot = myPlot()
	if plot then
		local level = plot:GetAttribute("NivelStrength")
		if level == 0 and Config.getPlotMachineCost and coins >= Config.getPlotMachineCost(0) then
			local folder = plot:FindFirstChild("Placa")
			local zone = folder and folder:FindFirstChild("PlacaZona")
			if zone then
				return zone, "¡Pisa la placa para mejorar tu máquina!"
			end
		end
	end
	if plot and canPlace then
		local sign = plot:FindFirstChild("Sign")
		if sign then
			return sign, "¡Abre 🎒 Inventario y coloca tu loot!"
		end
	end
	if not defeated[Config.DefaultZoneId] then
		local zones = Workspace:FindFirstChild("Zones")
		local zone = zones and zones:FindFirstChild(Config.DefaultZoneId)
		local spawn = zone and zone:FindFirstChild("BossSpawn")
		if spawn then
			return spawn, "¡Derrota a tu primer jefe!"
		end
	end
	return nil, nil
end

local function ensureObjects()
	if beam then
		return
	end
	a1 = Instance.new("Attachment")
	a1.Name = "GuiaDestino"
	beam = Instance.new("Beam")
	beam.Name = "GuiaRayo"
	beam.Color = ColorSequence.new(COLOR)
	beam.LightEmission = 1
	beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 0.6) })
	beam.Width0, beam.Width1 = 0.6, 0.6
	beam.FaceCamera = true
	beam.Segments = 1

	marker = Instance.new("BillboardGui")
	marker.Name = "GuiaFlecha"
	marker.Size = UDim2.fromOffset(260, 110)
	marker.AlwaysOnTop = true
	marker.LightInfluence = 0
	local arrow = Instance.new("TextLabel")
	arrow.Name = "Flecha"
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.new(1, 0, 0.55, 0)
	arrow.Position = UDim2.fromScale(0, 0.45)
	arrow.Font = Enum.Font.FredokaOne
	arrow.Text = "⬇"
	arrow.TextScaled = true
	arrow.TextColor3 = COLOR
	arrow.TextStrokeTransparency = 0
	arrow.Parent = marker
	markerLabel = Instance.new("TextLabel")
	markerLabel.BackgroundTransparency = 1
	markerLabel.Size = UDim2.new(1, 0, 0.45, 0)
	markerLabel.Font = Enum.Font.FredokaOne
	markerLabel.TextScaled = true
	markerLabel.TextColor3 = Color3.new(1, 1, 1)
	markerLabel.TextStrokeTransparency = 0
	markerLabel.Parent = marker
end

local function hide()
	current = nil
	if beam then
		beam.Parent = nil
		marker.Parent = nil
		a1.Parent = nil
	end
end

local function refresh()
	local part, text = pickTarget()
	if not part then
		hide()
		return
	end
	ensureObjects()
	if not current or current.Part ~= part then
		current = { Part = part, Text = text, Height = if part.Name == "BossSpawn" then 18 elseif part.Name == "Sign" then 12 else 6 }
		a1.Parent = part
		a1.Position = Vector3.zero
		marker.Adornee = part
		marker.StudsOffset = Vector3.new(0, current.Height, 0)
		marker.Parent = player:WaitForChild("PlayerGui")
	end
	markerLabel.Text = text
end

function Guide.init()
	Remotes.getEvent("StatsChanged").OnClientEvent:Connect(function(stats)
		if type(stats) == "table" and type(stats.Coins) == "number" then
			coins = stats.Coins
		end
	end)
	Remotes.getEvent("InventoryChanged").OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" or type(payload.Inventory) ~= "table" or type(payload.PlotItems) ~= "table" then
			return
		end
		local total = 0
		for _ in payload.Inventory do
			total += 1
		end
		local placed = #payload.PlotItems
		canPlace = total > placed and placed < (payload.Slots or 0)
	end)
	Remotes.getEvent("RebirthStateChanged").OnClientEvent:Connect(function(state)
		if type(state) == "table" and type(state.BossesDefeated) == "table" then
			defeated = state.BossesDefeated
		end
	end)

	-- Reevaluar el objetivo cada medio segundo (barato) y animar la flecha cada frame
	task.spawn(function()
		while true do
			local ok, err = pcall(refresh)
			if not ok then
				warn("[Guide] " .. tostring(err))
			end
			task.wait(0.5)
		end
	end)
	RunService.RenderStepped:Connect(function()
		if not current or not beam then
			return
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not current.Part.Parent then
			beam.Parent = nil
			return
		end
		if not a0 or a0.Parent ~= root then
			a0 = Instance.new("Attachment")
			a0.Name = "GuiaOrigen"
			a0.Parent = root
		end
		beam.Attachment0, beam.Attachment1 = a0, a1
		local far = (root.Position - current.Part.Position).Magnitude > HIDE_DISTANCE
		beam.Parent = if far then root else nil
		marker.StudsOffset = Vector3.new(0, current.Height + math.abs(math.sin(os.clock() * 4)) * 1.5, 0)
	end)
end

return Guide
