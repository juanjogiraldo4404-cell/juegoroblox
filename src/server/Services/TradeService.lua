--!nonstrict
-- Intercambios entre jugadores (servidor autoritativo). Solo objetos, sin monedas.
--
-- Flujo: solicitud (caduca a los Config.Trade.RequestTimeout s) -> ventana donde cada uno ofrece objetos
-- de SU inventario -> ambos pulsan Aceptar -> cuenta atrás (cualquier cambio la cancela y quita las
-- aceptaciones) -> ambos pulsan Confirmar -> ejecución atómica.
-- Mientras está en una sesión el jugador queda bloqueado (TradeLock): no puede vender ni hacer rebirth,
-- y solo puede estar en una sesión, así que un Uid nunca está en dos operaciones a la vez.
-- La ejecución revalida todo y muta los datos de ambos sin ceder (yield) entre la validación y el cambio;
-- después guarda ambos perfiles al instante y registra el trade.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local IncomeService = require(script.Parent.IncomeService)
local TradeLock = require(script.Parent.TradeLock)

local TradeService = {}

local T = Config.Trade

local requestRemote = Remotes.getEvent("TradeRequest")
local respondRemote = Remotes.getEvent("TradeRespond")
local actionRemote = Remotes.getEvent("TradeAction")
local incomingRemote = Remotes.getEvent("TradeIncoming")
local incomingClearRemote = Remotes.getEvent("TradeIncomingClear")
local stateRemote = Remotes.getEvent("TradeState")
local historyRemote = Remotes.getEvent("TradeHistoryChanged")
local notifyRemote = Remotes.getEvent("Notify")

local logStore = nil

local sessionOf = {} -- [Player] = session
local incoming = {} -- [target] = { [from] = request }
local outgoing = {} -- [from] = request
local lastRequest = {} -- [Player] = os.clock()
local requestTimes = {} -- [Player] = { os.clock() de las solicitudes del último minuto }
local lastAction = {} -- [Player] = os.clock()
local nextSessionId = 0

local function notify(player, text: string, kind: string)
	notifyRemote:FireClient(player, { Text = text, Kind = kind })
end

local function rebirthsOf(player): number
	local data = DataService.get(player)
	return data and data.Rebirths or 0
end

-- Devuelve nil si puede intercambiar, o el motivo
local function eligibility(player): string?
	local data = DataService.get(player)
	if not data then
		return "Datos no cargados"
	end
	if data.Rebirths < T.MinRebirths then
		return ("Necesitas al menos %d rebirth(s)"):format(T.MinRebirths)
	end
	return nil
end

local function pushHistory(player)
	local data = DataService.get(player)
	if data then
		historyRemote:FireClient(player, data.TradeHistory)
	end
end

-- ---------------------------------------------------------------------------
-- Estado de la sesión -> clientes
-- ---------------------------------------------------------------------------

local function otherOf(session, player)
	return if session.A == player then session.B else session.A
end

local function offerItems(owner, session): { any }
	local data = DataService.get(owner)
	local items = {}
	for _, uid in session.Offer[owner] do
		local item = data and data.Inventory[uid]
		if item then
			table.insert(items, { Uid = item.Uid, ItemId = item.ItemId, Rarity = item.Rarity, ZoneId = item.ZoneId })
		end
	end
	return items
end

local function pushState(session)
	local countdown = nil
	if session.Phase == "Countdown" then
		countdown = math.max(0, session.CountdownEnd - os.clock())
	end
	for _, player in { session.A, session.B } do
		local partner = otherOf(session, player)
		stateRemote:FireClient(player, {
			Active = true,
			Partner = { UserId = partner.UserId, Name = partner.DisplayName },
			Mine = offerItems(player, session),
			Theirs = offerItems(partner, session),
			MyAccepted = session.Accepted[player],
			TheirAccepted = session.Accepted[partner],
			MyConfirmed = session.Confirmed[player],
			TheirConfirmed = session.Confirmed[partner],
			Phase = session.Phase, -- "Offer" | "Countdown" | "Confirm" | "Executing"
			Countdown = countdown,
			MaxItems = T.MaxItems,
		})
	end
