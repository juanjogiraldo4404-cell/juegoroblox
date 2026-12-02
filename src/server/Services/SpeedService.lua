--!nonstrict
-- Efecto de la máquina de velocidad: Humanoid.WalkSpeed = BaseWalkSpeed + nivel x SpeedPerLevel (Config.getWalkSpeed).
-- Se aplica en el servidor en cada CharacterAdded (si los datos ya están cargados), al cargar los datos, al mejorar la
-- máquina (PlotMachines.onUpgraded) y al hacer rebirth (el nivel vuelve a 0). El cliente solo recibe la velocidad para el HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local SpeedService = {}

local speedChanged = Remotes.getEvent("SpeedChanged")

-- Velocidad actual del jugador según el nivel de su máquina
function SpeedService.getWalkSpeed(data): number
	return Config.getWalkSpeed(data.SpeedMachineLevel or 0)
end

-- Aplica la velocidad al Humanoid del personaje actual (si existe) y avisa al HUD
function SpeedService.apply(player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local speed = SpeedService.getWalkSpeed(data)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = speed
	end
	speedChanged:FireClient(player, { WalkSpeed = speed, Level = data.SpeedMachineLevel or 0 })
end

function SpeedService.init()
	local function hook(player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid", 10)
			if player.Parent and player.Character == character then
				SpeedService.apply(player)
			end
		end)
		if player.Character then
			SpeedService.apply(player)
		end
	end
	Players.PlayerAdded:Connect(hook)
	for _, player in Players:GetPlayers() do
		task.spawn(hook, player)
	end
	DataService.PlayerLoaded:Connect(SpeedService.apply)
end

return SpeedService
