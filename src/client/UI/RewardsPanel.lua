--!nonstrict
-- Panel "Recompensas": pestañas Diaria (racha de 7 días), Tiempo (por sesión), Misiones (3 al día) y Códigos.
-- El servidor valida y entrega todo; aquí solo se muestra el estado y se piden los cobros.
-- Cada pestaña tiene build() (al cambiar el estado) y tick() (actualiza contadores sin recrear botones).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local PanelKit = require(script.Parent.PanelKit)

local RewardsPanel = {}

local ROW_COLOR = Color3.fromRGB(40, 40, 48)
local GREEN_TEXT = Color3.fromRGB(120, 230, 140)

local panel, content, tabs, openButton
local currentTab = "Diaria"

-- Estados recibidos del servidor (con el momento de recepción para contar localmente)
local daily = nil -- { Streak, NextDay, CanClaim, SecondsUntil, Days, receivedAt }
local playtime = nil -- { Elapsed, Rewards, receivedAt }
local missions = nil -- { SecondsUntilReset, List, receivedAt }

local refs = {} -- referencias de la pestaña actual para tick()

local function sinceDaily(): number
	return daily and (os.clock() - daily.receivedAt) or 0
end

local function dailyLeft(): number
	return daily and math.max(0, daily.SecondsUntil - sinceDaily()) or 0
end

local function elapsedPlaytime(): number
	return playtime and (playtime.Elapsed + os.clock() - playtime.receivedAt) or 0
end

local function missionsLeft(): number
	return missions and math.max(0, missions.SecondsUntilReset - (os.clock() - missions.receivedAt)) or 0
end

local function makeRow(order: number, height: number, color: Color3?): Frame
	local row = Instance.new("Frame")
	row.LayoutOrder = order
	row.Size = UDim2.new(1, -8, 0, height)
	row.BackgroundColor3 = color or ROW_COLOR
	row.Parent = content
	Instance.new("UICorner").Parent = row
	return row
end

-- ¿Hay algo para cobrar? (para el aviso del botón)
local function hasPending(): boolean
	if daily and (daily.CanClaim or dailyLeft() <= 0) then
		return true
	end
	if playtime then
		for _, reward in playtime.Rewards do
			if not reward.Claimed and elapsedPlaytime() >= reward.Minutes * 60 then
				return true
			end
		end
	end
	if missions then
		for _, mission in missions.List do
			if not mission.Claimed and mission.Progress >= mission.Target then
				return true
			end
		end
	end
	return false
end

-- ---------------------------------------------------------------------------
-- Pestañas
-- ---------------------------------------------------------------------------

local function buildDaily()
	if not daily then
		return
	end
	for _, day in daily.Days do
		local isNext = day.Day == daily.NextDay
		local cycleDone = daily.Streak >= #daily.Days and daily.CanClaim -- empieza un ciclo nuevo
		local claimed = not cycleDone and day.Day <= daily.Streak
		local row = makeRow(day.Day, 44, if isNext then Color3.fromRGB(70, 58, 25) else ROW_COLOR)
		PanelKit.makeLabel(row, "Día " .. day.Day, UDim2.fromOffset(70, 44), UDim2.fromOffset(12, 0), if isNext then PanelKit.GOLD else nil, 18)
		PanelKit.makeLabel(row, day.Text, UDim2.new(1, -150, 1, 0), UDim2.fromOffset(86, 0), if claimed then PanelKit.TEXT_DIM else nil, 15)
		if claimed then
			PanelKit.makeLabel(row, "✔", UDim2.fromOffset(30, 44), UDim2.new(1, -36, 0, 0), GREEN_TEXT, 22)
		end
	end
	local button = PanelKit.makeButton(content, "", PanelKit.GREEN, UDim2.new(1, -8, 0, 44))
	button.LayoutOrder = 100
	button.TextSize = 20
	refs.dailyButton = button
	button.Activated:Connect(function()
		if dailyLeft() <= 0 then
			Remotes.getEvent("ClaimDaily"):FireServer()
		end
	end)
	PanelKit.makeLabel(content, ("La racha se pierde si pasan más de %d h sin cobrar."):format(Config.Retention.DailyResetAfterHours), UDim2.new(1, -8, 0, 22), nil, PanelKit.TEXT_DIM, 14).LayoutOrder = 101
end

local function tickDaily()
	local button = refs.dailyButton
	if not button or not daily then
		return
	end
	local left = dailyLeft()
	PanelKit.setEnabled(button, left <= 0)
	button.Text = if left <= 0 then ("COBRAR DÍA %d"):format(daily.NextDay) else "Próxima en " .. PanelKit.formatTime(left)
end

