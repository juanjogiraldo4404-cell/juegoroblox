--!nonstrict
-- Misiones diarias: MissionsPerDay aleatorias del pool Config.Retention.Missions, se reinician cada día UTC.
-- data.Missions = { Day = os.time() // 86400, List = { { Id, Progress, Claimed } } }.
-- El progreso llega por Events.Progress (Train, Boss, Epic, Place). El cliente solo reclama (ClaimMission).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local RewardService = require(script.Parent.RewardService)
local Events = require(script.Parent.Events)

local MissionService = {}

local stateRemote = Remotes.getEvent("MissionsChanged")
local claimRemote = Remotes.getEvent("ClaimMission")
local notifyRemote = Remotes.getEvent("Notify")

local DAY = 86400
local rng = Random.new()
local dirty = {} -- [Player] = true: hay progreso por enviar (se agrupa para no enviar en cada entrenamiento)
local lastClaim = {} -- [Player] = os.clock()

local function today(): number
	return os.time() // DAY
end

-- Sortea las misiones del día (si el día guardado ya no es el actual)
local function ensureToday(data): boolean
	local missions = data.Missions
	if missions.Day == today() and #missions.List > 0 then
		return false
	end
	local pool = table.clone(Config.Retention.Missions)
	local list = {}
	for _ = 1, math.min(Config.Retention.MissionsPerDay, #pool) do
		local picked = table.remove(pool, rng:NextInteger(1, #pool))
		table.insert(list, { Id = picked.Id, Progress = 0, Claimed = false })
	end
	data.Missions = { Day = today(), List = list }
	return true
end

function MissionService.push(player)
	local data = DataService.get(player)
	if not data then
		return
	end
	dirty[player] = nil
	local list = {}
	for _, entry in data.Missions.List do
		local def = Config.MissionById[entry.Id]
		if def then
			table.insert(list, {
				Id = entry.Id,
				Text = def.Text:format(def.Target),
				Progress = math.min(entry.Progress, def.Target),
				Target = def.Target,
				Claimed = entry.Claimed,
				RewardText = RewardService.describe(data, def.Reward),
			})
		end
	end
	stateRemote:FireClient(player, {
		SecondsUntilReset = (today() + 1) * DAY - os.time(),
		List = list,
	})
end

local function onProgress(player, kind: string, amount: number)
	local data = DataService.get(player)
	if not data then
		return
	end
	if ensureToday(data) then
		MissionService.push(player)
	end
	for _, entry in data.Missions.List do
		local def = Config.MissionById[entry.Id]
		if def and def.Type == kind and entry.Progress < def.Target then
			entry.Progress = math.min(def.Target, entry.Progress + amount)
			if entry.Progress >= def.Target then
				notifyRemote:FireClient(player, { Text = "Misión completada: " .. def.Text:format(def.Target), Kind = "Success" })
				MissionService.push(player)
			else
				dirty[player] = true
			end
		end
	end
end

local function onClaim(player, index)
	local data = DataService.get(player)
	if not data or type(index) ~= "number" then
		return
	end
	local now = os.clock()
	if lastClaim[player] and now - lastClaim[player] < 0.3 then
		return
	end
	lastClaim[player] = now

	if ensureToday(data) then
		MissionService.push(player)
		return
	end
	local entry = data.Missions.List[math.floor(index)]
	local def = entry and Config.MissionById[entry.Id]
	if not def or entry.Claimed or entry.Progress < def.Target then
		return
	end
	entry.Claimed = true
	RewardService.give(player, def.Reward)
	notifyRemote:FireClient(player, {
		Text = ("Misión reclamada: %s"):format(RewardService.describe(data, def.Reward)),
		Kind = "Success",
	})
	MissionService.push(player)
end

function MissionService.init()
	DataService.PlayerLoaded:Connect(function(player, data)
		ensureToday(data)
		MissionService.push(player)
	end)
	claimRemote.OnServerEvent:Connect(onClaim)
	Events.Progress:Connect(onProgress)
	Players.PlayerRemoving:Connect(function(player)
		dirty[player] = nil
		lastClaim[player] = nil
	end)

	-- Envía el progreso pendiente cada segundo y renueva las misiones al cambiar el día UTC
	local ticks = 0
	task.spawn(function()
		while true do
			task.wait(1)
			ticks += 1
			for _, player in Players:GetPlayers() do
				local data = DataService.get(player)
				if data then
					if ticks % 15 == 0 and ensureToday(data) then
						MissionService.push(player)
					elseif dirty[player] then
						MissionService.push(player)
					end
				end
			end
		end
	end)
end

return MissionService
