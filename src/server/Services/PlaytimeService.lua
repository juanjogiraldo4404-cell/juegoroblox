--!nonstrict
-- Recompensas por tiempo jugado en la sesión actual (Config.Retention.Playtime). No se guardan:
-- el contador y lo reclamado se reinician al entrar. El tiempo cuenta desde que el perfil carga.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local RewardService = require(script.Parent.RewardService)

local PlaytimeService = {}

local stateRemote = Remotes.getEvent("PlaytimeState")
local claimRemote = Remotes.getEvent("ClaimPlaytime")
local notifyRemote = Remotes.getEvent("Notify")

local sessions = {} -- [Player] = { Start = os.clock(), Claimed = { [minutos] = true }, LastRequest }

local function elapsed(session): number
	return os.clock() - session.Start
end

function PlaytimeService.push(player)
	local session = sessions[player]
	local data = DataService.get(player)
	if not session or not data then
		return
	end
	local rewards = {}
	for _, reward in Config.Retention.Playtime do
		table.insert(rewards, {
			Minutes = reward.Minutes,
			Text = RewardService.describe(data, reward),
			Claimed = session.Claimed[reward.Minutes] == true,
		})
	end
	stateRemote:FireClient(player, { Elapsed = elapsed(session), Rewards = rewards })
end

local function onClaim(player, minutes)
	local session, data = sessions[player], DataService.get(player)
	if not session or not data or type(minutes) ~= "number" then
		return
	end
	local now = os.clock()
	if session.LastRequest and now - session.LastRequest < 0.5 then
		return
	end
	session.LastRequest = now

	for _, reward in Config.Retention.Playtime do
		if reward.Minutes == minutes then
			if session.Claimed[minutes] then
				return
			end
			if elapsed(session) < minutes * 60 then
				notifyRemote:FireClient(player, { Text = "Aún no has jugado suficiente tiempo", Kind = "Error" })
				return
			end
			session.Claimed[minutes] = true
			RewardService.give(player, reward)
			notifyRemote:FireClient(player, {
				Text = ("%d min jugados: %s"):format(minutes, RewardService.describe(data, reward)),
				Kind = "Success",
			})
			PlaytimeService.push(player)
			return
		end
	end
end

function PlaytimeService.init()
	DataService.PlayerLoaded:Connect(function(player)
		sessions[player] = { Start = os.clock(), Claimed = {} }
		PlaytimeService.push(player)
	end)
	claimRemote.OnServerEvent:Connect(onClaim)
	Players.PlayerRemoving:Connect(function(player)
		sessions[player] = nil
	end)
end

return PlaytimeService