local function buildPlaytime()
	if not playtime then
		return
	end
	refs.timeRows = {}
	refs.timeTotal = PanelKit.makeLabel(content, "", UDim2.new(1, -8, 0, 22), nil, PanelKit.GOLD, 16)
	refs.timeTotal.LayoutOrder = 0
	for index, reward in playtime.Rewards do
		local row = makeRow(index, 56)
		PanelKit.makeLabel(row, reward.Minutes .. " min", UDim2.fromOffset(70, 56), UDim2.fromOffset(12, 0), nil, 18)
		PanelKit.makeLabel(row, reward.Text, UDim2.new(1, -250, 1, 0), UDim2.fromOffset(86, 0), nil, 15)
		local button = PanelKit.makeButton(row, "", PanelKit.GREEN, UDim2.fromOffset(130, 34), UDim2.new(1, -142, 0.5, -17))
		button.Activated:Connect(function()
			if not reward.Claimed and elapsedPlaytime() >= reward.Minutes * 60 then
				Remotes.getEvent("ClaimPlaytime"):FireServer(reward.Minutes)
			end
		end)
		refs.timeRows[index] = { Button = button, Reward = reward }
	end
	PanelKit.makeLabel(content, "El tiempo cuenta desde que entras al juego y se reinicia en cada sesión.", UDim2.new(1, -8, 0, 22), nil, PanelKit.TEXT_DIM, 14).LayoutOrder = 100
end

local function tickPlaytime()
	if not refs.timeRows or not playtime then
		return
	end
	local elapsed = elapsedPlaytime()
	if refs.timeTotal then
		refs.timeTotal.Text = "Tiempo jugado: " .. PanelKit.formatTime(elapsed)
	end
	for _, entry in refs.timeRows do
		local reward = entry.Reward
		local ready = elapsed >= reward.Minutes * 60
		if reward.Claimed then
			entry.Button.Text = "Reclamada ✔"
			PanelKit.setEnabled(entry.Button, false)
		elseif ready then
			entry.Button.Text = "Reclamar"
			PanelKit.setEnabled(entry.Button, true)
		else
			entry.Button.Text = PanelKit.formatTime(reward.Minutes * 60 - elapsed)
			PanelKit.setEnabled(entry.Button, false)
		end
	end
end

-- Firma de la estructura (qué misiones, completas/reclamadas): si no cambia, solo se actualiza el progreso
function RewardsPanel._signature(list): string
	local parts = {}
	for _, mission in list do
		table.insert(parts, ("%s:%s:%s"):format(mission.Id, tostring(mission.Claimed), tostring(mission.Progress >= mission.Target)))
	end
	return table.concat(parts, "|")
end

local function buildMissions()
	if not missions then
		return
	end
	refs.missionHeader = PanelKit.makeLabel(content, "", UDim2.new(1, -8, 0, 22), nil, PanelKit.GOLD, 16)
	refs.missionHeader.LayoutOrder = 0
	refs.missionSig = RewardsPanel._signature(missions.List)
	refs.missionFills = {}
	refs.missionButtons = {}
	for index, mission in missions.List do
		local row = makeRow(index, 72)
		PanelKit.makeLabel(row, mission.Text, UDim2.new(1, -160, 0, 24), UDim2.fromOffset(12, 6), nil, 17)
		PanelKit.makeLabel(row, ("Recompensa: %s"):format(mission.RewardText), UDim2.new(1, -160, 0, 18), UDim2.fromOffset(12, 30), GREEN_TEXT, 13)

		-- Barra de progreso
		local bar = Instance.new("Frame")
		bar.Position = UDim2.fromOffset(12, 54)
		bar.Size = UDim2.new(1, -170, 0, 10)
		bar.BackgroundColor3 = Color3.fromRGB(20, 20, 26)
		bar.Parent = row
		Instance.new("UICorner").Parent = bar
		local fill = Instance.new("Frame")
		fill.Size = UDim2.fromScale(math.clamp(mission.Progress / mission.Target, 0, 1), 1)
		fill.BackgroundColor3 = if mission.Progress >= mission.Target then GREEN_TEXT else PanelKit.GOLD
		fill.Parent = bar
		Instance.new("UICorner").Parent = fill
		refs.missionFills[index] = fill

		local done = mission.Progress >= mission.Target
		local text = if mission.Claimed then "Reclamada ✔" elseif done then "Reclamar" else ("%d / %d"):format(mission.Progress, mission.Target)
		local button = PanelKit.makeButton(row, text, PanelKit.GREEN, UDim2.fromOffset(130, 36), UDim2.new(1, -142, 0.5, -18))
		PanelKit.setEnabled(button, done and not mission.Claimed)
		refs.missionButtons[index] = button
		button.Activated:Connect(function()
			if done and not mission.Claimed then
				Remotes.getEvent("ClaimMission"):FireServer(index)
			end
		end)
	end
