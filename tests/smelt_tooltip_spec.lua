-- Run from the repository root: luajit tests/smelt_tooltip_spec.lua
local Client = dofile("tests/client.lua")
local equal = Client.equal

local ORE, BAR, DARK_ORE, DARK_BAR, COAL, STEEL, LINEN = 70, 71, 72, 73, 74, 75, 76
local c = Client.load({
	saved = { craftValue = "none", priceSource = "auctionator" },
	data = {
		RecipeData = {
			[200] = {
				skillLine = 186,
				reagents = { { itemID = ORE, quantity = 1 } },
				output = { itemID = BAR, quantity = 1 },
			},
			[201] = {
				skillLine = 186,
				reagents = { { itemID = DARK_ORE, quantity = 8 } },
				output = { itemID = DARK_BAR, quantity = 1 },
			},
			[202] = {
				skillLine = 186,
				reagents = { { itemID = BAR, quantity = 1 }, { itemID = COAL, quantity = 1 } },
				output = { itemID = STEEL, quantity = 1 },
			},
			[203] = {
				skillLine = 197,
				reagents = { { itemID = LINEN, quantity = 2 } },
				output = { itemID = BAR, quantity = 1 },
			},
		},
	},
})
local G = c.G
c.items[BAR] = { name = "Thorium Bar" }
c.items[DARK_BAR] = { name = "Dark Iron Bar" }
c.items[STEEL] = { name = "Steel Bar" }
local posts = c.postCalls[G.Enum.TooltipDataType.Item]
local post = posts[#posts]
G.C_CurrencyInfo.GetCoinTextureString = tostring
local shift = false
G.IsShiftKeyDown = function()
	return shift
end

local function Tooltip()
	local tooltip = {
		lines = {},
		IsForbidden = function()
			return false
		end,
		HookScript = function(self, script, hook)
			self[script] = hook
		end,
		AddDoubleLine = function(self, left, right)
			local function Plain(text)
				return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
			end
			table.insert(self.lines, Plain(left) .. " = " .. Plain(right))
		end,
	}
	return tooltip
end

c.auction[BAR] = 300
c.AuctionatorScan()
local tip = Tooltip()
post(tip, { id = ORE })
equal(tip.lines[1], "Smelted = 300", "an ore is worth its bar")
equal(#tip.lines, 1, "a non-mining recipe adds no line")

local none = Tooltip()
post(none, { id = LINEN })
equal(#none.lines, 0, "a non-mining reagent has no smelted line")

c.auction[DARK_BAR] = 4000
c.AuctionatorScan()
local dark = Tooltip()
post(dark, { id = DARK_ORE })
equal(dark.lines[1], "Smelted = 500", "eight ores share one bar's price")

local bar = Tooltip()
post(bar, { id = BAR })
equal(#bar.lines, 0, "a reagent without a price hides the line")
c.auction[STEEL], c.auction[COAL] = 900, 100
c.AuctionatorScan()
bar = Tooltip()
post(bar, { id = BAR })
equal(bar.lines[1], "Smelted = 800", "other reagents are bought at their own price")

G.C_Item.GetItemLocation = function()
	return {
		IsValid = function()
			return true
		end,
	}
end
G.C_Item.GetStackCount = function()
	return 5
end
local single = Tooltip()
post(single, { id = ORE, guid = "Item-1-0-1" })
equal(single.lines[1], "Smelted = 300", "without Shift a stack shows one ore, like Auctionator")
shift = true
local stack = Tooltip()
post(stack, { id = ORE, guid = "Item-1-0-1" })
equal(stack.lines[1], "Smelted x5 = 1500", "Shift shows the stack's total")
G.Auctionator.Config = {
	Options = { SHIFT_STACK_TOOLTIPS = "shift_stack_tooltips" },
	Get = function()
		return false
	end,
}
local reversed = Tooltip()
post(reversed, { id = ORE, guid = "Item-1-0-1" })
equal(reversed.lines[1], "Smelted = 300", "Auctionator's stack-off-Shift option reverses it")
shift = false

c.SetSetting("smeltTooltip", false)
local off = Tooltip()
post(off, { id = ORE })
equal(#off.lines, 0, "the setting hides the line")

Client.report("smelt_tooltip_spec")