end

-- Cualquier cambio de oferta/aceptación: quita aceptaciones, confirmaciones y cuenta atrás
local function resetAcceptance(session)
	session.Accepted[session.A] = false
	session.Accepted[session.B] = false
	session.Confirmed[session.A] = false
	session.Confirmed[session.B] = false
	session.Phase = "Offer"
	session.Token += 1
end

local function closeSession(session)
	for _, player in { session.A, session.B } do
		if sessionOf[player] == session then
			sessionOf[player] = nil
			TradeLock.set(player, false)
			stateRemote:FireClient(player, { Active = false })
		end
	end
	session.Closed = true
end

local function cancelSession(session, reason: string?, by)
	if session.Closed or session.Phase == "Executing" then
		return
	end
	closeSession(session)
	for _, player in { session.A, session.B } do
		if player ~= by and player.Parent then
			notify(player, reason or "El intercambio fue cancelado", "Error")
		end
	end
	if by and by.Parent then
		notify(by, "Intercambio cancelado", "Info")
	end
end

-- ---------------------------------------------------------------------------
-- Solicitudes
-- ---------------------------------------------------------------------------

local function clearIncoming(target, from)
	local list = incoming[target]
	if list and list[from] then
		list[from] = nil
		incomingClearRemote:FireClient(target, from.UserId)
	end
end

local function clearOutgoing(from)
	local request = outgoing[from]
	if request then
		outgoing[from] = nil
		clearIncoming(request.Target, from)
	end
end

local function clearAllRequests(player)
	clearOutgoing(player)
	local list = incoming[player]
	if list then
		for from in list do
			clearIncoming(player, from)
			if outgoing[from] and outgoing[from].Target == player then
				outgoing[from] = nil
			end
		end
	end
end

local function onRequest(player, targetUserId)
	if type(targetUserId) ~= "number" then
		return
	end
	local target = Players:GetPlayerByUserId(targetUserId)
	if not target or target == player then
		return
	end

	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < T.RequestCooldown then
		notify(player, "Espera unos segundos antes de enviar otra solicitud", "Error")
		return
	end
	local times = requestTimes[player] or {}
	local recent = {}
	for _, t in times do
		if now - t < 60 then
			table.insert(recent, t)
		end
	end
	requestTimes[player] = recent
	if #recent >= T.MaxRequestsPerMinute then
		notify(player, "Demasiadas solicitudes: espera un minuto", "Error")
		return
	end

	local why = eligibility(player)
	if why then
		notify(player, "No puedes intercambiar: " .. why, "Error")
		return
	end
	why = eligibility(target)
	if why then
		notify(player, target.DisplayName .. " no puede intercambiar todavía (necesita rebirth)", "Error")
		return
	end
	if sessionOf[player] then
		notify(player, "Ya estás en un intercambio", "Error")
		return
	end
	if sessionOf[target] then
		notify(player, target.DisplayName .. " está en otro intercambio", "Error")
		return
	end
	local pending = 0
	for _ in incoming[target] or {} do
		pending += 1
	end
	if pending >= T.MaxIncomingRequests then
		notify(player, target.DisplayName .. " tiene demasiadas solicitudes pendientes", "Error")
		return
	end

	lastRequest[player] = now
	table.insert(recent, now)
	clearOutgoing(player) -- una sola solicitud saliente a la vez

	local request = { From = player, Target = target, Expires = now + T.RequestTimeout }
	outgoing[player] = request
	incoming[target] = incoming[target] or {}
	incoming[target][player] = request
	incomingRemote:FireClient(target, { FromUserId = player.UserId, FromName = player.DisplayName, Seconds = T.RequestTimeout })
	notify(player, "Solicitud enviada a " .. target.DisplayName, "Info")

	task.delay(T.RequestTimeout, function()
		if outgoing[player] == request then
			outgoing[player] = nil
			clearIncoming(target, player)
			if player.Parent then
				notify(player, "La solicitud a " .. target.DisplayName .. " caducó", "Info")
			end
		end
	end)
