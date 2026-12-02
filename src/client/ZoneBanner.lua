--!nonstrict
-- Cartel grande "< Nombre de la zona >" al entrar en una zona (lo llama Ambience al cambiar de zona).
-- Aparece arriba en el centro con el color de la zona, la fuerza recomendada debajo, y se desvanece.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)

local ZoneBanner = {}

local SHOW_SECONDS = 2.4
local BASE_COLOR = Color3.fromRGB(120, 230, 130)

local gui, title, subtitle, scale
local token = 0

local function ensure()
	if gui then
		return
	end
	gui = Instance.new("ScreenGui")
	gui.Name = "ZoneBanner"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0)
	holder.Position = UDim2.fromScale(0.5, 0.14)
	holder.Size = UDim2.fromOffset(620, 110)
	holder.BackgroundTransparency = 1
	holder.Parent = gui
	scale = Instance.new("UIScale")
	scale.Parent = holder

	title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 72)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Parent = holder
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.fromRGB(20, 20, 30)
	stroke.Parent = title

	subtitle = Instance.new("TextLabel")
	subtitle.BackgroundTransparency = 1
	subtitle.Position = UDim2.fromOffset(0, 74)
	subtitle.Size = UDim2.new(1, 0, 0, 30)
	subtitle.Font = Enum.Font.FredokaOne
	subtitle.TextScaled = true
	subtitle.TextColor3 = Color3.new(1, 1, 1)
	subtitle.Parent = holder
	local subStroke = Instance.new("UIStroke")
	subStroke.Thickness = 3
	subStroke.Color = Color3.fromRGB(20, 20, 30)
	subStroke.Parent = subtitle
end

local function setTransparency(value: number)
	title.TextTransparency = value
	subtitle.TextTransparency = value
	for _, label in { title, subtitle } do
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = value
		end
	end
end

function ZoneBanner.show(zoneId: string)
	ensure()
	token += 1
	local mine = token
	local zone = Config.ZoneById[zoneId]
	if zone then
		title.Text = "< " .. zone.Name .. " >"
		title.TextColor3 = zone.Color:Lerp(Color3.new(1, 1, 1), 0.15)
		subtitle.Text = "💪 " .. Config.describeRecommended(zone)
		local boss = Config.BossByZoneId[zoneId]
		if boss then
			subtitle.Text = ("⚔️ %s · 💪 %s"):format(boss.Name, NumberFormat.format(zone.RecommendedStrength))
		end
	else
		title.Text = "< Base >"
		title.TextColor3 = BASE_COLOR
		subtitle.Text = "🏠 Tu parcela y tu máquina"
	end
	setTransparency(1)
	scale.Scale = 0.6
	TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	for _, label in { title, subtitle } do
		TweenService:Create(label, TweenInfo.new(0.25), { TextTransparency = 0 }):Play()
		local stroke = label:FindFirstChildOfClass("UIStroke")
		if stroke then
			TweenService:Create(stroke, TweenInfo.new(0.25), { Transparency = 0 }):Play()
		end
	end
	task.delay(SHOW_SECONDS, function()
		if token ~= mine then
			return
		end
		for _, label in { title, subtitle } do
			TweenService:Create(label, TweenInfo.new(0.6), { TextTransparency = 1 }):Play()
			local stroke = label:FindFirstChildOfClass("UIStroke")
			if stroke then
				TweenService:Create(stroke, TweenInfo.new(0.6), { Transparency = 1 }):Play()
			end
		end
	end)
end

return ZoneBanner
