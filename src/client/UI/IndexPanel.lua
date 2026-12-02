--!nonstrict
-- Panel "Índice": colección de todos los objetos por zona (una pestaña por zona). Los encontrados se ven en 3D con su
-- nombre; los que faltan salen como "???" en sombra. Completar una zona (sin contar los Secretos) da +10% de dinero/s.
-- Los datos llegan en InventoryChanged.Discovered (el servidor los marca al ganar u obtener un objeto por intercambio).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local ItemIcon = require(script.Parent.ItemIcon)
local PanelKit = require(script.Parent.PanelKit)
local SideBar = require(script.Parent.SideBar)
local Theme = require(script.Parent.Theme)

local IndexPanel = {}

local discovered = {}
local selectedZone = Config.Zones[1].Id
local panel, grid, header, sideButton
local seenCount = nil -- nº de objetos encontrados la última vez que se abrió el panel (para el globo de "nuevo")

local function countDiscovered(): number
	local n = 0
	for _ in discovered do
		n += 1
	end
	return n
end

local function makeCell(item, order: number)
	local rarity = Config.Rarities[item.Rarity]
	local found = discovered[item.Id] == true
	local cell = Instance.new("Frame")
	cell.LayoutOrder = order
	cell.BackgroundColor3 = if found then Color3.fromRGB(44, 46, 60) else Color3.fromRGB(28, 28, 36)
	cell.Parent = grid
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = cell
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2.5
	stroke.Color = if found then rarity.UiColor else Color3.fromRGB(70, 70, 80)
	stroke.Parent = cell

	if found then
		local icon = ItemIcon.new(item.Id, UDim2.new(1, -10, 1, -40))
		icon.Position = UDim2.fromOffset(5, 4)
		icon.Parent = cell
	else
		local mystery = Instance.new("TextLabel")
		mystery.BackgroundTransparency = 1
		mystery.Position = UDim2.fromOffset(5, 4)
		mystery.Size = UDim2.new(1, -10, 1, -40)
		mystery.Font = Enum.Font.FredokaOne
		mystery.TextScaled = true
		mystery.TextColor3 = Color3.fromRGB(90, 90, 105)
		mystery.Text = "?"
		mystery.Parent = cell
	end

	local name = Instance.new("TextLabel")
	name.BackgroundTransparency = 1
	name.AnchorPoint = Vector2.new(0, 1)
	name.Position = UDim2.new(0, 4, 1, -16)
	name.Size = UDim2.new(1, -8, 0, 20)
	name.Font = Enum.Font.GothamBold
	name.TextScaled = true
	name.TextColor3 = if found then Color3.new(1, 1, 1) else Color3.fromRGB(120, 120, 130)
	name.Text = if found then item.Name else "???"
	name.Parent = cell
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 14
	limit.Parent = name

	local rarityLabel = Instance.new("TextLabel")
	rarityLabel.BackgroundTransparency = 1
	rarityLabel.AnchorPoint = Vector2.new(0, 1)
	rarityLabel.Position = UDim2.new(0, 4, 1, -2)
	rarityLabel.Size = UDim2.new(1, -8, 0, 14)
	rarityLabel.Font = Enum.Font.GothamBold
	rarityLabel.TextSize = 12
	rarityLabel.TextColor3 = rarity.UiColor
	rarityLabel.Text = rarity.DisplayName
	rarityLabel.Parent = cell
end

local function rebuild()
	if not panel or not panel.Visible then
		return
	end
	for _, child in grid:GetChildren() do
		if not child:IsA("UIGridLayout") then
			child:Destroy()
		end
	end
	local order = 0
	for _, rarityId in Config.Rarities.Order do
		for _, item in Config.ItemsByZoneRarity[selectedZone][rarityId] do
			order += 1
			makeCell(item, order)
		end
	end
	local needed = Config.indexItemsOf(selectedZone)
	local have = 0
	for _, item in needed do
		if discovered[item.Id] then
			have += 1
		end
	end
	local complete = have == #needed
	local bonus = math.floor((Config.getIndexMultiplier(discovered) - 1) * 100 + 0.5)
	header.Text = ("%s %s: %d / %d  ·  Bonus total del Índice: +%d%% 💰"):format(
		if complete then "✅" else "📖", Config.ZoneById[selectedZone].Name, have, #needed, bonus)
	header.TextColor3 = if complete then Color3.fromRGB(120, 235, 140) else Color3.new(1, 1, 1)
end

local function updateBadge()
	if not sideButton then
		return
	end
	local n = countDiscovered()
	if seenCount == nil then
		seenCount = n -- al entrar no se marca nada como nuevo
	end
	local new = n - seenCount
	sideButton.setBadge(if new > 0 then new else nil)
end

function IndexPanel.init(gui: ScreenGui)
	sideButton = SideBar.add({ Name = "Index", Icon = "📖", Label = "Índice", Palette = Theme.Palette.Teal, Order = 8 })
	local created = PanelKit.createPanel(gui, "IndexPanel", "Índice", 600, 560, Theme.Palette.Teal)
	panel = created.Frame

	local names = {}
	local idByName = {}
	for _, zone in Config.Zones do
		table.insert(names, zone.Name)
		idByName[zone.Name] = zone.Id
	end
	local tabs = PanelKit.createTabs(panel, names, function(name)
		selectedZone = idByName[name] or selectedZone
		rebuild()
	end)

	header = Instance.new("TextLabel")
	header.BackgroundTransparency = 1
	header.Size = UDim2.new(1, 0, 0, 26)
	header.Font = Enum.Font.FredokaOne
	header.TextSize = 18
	header.TextColor3 = Color3.new(1, 1, 1)
	header.Parent = created.Body

	local hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.Position = UDim2.fromOffset(0, 26)
	hint.Size = UDim2.new(1, 0, 0, 18)
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 13
	hint.TextColor3 = Color3.fromRGB(190, 190, 205)
	hint.Text = ("Completa los objetos de una zona (sin contar los Secretos) para ganar +%d%% de dinero para siempre"):format(math.floor(Config.Index.BonusPerZone * 100 + 0.5))
	hint.Parent = created.Body

	grid = Instance.new("ScrollingFrame")
	grid.Position = UDim2.fromOffset(0, 50)
	grid.Size = UDim2.new(1, 0, 1, -50)
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 6
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.Parent = created.Body
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(128, 128)
	layout.CellPadding = UDim2.fromOffset(8, 8)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	sideButton.Button.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			seenCount = countDiscovered()
			updateBadge()
			tabs.select(Config.ZoneById[selectedZone].Name)
		end
	end)

	Remotes.getEvent("InventoryChanged").OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and type(payload.Discovered) == "table" then
			discovered = payload.Discovered
			updateBadge()
			rebuild()
		end
	end)
end

return IndexPanel
