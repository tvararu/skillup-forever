-- Run from the repository root: luajit tests/queue_subcraft_spec.lua
-- Queued crafts beside upstream's sub-craft credit, output reuse and unpaid-fee pruning.
local Client = dofile("tests/client.lua")
local equal = Client.equal

local TAILORING = 197
local LINEN, THREAD, BLEACH = 2589, 2320, 2324
local BOLT, BAG = 2963, 3755

local function Tailoring(skill, target, queue)
	local c = Client.load({ auctionator = false, saved = { vendor = { [LINEN] = 20, [THREAD] = 10, [BLEACH] = 20 } } })
	c.level = 60
	c.professions = { { name = "Tailoring", id = TAILORING, rank = skill, max = 150 } }
	local ns = c.ns
	c.spells[BOLT], c.spells[BAG] = "Bolt of Linen Cloth", "Linen Bag"
	c.known[BOLT], c.known[BAG] = true, true
	for recipeID, recipe in pairs(ns.RecipeData) do
		if recipe.skillLine == TAILORING and recipeID ~= BOLT and recipeID ~= BAG then
			ns.SetSkipped(recipeID, true)
		end
	end
	for recipeID, count in pairs(queue) do
		ns.QueueCraft(recipeID, count)
	end
	ns.db.routeTargets[TAILORING] = target
	ns.Changed("target")
	return c, ns.PlanRoute(ns.RouteProfessions()[TAILORING])
end

local function Fixed(plan)
	for _, craft in ipairs(plan.crafts) do
		if craft.fixed then
			return craft
		end
	end
end

local _, bags = Tailoring(18, 43, { [BAG] = 7 })
equal(Fixed(bags).recipeID, BAG, "the queued bags are on the route")
equal(Fixed(bags).crafts, 7, "sub-craft credit leaves their count alone")
equal(Fixed(bags).subcraftSkill, nil, "and credits them nothing")
equal(bags.reached, 43, "the route still reaches its target")
equal(bags.completion >= 0.95, true, "at the route's confidence")

local _, bolts = Tailoring(18, 43, { [BOLT] = 30 })
equal(Fixed(bolts).recipeID, BOLT, "the queued bolts are on the route")
equal(Fixed(bolts).crafts, 30, "for their queued count")
equal(Fixed(bolts).reused, nil, "no later step draws on them")

local c, kept = Tailoring(18, 43, { [BAG] = 7 })
local ns = c.ns
c.bags[LINEN] = 4
c.Fire("BAG_UPDATE_DELAYED")
c.Advance(0)
kept = ns.PlanRoute(ns.RouteProfessions()[TAILORING])
equal(Fixed(kept) and Fixed(kept).crafts, 7, "a bag change keeps the queued count")
equal(kept.queued and #kept.queued, 1, "and the queue's list")

Client.report("queue_subcraft_spec")
