--!strict
-- Formatea números grandes: 1500 -> "1.5K", 2e6 -> "2M", etc.

local NumberFormat = {}

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

function NumberFormat.format(value: number): string
	if value ~= value then
		return "0"
	end
	if math.abs(value) < 1000 then
		return tostring(math.floor(value))
	end
	local tier = math.min(math.floor(math.log10(math.abs(value)) / 3), #SUFFIXES - 1)
	local scaled = value / 10 ^ (tier * 3)
	-- Truncamos a 2 decimales y quitamos ceros sobrantes
	local text = string.format("%.2f", math.floor(scaled * 100) / 100)
	text = text:gsub("%.?0+$", "")
	return text .. SUFFIXES[tier + 1]
end

return NumberFormat
