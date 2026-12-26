-- Run from the repository root: luajit tests/fixed_plan_spec.lua
-- A fixed route keeps its recipes, order and counts until the player presses Replan, and a /reload keeps it too.
local Client = dofile("tests/client.lua")
local equal = Client.equal

local SKILL = 165
local FIRST, SECOND, CHEAP, EXTRA = 8101, 8102, 8103, 8104
local FIRST_MAT, SECOND_MAT, CHEAP_MAT, EXTRA_MAT = 8201, 8202, 8203, 8204

local function Data()
	local function Recipe(item)
		return { skillLine = SKILL, reagents = { { itemID = item, quantity = 1 } } }
	end
	return {
		Thresholds = {
			[FIRST] = { 1, 20, 21, 22 },
			[SECOND] = { 20, 60, 70, 80 },
			[CHEAP] = { 1, 60, 70, 80 },
			[EXTRA] = { 1, 60, 70, 80 },
		},
		RecipeData = {
			[FIRST] = Recipe(FIRST_MAT),
			[SECOND] = Recipe(SECOND_MAT),
			[CHEAP] = Recipe(CHEAP_MAT),
			[EXTRA] = Recipe(EXTRA_MAT),
		},
		TrainerFees = {},
		TrainerRanks = {},
		RankBooks = {},
		RankQuests = {},
		ItemSellPrices = {},
		GatheredBy = {},
		ProfessionTrainers = {},
		VendorPrices = {},
	}
end

local function Load(saved)
	local c = Client.load({ auctionator = false, saved = saved, data = Data() })
	c.professions = { { name = "Leatherworking", id = SKILL, rank = 1, max = 75 } }
	c.known[FIRST], c.known[SECOND], c.known[EXTRA] = true, true, true
	for _, item in ipairs({ FIRST_MAT, SECOND_MAT, CHEAP_MAT, EXTRA_MAT }) do
		c.items[item] = { sell = 1 }
	end
	return c
end

local saved = {
	fixedPlan = true,
	routeTargets = { [SKILL] = 50 },
	craftValue = "none",
	vendor = { [FIRST_MAT] = 10, [SECOND_MAT] = 12, [CHEAP_MAT] = 2, [EXTRA_MAT] = 500 },
}
local c = Load(saved)
local ns = c.ns

local function Plan()
	return ns.PlanRoute(ns.RouteProfessions()[SKILL])
end
local function Outdated()
	return ns.PlanOutdated(ns.RouteProfessions()[SKILL])
end
local function Steps(plan)
	local parts = {}
	for index, craft in ipairs(plan.crafts) do
		parts[index] = string.format("%d %d-%d x%d", craft.recipeID, craft.from, craft.to, craft.crafts)
	end
	return table.concat(parts, ", ")
end
local function Skill(rank)
	c.professions[1].rank = rank
	c.Fire("SKILL_LINES_CHANGED")
	c.Advance(0)
end
local function Queued(plan)
	for _, craft in ipairs(plan.crafts) do
		if craft.fixed then
			return craft.crafts
		end
	end
end

local started = Steps(Plan())
equal(#Plan().crafts, 2, "the route is made of the two recipes")
equal(Outdated(), false, "and is up to date")

ns.db.vendor[FIRST_MAT], ns.db.vendor[SECOND_MAT] = 900, 900
ns.Changed("prices")
equal(Steps(Plan()), started, "a price move leaves it")
c.known[CHEAP] = true
ns.Changed("recipes")
equal(Steps(Plan()), started, "a cheaper recipe learned leaves it")
ns.Changed("settings")
ns.Changed("replan")
equal(Steps(Plan()), started, "a setting, or a replan nobody pressed, leaves it")
c.level = (c.level or 1) + 1
c.Fire("PLAYER_LEVEL_UP")
equal(Steps(Plan()), started, "a level gained leaves it")
ns.db.vendor[SECOND_MAT] = nil
ns.Changed("prices")
equal(Steps(Plan()), started, "a reagent that lost its price leaves it")
ns.db.vendor[SECOND_MAT] = 900
ns.Changed("prices")
equal(Outdated(), false, "none of that asks for a replan")

local later = Plan().crafts[2]
local count, from = later.crafts, later.from
Skill(10)
equal(Plan().crafts[1].from, 10, "the step under way follows the skill")
equal(Plan().crafts[2].crafts, count, "and the next step keeps its count")
Skill(from + 5)
equal(#Plan().crafts, 1, "a step passed drops off")
equal(Plan().crafts[1].recipeID, SECOND, "the rest is as planned")
equal(Plan().crafts[1].crafts < count, true, "and counts down")

local before = Steps(Plan())
ns.QueueCraft(EXTRA, 3)
equal(Steps(Plan()), before, "a queued recipe waits for Replan")
equal(Plan().queued[1].waiting, true, "and says so")
equal(Outdated(), true, "Replan has something to do")

ns.ReplanSkillLine(SKILL)
local replanned = Plan()
equal(Queued(replanned), 3, "Replan places it")
equal(replanned.crafts[1].recipeID == CHEAP or replanned.crafts[2].recipeID == CHEAP, true, "at today's prices")
equal(Outdated(), false, "and is up to date again")
ns.CraftedQueued(EXTRA)
equal(Queued(Plan()), 2, "a queued craft made counts down")
equal(Outdated(), false, "without asking for a replan")

ns.db.routeTargets[SKILL] = 60
ns.Changed("target")
equal(Plan().target, 50, "another target waits for Replan")
equal(Outdated(), true, "which is flagged")
ns.db.routeTargets[SKILL] = 50
ns.Changed("target")

local kept, rank = Steps(Plan()), c.professions[1].rank
local again = Load(ns.db)
again.known[CHEAP] = true
again.professions[1].rank = rank
again.ns.db.vendor[CHEAP_MAT] = 5000
c, ns = again, again.ns
equal(Steps(Plan()), kept, "a reload keeps the route")

ns.ClearQueue()
Skill(50)
equal(Plan().finished, true, "a walked route waits for Replan")
equal(#Plan().steps, 0, "with no steps left")
equal(Outdated(), true, "which is flagged")
ns.ReplanSkillLine(SKILL)
equal(#Plan().crafts > 0, true, "Replan plans the next one")

Skill(1)
ns.ReplanSkillLine(SKILL)
Plan()
c.professions[1].rank = 40
c.Fire("SKILL_LINES_CHANGED")
ns.ReplanSkillLine(SKILL)
Plan()
c.professions[1].rank = 5
c.Fire("SKILL_LINES_CHANGED")
equal(Plan().crafts[1].from, 5, "a profession learned again is planned afresh")

Client.report("fixed_plan_spec")