end

local function startSession(a, b)
	clearAllRequests(a)
	clearAllRequests(b)
	nextSessionId += 1
	local session = {
		Id = nextSessionId,
		A = a,
		B = b,
		Offer = { [a] = {}, [b] = {} }, -- listas de Uid
		Accepted = { [a] = false, [b] = false },
		Confirmed = { [a] = false, [b] = false },
		Phase = "Offer",
		Token = 0,
		CountdownEnd = 0,
		Closed = false,
	}
	sessionOf[a] = session
	sessionOf[b] = session
	TradeLock.set(a, true)
	TradeLock.set(b, true)
	pushState(session)
end

local function onRespond(player, fromUserId, accept)
	if type(fromUserId) ~= "number" or type(accept) ~= "boolean" then
		return
	end
	local from = Players:GetPlayerByUserId(fromUserId)
	local request = from and incoming[player] and incoming[player][from]
	if not request or outgoing[from] ~= request or os.clock() > request.Expires then
		if from then
			clearIncoming(player, from)
		end
		return
	end
	if not accept then
		outgoing[from] = nil
		clearIncoming(player, from)
		notify(from, player.DisplayName .. " rechazó tu solicitud", "Error")
		return
	end

	local why = eligibility(player) or eligibility(from)
	if why then
		outgoing[from] = nil
		clearIncoming(player, from)
		notify(player, "No se puede iniciar el intercambio: " .. why, "Error")
		notify(from, "No se puede iniciar el intercambio: " .. why, "Error")
		return
	end
	if sessionOf[player] or sessionOf[from] then
		outgoing[from] = nil
		clearIncoming(player, from)
		notify(player, "Alguno de los dos ya está en un intercambio", "Error")
		return
	end
	startSession(from, player)
end

-- ---------------------------------------------------------------------------
-- Ejecución atómica
-- ---------------------------------------------------------------------------

local function describe(items)
	local list = {}
	for _, item in items do
		table.insert(list, { ItemId = item.ItemId, Rarity = item.Rarity, ZoneId = item.ZoneId })
	end
	return list
end

local function writeLog(entry)
	local ok = false
	if logStore then
		ok = pcall(function()
			logStore:SetAsync(("Trade_%d_%s"):format(entry.Time, HttpService:GenerateGUID(false)), entry)
		end)
	end
	if not ok then
		print("[TradeService] TradeLog (no se pudo guardar en DataStore): " .. HttpService:JSONEncode(entry))
	end
end

local function addHistory(data, entry)
	table.insert(data.TradeHistory, 1, entry)
	while #data.TradeHistory > T.HistorySize do
		table.remove(data.TradeHistory)
	end
end

