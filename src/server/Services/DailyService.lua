--!nonstrict
-- Recompensa diaria con racha de 7 días (Config.Retention.Daily).
-- data.Daily = { Streak = último día cobrado (0-7), LastClaim = os.time() }.
-- Se cobra una vez por día UTC; si pasan más de DailyResetAfterHours desde el último cobro, vuelve al día 1.
-- Tras el día 7 el ciclo vuelve al día 1.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local RewardService = require(script.Parent.RewardService)

local DailyService = {}

local stateRemote = Remotes.getEvent("DailyState")
local claimRemote = Remotes.getEvent("ClaimDaily")
local notifyRemote = Remotes.getEvent("Notify")

local DAY = 86400
local lastClaimRequest = {} -- [Player] = os.clock()

-- Estado de la racha ahora mismo: día que tocaría cobrar y si se puede cobrar
local function evaluate(data)
	local daily = data.Daily
	local now = os.time()
	local days = #Config.Retention.Daily
	local expired = daily.LastClaim > 0 and now - daily.LastClaim > Config.Retention.DailyResetAfterHours * 3600
	local streak = if expired then 0 else daily.Streak
	local nextDay = if streak >= days then 1 else streak + 1
	local canClaim = daily.LastClaim == 0 or now // DAY > daily.LastClaim // DAY
	local secondsUntil = if canClaim then 0 else (now // DAY + 1) * DAY - now
	return streak, nextDay, canClaim, secondsUntil
end

function DailyService.push(player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local streak, nextDay, canClaim, secondsUntil = evaluate(data)
	local days = {}
	for day, reward in Config.Retention.Daily do
		table.insert(days, { Day = day, Text = RewardService.describe(data, reward) })
	end
	stateRemote:FireClient(player, {
		Streak = streak,
		NextDay = nextDay,
		CanClaim = canClaim,
		SecondsUntil = secondsUntil,
		Days = days,
	})
end

local function onClaim(player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local now = os.clock()
	if lastClaimRequest[player] and now - lastClaimRequest[player] < 1 then
		return
	end
	lastClaimRequest[player] = now

	local _, nextDay, canClaim = evaluate(data)
	if not canClaim then
		notifyRemote:FireClient(player, { Text = "Ya cobraste la recompensa de hoy", Kind = "Error" })
		return
	end
	local reward = Config.Retention.Daily[nextDay]
	data.Daily.Streak = nextDay -- se marca antes de entregar: un doble clic no cobra dos veces
	data.Daily.LastClaim = os.time()
	RewardService.give(player, reward)
	notifyRemote:FireClient(player, {
		Text = ("Recompensa diaria (día %d): %s"):format(nextDay, RewardService.describe(data, reward)),
		Kind = "Success",
	})
	DailyService.push(player)
end

function DailyService.init()
	DataService.PlayerLoaded:Connect(DailyService.push)
	claimRemote.OnServerEvent:Connect(onClaim)
	Players.PlayerRemoving:Connect(function(player)
		lastClaimRequest[player] = nil
	end)
end

return DailyService