end

local function tickMissions()
	if refs.missionHeader then
		refs.missionHeader.Text = "Se renuevan en " .. PanelKit.formatTime(missionsLeft())
	end
end

local function buildCodes()
	PanelKit.makeLabel(content, "Escribe un código promocional. Cada código se puede canjear una vez.", UDim2.new(1, -8, 0, 40), nil, PanelKit.TEXT_DIM, 16).LayoutOrder = 1
	local box = Instance.new("TextBox")
	box.LayoutOrder = 2
	box.Size = UDim2.new(1, -8, 0, 44)
	box.BackgroundColor3 = ROW_COLOR
	box.TextColor3 = Color3.new(1, 1, 1)
	box.PlaceholderText = "CÓDIGO"
	box.PlaceholderColor3 = Color3.fromRGB(130, 130, 140)
	box.Font = Enum.Font.GothamBold
	box.TextSize = 20
	box.ClearTextOnFocus = false
	box.Text = ""
	box.Parent = content
	Instance.new("UICorner").Parent = box
	local button = PanelKit.makeButton(content, "Canjear", PanelKit.GREEN, UDim2.new(1, -8, 0, 44))
	button.LayoutOrder = 3
	button.TextSize = 20
	local function submit()
		if box.Text ~= "" then
			Remotes.getEvent("RedeemCode"):FireServer(box.Text)
			box.Text = ""
		end
	end
	button.Activated:Connect(submit)
	box.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			submit()
		end
	end)
end

-- ---------------------------------------------------------------------------

local function tick()
	if currentTab == "Diaria" then
		tickDaily()
	elseif currentTab == "Tiempo" then
		tickPlaytime()
	elseif currentTab == "Misiones" then
		tickMissions()
	end
end

local function rebuild()
	PanelKit.clear(content)
	refs = {}
	if currentTab == "Diaria" then
		buildDaily()
	elseif currentTab == "Tiempo" then
		buildPlaytime()
	elseif currentTab == "Misiones" then
		buildMissions()
	else
		buildCodes()
	end
	tick()
end

local function updateButton()
	openButton.Text = if hasPending() then "Recompensas (!)" else "Recompensas"
	openButton.BackgroundColor3 = if hasPending() then PanelKit.GOLD else Color3.fromRGB(90, 70, 160)
end

function RewardsPanel.init(gui: ScreenGui)
	openButton = PanelKit.makeButton(gui, "Recompensas", Color3.fromRGB(90, 70, 160), UDim2.fromOffset(150, 44), UDim2.new(1, -16, 0, 68))
	openButton.Name = "RewardsButton"
	openButton.AnchorPoint = Vector2.new(1, 0)
	openButton.TextSize = 20

	local created = PanelKit.createPanel(gui, "RewardsPanel", "Recompensas", 480, 520)
	panel = created.Frame
	content = PanelKit.createList(created.Body)
	tabs = PanelKit.createTabs(panel, { "Diaria", "Tiempo", "Misiones", "Códigos" }, function(name)
		currentTab = name
		rebuild()
	end)

	openButton.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			tabs.select(currentTab)
		end
	end)

	-- Solo se reconstruye la pestaña si el estado recibido es el de la pestaña visible
	local function onState(tab: string, setter)
		return function(payload)
			if type(payload) ~= "table" then
				return
			end
			payload.receivedAt = os.clock()
			local sameStructure = tab == "Misiones" and refs.missionSig ~= nil and missions ~= nil
				and RewardsPanel._signature(payload.List) == refs.missionSig
			setter(payload)
			if panel.Visible and currentTab == tab then
				if sameStructure then
					for index, mission in payload.List do -- solo cambia el progreso
						refs.missionFills[index].Size = UDim2.fromScale(math.clamp(mission.Progress / mission.Target, 0, 1), 1)
						if not mission.Claimed and mission.Progress < mission.Target then
							refs.missionButtons[index].Text = ("%d / %d"):format(mission.Progress, mission.Target)
						end
					end
				else
					rebuild()
				end
			end
			updateButton()
		end
	end
	Remotes.getEvent("DailyState").OnClientEvent:Connect(onState("Diaria", function(p) daily = p end))
	Remotes.getEvent("PlaytimeState").OnClientEvent:Connect(onState("Tiempo", function(p) playtime = p end))
	Remotes.getEvent("MissionsChanged").OnClientEvent:Connect(onState("Misiones", function(p) missions = p end))

	task.spawn(function()
		while true do
			task.wait(0.5)
			if panel.Visible then
				tick()
			end
			updateButton()
		end
	end)
end

return RewardsPanel