-- Devuelve (true) o (false, motivo). No cede hasta terminar la validación y la mutación.
local function validateAndMove(session): (boolean, string?)
	local a, b = session.A, session.B
	if not a.Parent or not b.Parent then
		return false, "Un jugador se desconectó"
	end
	if sessionOf[a] ~= session or sessionOf[b] ~= session then
		return false, "Sesión no válida"
	end
	local dataA, dataB = DataService.get(a), DataService.get(b)
	if not dataA or not dataB then
		return false, "Datos no disponibles"
	end
	if eligibility(a) or eligibility(b) then
		return false, "Ambos necesitan rebirth"
	end

	-- Cada Uid existe en el inventario de su dueño, sin duplicados entre las dos ofertas
	local seen = {}
	local offers = { { a, dataA, session.Offer[a] }, { b, dataB, session.Offer[b] } }
	for _, entry in offers do
		local uids = entry[3]
		if #uids > T.MaxItems then
			return false, "Demasiados objetos"
		end
		for _, uid in uids do
			if seen[uid] or not entry[2].Inventory[uid] then
				return false, "Un objeto ya no está disponible"
			end
			seen[uid] = true
		end
	end
	if next(seen) == nil then
		return false, "Oferta vacía"
	end

	-- Mutación (sin yields). Lo que sale de A entra en B y viceversa.
	local moved = { [a] = {}, [b] = {} } -- items que RECIBE cada jugador
	for _, entry in offers do
		local giver, giverData, uids = entry[1], entry[2], entry[3]
		local receiver = otherOf(session, giver)
		for _, uid in uids do
			local item = giverData.Inventory[uid]
			local placedIndex = table.find(giverData.PlotItems, uid)
			if placedIndex then
				table.remove(giverData.PlotItems, placedIndex)
			end
			giverData.Inventory[uid] = nil
			table.insert(moved[receiver], item)
		end
	end
	for _, entry in offers do
		local receiver, receiverData = otherOf(session, entry[1]), entry[1] == a and dataB or dataA
		-- Primero los más rentables para que ocupen los huecos libres
		table.sort(moved[receiver], function(x, y)
			local dx, dy = Config.ItemById[x.ItemId], Config.ItemById[y.ItemId]
			return (dx and dx.Income or 0) > (dy and dy.Income or 0)
		end)
		local slots = IncomeService.getSlots(receiver, receiverData)
		for _, item in moved[receiver] do
			receiverData.Inventory[item.Uid] = item -- conserva el Uid
			if #receiverData.PlotItems < slots then
				table.insert(receiverData.PlotItems, item.Uid)
			end
		end
	end

	local now = os.time()
	local gaveA, gaveB = describe(moved[b]), describe(moved[a]) -- lo que dio A = lo que recibió B
	addHistory(dataA, { Time = now, PartnerUserId = b.UserId, PartnerName = b.DisplayName, Gave = gaveA, Received = gaveB })
	addHistory(dataB, { Time = now, PartnerUserId = a.UserId, PartnerName = a.DisplayName, Gave = gaveB, Received = gaveA })
	return true, nil
end

-- Instantánea de lo ofrecido por cada jugador (para el registro), antes de mover nada
local function takeSnapshot(session)
	local snapshot = {}
	for _, p in { session.A, session.B } do
		local data = DataService.get(p)
		local list = {}
		for _, uid in session.Offer[p] do
			local item = data and data.Inventory[uid]
			if item then
				table.insert(list, { Uid = uid, ItemId = item.ItemId, Rarity = item.Rarity, ZoneId = item.ZoneId })
			end
		end
		snapshot[p] = list
	end
	return snapshot
end

local function execute(session)
	local a, b = session.A, session.B
	session.Phase = "Executing"
	session.Token += 1
	local snapshot = takeSnapshot(session)
	pushState(session) -- Phase = "Executing": los clientes bloquean los botones (antes de mover los objetos)
	local ok, reason = validateAndMove(session)
	if not ok then
		session.Phase = "Offer"
		cancelSession(session, "Intercambio cancelado: " .. (reason or "error"), nil)
		return
	end

	-- Actualiza inventario, parcela (PlotService) e ingresos de ambos
	IncomeService.push(a)
	IncomeService.push(b)
	pushHistory(a)
	pushHistory(b)

	local entry = {
		Time = os.time(),
		Players = {
			{ UserId = a.UserId, Name = a.Name, Gave = snapshot[a] },
			{ UserId = b.UserId, Name = b.Name, Gave = snapshot[b] },
		},
	}

	-- Guardado forzado de AMBOS perfiles en paralelo
	local pending, saved = 2, { true, true }
	for i, player in { a, b } do
		task.spawn(function()
			saved[i] = DataService.saveNow(player)
			pending -= 1
		end)
	end
	while pending > 0 do
		task.wait()
	end
	entry.Saved = saved[1] and saved[2]
	task.spawn(writeLog, entry)

	closeSession(session)
	for _, player in { a, b } do
		if player.Parent then
			notify(player, "¡Intercambio completado!", "Success")
		end
	end
