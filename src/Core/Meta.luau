local Xenon = script:FindFirstAncestor("Xenon")

local Types = require(Xenon.Types)

local Meta = {}
Meta.__index = Meta

function Meta.new(): Types.Meta
	local self = setmetatable({}, Meta)

	self.keepUnknowns = false
	self.binarySource = nil

	return self
end

return Meta
