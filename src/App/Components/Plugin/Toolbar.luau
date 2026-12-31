local plugin = script:FindFirstAncestorWhichIsA("Plugin")

local Xenon = script:FindFirstAncestor("Xenon")
local App = Xenon.App
local Components = App.Components
local Util = Components.Util

local Fusion = require(Xenon.Packages.Fusion)

local stripProps = require(Util.stripProps)

local Hydrate = Fusion.Hydrate

local COMPONENT_ONLY_PROPS = {
	"Name",
}

type Props = {
	Name: string,
	[any]: any,
}

return function(props: Props): PluginToolbar
	return Hydrate(plugin:CreateToolbar(props.Name))(stripProps(props, COMPONENT_ONLY_PROPS))
end