end

-- ---------------------------------------------------------------------------
-- Acciones dentro de la ventana
-- ---------------------------------------------------------------------------

local function startCountdown(session)
	session.Phase = "Countdown"
	session.Token += 1
	session.CountdownEnd = os.clock() + T.CountdownSeconds
	local token = session.Token
	task.delay(T.CountdownSeconds, function()
		if session.Closed or session.Token ~= token or session.Phase ~= "Countdown" then
			return
		end
		session.Phase = "Confirm"
		pushState(session)
	end)
end

local function onAction(player, action, arg)
	if type(action) ~= "string" then
		return
	end
	local session = sessionOf[player]
	if not session or session.Closed or session.Phase == "Executing" then
		return
	end
	local now = os.clock()
	if lastAction[player] and now - lastAction[player] < T.ActionCooldown then
		return
	end
	lastAction[player] = now

	local other = otherOf(session, player)
	local offer = session.Offer[player]

	if action == "Cancel" then
		cancelSession(session, player.DisplayName .. " canceló el intercambio", player)

	elseif action == "Add" then
		local data = DataService.get(player)
		if type(arg) ~= "string" or not data or not data.Inventory[arg] or table.find(offer, arg) then
			return
		end
		if #offer >= T.MaxItems then
			notify(player, ("Máximo %d objetos por intercambio"):format(T.MaxItems), "Error")
			return
		end
		table.insert(offer, arg)
		resetAcceptance(session)
		pushState(session)

	elseif action == "Remove" then
		local index = type(arg) == "string" and table.find(offer, arg)
		if not index then
			return
		end
		table.remove(offer, index)
		resetAcceptance(session)
		pushState(session)

	elseif action == "Accept" then
		if session.Phase ~= "Offer" or session.Accepted[player] then
			return
		end
		if #offer + #session.Offer[other] == 0 then
			notify(player, "La oferta está vacía", "Error")
			return
		end
		session.Accepted[player] = true
		if session.Accepted[other] then
			startCountdown(session)
		end
		pushState(session)

	elseif action == "Unaccept" then
		if not session.Accepted[player] then
			return
		end
		resetAcceptance(session)
		pushState(session)

	elseif action == "Confirm" then
		if session.Phase ~= "Confirm" or session.Confirmed[player] then
			return
		end
		session.Confirmed[player] = true
		if session.Confirmed[other] then
			task.spawn(execute, session)
		else
			pushState(session)
		end
	end
end

-- ---------------------------------------------------------------------------
-- Ciclo de vida de jugadores
-- ---------------------------------------------------------------------------

local function watchCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid then
		humanoid.Died:Connect(function()
			local session = sessionOf[player]
			if session then
				cancelSession(session, player.DisplayName .. " murió: intercambio cancelado", nil)
			end
		end)
	end
end

local function onPlayerRemoving(player)
	local session = sessionOf[player]
	if session then
		cancelSession(session, player.DisplayName .. " salió: intercambio cancelado", nil)
	end
	clearAllRequests(player)
	incoming[player] = nil
	lastRequest[player] = nil
	requestTimes[player] = nil
	lastAction[player] = nil
	TradeLock.set(player, false)
end

function TradeService.isTrading(player): boolean
	return sessionOf[player] ~= nil
end

function TradeService.init()
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(T.LogStoreName)
	end)
	logStore = ok and store or nil

	DataService.PlayerLoaded:Connect(pushHistory)
	requestRemote.OnServerEvent:Connect(onRequest)
	respondRemote.OnServerEvent:Connect(onRespond)
	actionRemote.OnServerEvent:Connect(onAction)

	local function onAdded(player)
		player.CharacterAdded:Connect(function(character)
			watchCharacter(player, character)
		end)
		if player.Character then
			task.spawn(watchCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onAdded)
	for _, player in Players:GetPlayers() do
		onAdded(player)
	end
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return TradeService
