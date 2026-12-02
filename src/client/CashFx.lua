--!nonstrict
-- Efecto al recoger el dinero de un pedestal (Remote CashCollected): "+$X" verde que sube y se desvanece sobre el
-- botón, y sonido de monedas. La primera vez que hay dinero esperando, un aviso explica cómo cobrarlo.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local NumberFormat = require(ReplicatedStorage.Shared.NumberFormat)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Sfx = require(script.Parent.Sfx)

local CashFx = {}

local function show(payload)
	if type(payload) ~= "table" or type(payload.Amount) ~= "number" or typeof(payload.Position) ~= "Vector3" then
		return
	end
	local anchor = Instance.new("Part")
	anchor.Name = "AT_Cash"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Position = payload.Position + Vector3.new(0, 2, 0)
	anchor.Parent = Workspace
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 56)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(110, 255, 130)
	label.Text = "+$" .. NumberFormat.format(payload.Amount)
	label.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(20, 60, 25)
	stroke.Parent = label
	local info = TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, { StudsOffset = Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.5), { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.5), { Transparency = 1 }):Play()
	Debris:AddItem(anchor, 1.1)
	Sfx.play("Purchase", 0.45)
end

function CashFx.init()
	Remotes.getEvent("CashCollected").OnClientEvent:Connect(show)
end

return CashFx
