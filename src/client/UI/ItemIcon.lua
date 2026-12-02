--!nonstrict
-- Icono 3D de un objeto: ViewportFrame con su skin (shared/ItemSkins) y una cámara fija en 3/4.
-- ItemIcon.new(itemId, size) -> ViewportFrame (sin Parent; el llamador lo coloca).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemSkins = require(ReplicatedStorage.Shared.ItemSkins)

local ItemIcon = {}

local HEIGHT = 2

function ItemIcon.new(itemId: string, size: UDim2): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = size
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(170, 170, 180)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-1, -1.5, -0.6)

	local ok, model = pcall(ItemSkins.build, itemId, HEIGHT, nil)
	if ok and model then
		model.Parent = viewport
		local camera = Instance.new("Camera")
		camera.FieldOfView = 40
		local target = Vector3.new(0, HEIGHT * 0.55, 0)
		-- Frente de la skin = -X: la cámara mira desde delante y un poco desde arriba/al lado
		camera.CFrame = CFrame.lookAt(target + Vector3.new(-4.4, 1.6, 1.9), target)
		camera.Parent = viewport
		viewport.CurrentCamera = camera
	end
	return viewport
end

return ItemIcon
