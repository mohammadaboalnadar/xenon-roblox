local Xenon = script:FindFirstAncestor("Xenon")
local App = Xenon.App
local Components = App.Components

local Fusion = require(Xenon.Packages.Fusion)

local Theme = require(App.Theme)

local Widget = require(Components.Plugin.Widget)
local ScrollingContainer = require(Components.ScrollingContainer)
local Container = require(Components.Container)
local Padding = require(Components.Padding)
local Input = require(Components.Input)
local List = require(Components.List)
local Text = require(Components.Text)
local Box = require(Components.Box)

local Children = Fusion.Children

local function Entry(body: { any })
	return Box {
		Size = UDim2.fromScale(1, 0),
		[Children] = {
			Padding {},
			List {
				Spacing = 6,
			},
			body,
		},
	}
end

local function Header(text: string)
	return Text {
		Font = Theme.Fonts.Bold,
		Text = text,
	}
end

local function Paragraph(text: string)
	return Text {
		Text = text,
		RichText = true,
		TextWrapped = true,
		TextSize = Theme.TextSize.Small,
		Color = Theme.Colors.TextDimmed,
	}
end

local function Link(text: string, url: string)
	return Container {
		Size = UDim2.fromScale(1, 0),
		[Children] = {
			List {
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				Spacing = 8,
			},
			Text {
				Font = Theme.Fonts.Bold,
				Text = text,
			},
			Box {
				AutomaticSize = Enum.AutomaticSize.XY,
				[Children] = {
					Padding {},
					Input {
						AutomaticSize = Enum.AutomaticSize.XY,
						Text = url,
						TextEditable = false,
						TextSize = Theme.TextSize.Large,
						Color = Theme.Colors.Brand,
					},
				},
			},
		},
	}
end

type Props = {
	Closed: (() -> ())?,
}

return function(props: Props): DockWidgetPluginGui
	return Widget {
		Name = "Xenon - Help",
		OverrideEnabled = true,
		MinimumSize = Vector2.new(400, 350),
		Closed = props.Closed,
		[Children] = {
			Padding {
				Right = 4,
			},
			ScrollingContainer {
				ScrollBar = true,
				[Children] = {
					List {
						Spacing = 22,
					},
					Padding {
						Padding = Theme.WidgetPadding,
					},
					Link("Xenon GitHub Repository:", "https://github.com/mohammadaboalnadar/xenon"),
					Entry {
						Header "1. Import an existing place",
						Paragraph "Run <b>xenon import MyPlace.rbxl ./my-game</b> to generate a full-place Git repo with scripts, .rbxmx models, Terrain, and GitHub Actions CD.",
					},
					Entry {
						Header "2. Start the dev loop",
						Paragraph "Run <b>xenon dev</b> inside your repo. Xenon builds .xenon/place.rbxl, opens Roblox Studio, and connects this plugin automatically.",
					},
					Entry {
						Header "3. Two-way workflow",
						Paragraph "IDE edits and <b>git pull</b> changes push live into Studio immediately. Studio map, UI, model, and Terrain edits sync back to Git losslessly whenever you press <b>Ctrl+S</b>.",
					},
					Entry {
						Header "4. Automated Open Cloud CD",
						Paragraph "Merging into <b>main</b> triggers GitHub Actions to run <b>xenon publish</b> and save a new place version directly to Roblox Cloud.",
					},
				},
			},
		},
	}
end
