-- Run from the repository root: luajit tests/confident_auction_spec.lua
-- The route's AH resale switch: a craft counts at two weeks of its lowest AH prices, after the cut and a
-- deposit, where that beats the vendor by 25%; anywhere else, at the vendor.
local Client = dofile("tests/client.lua")
local equal = Client.equal

local LINEN, CLOTH, BANDAGE = 3275, 2589, 1251

local c = Client.load({ saved = { vendor = { [CLOTH] = 2 } }, data = { LootedFrom = {} } })
local ns, G = c.ns, c.G
c.level, c.craftable = 20, 99
c.professions = { { name = "First Aid", id = 129, rank = 1, max = 75 } }
c.spells[LINEN] = "Linen Bandage"
c.items[BANDAGE] = { sell = 4 }
c.known[LINEN] = true

---@param lows number[] newest first, one a day
local function History(lows)
	local rows = {}
	for index, low in ipairs(lows) do
		rows[index] = { rawDay = 2600 - index, minSeen = low, maxSeen = low * 2, available = 10 }
	end
	c.auctionHistory[BANDAGE] = rows
	ns.Changed("prices")
end

local function Value()
	local _, value = ns.CraftCost(LINEN)
	return value
end

local function FirstAid(base)
	return {
		skillLine = 129,
		name = "First Aid",
		base = base,
		modifier = 0,
		skill = base,
		max = 75,
		capped = false,
		target = 30,
	}
end

History({ 40, 40, 40, 40, 40 })
equal(Value().source, "vendor", "the switch starts off, so the vendor counts")
equal(Value().copper, 4, "at its sell price")

ns.db.confidentAuction = true
ns.Changed("settings")
equal(Value().source, "auctionConfident", "switched on, two weeks of lows well above the vendor count")
equal(Value().copper, 40 * 0.95 - 4 * 0.3, "at the floor after the cut and one deposit")

History({ 100, 100, 6, 6, 6, 6 })
equal(Value().source, "vendor", "a floor within 25% of the vendor is not confident")

History({ 40, 40, 40 })
equal(Value().source, "vendor", "three days of prices are too few")

local rows = {}
for day = 1, 20 do
	rows[day] = { rawDay = 2600 - day, minSeen = day <= 4 and 40 or 1, maxSeen = 50, available = 5 }
end
c.auctionHistory[BANDAGE] = rows
ns.Changed("prices")
equal(Value().source, "vendor", "only the last 14 days count, and most of those sat below the vendor")

History({ 40, 40, 40, 40, 40 })
local database = G.Auctionator.Database
G.Auctionator.Database = {
	GetPriceHistory = function()
		error("no database")
	end,
}
ns.Changed("prices")
equal(Value().source, "vendor", "a history read that fails means the vendor")
G.Auctionator.Database = nil
ns.Changed("prices")
equal(Value().source, "vendor", "and so does no database")
G.Auctionator.Database = database
ns.Changed("prices")
equal(Value().source, "auctionConfident", "the history back, the AH counts again")

local plan = ns.PlanRoute(FirstAid(1))
local money = ns.PlanMoney(plan)
equal(money.auctionSells > 0, true, "the route's sales count the AH")
equal(money.auctionSells, money.sells, "every bandage sells there")

ns.db.confidentAuction = false
ns.Changed("settings")
equal(ns.PlanMoney(ns.PlanRoute(FirstAid(1))).auctionSells, 0, "switched off, nothing counts at the AH")

-- At 30 both bandages give skill: the route makes more Linen Bandages once they sell on the AH.
local HEAVY, HEAVY_BANDAGE = 3276, 2581
c.spells[HEAVY], c.known[HEAVY] = "Heavy Linen Bandage", true
c.items[BANDAGE].sell, c.items[HEAVY_BANDAGE] = 1, { sell = 3 }
local function LinenCrafts()
	ns.db.routeTargets[129] = 60
	ns.Changed("settings")
	ns.Changed("target")
	local crafts = 0
	for _, craft in ipairs(ns.PlanRoute(FirstAid(30)).crafts) do
		if craft.recipeID == LINEN then
			crafts = crafts + craft.crafts
		end
	end
	return crafts
end
History({ 60, 60, 60, 60, 60, 60 })
local vendored = LinenCrafts()
ns.db.confidentAuction = true
local sold = LinenCrafts()
equal(sold > vendored, true, "selling Linen Bandages on the AH routes more of them")

local Model = ns.Model
if Model and Model.RouteStepCost then
	equal(Model.RouteStepCost(-5, 10, 4, 0), 30, "a vendored gain counts on the first craft only")
	equal(Model.RouteStepCost(-5, 10, 4, 0, true), -20, "a confident AH gain counts on every craft")
end

print("confident_auction_spec: ok")
