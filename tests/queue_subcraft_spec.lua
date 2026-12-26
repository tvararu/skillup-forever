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

-- Skill gained before a queued craft is made leaves it queued.
local function Gain(client, rank)
	client.professions[1].rank = rank
	client.Fire("SKILL_LINES_CHANGED")
	client.Advance(0)
	return client.ns.PlanRoute(client.ns.RouteProfessions()[TAILORING])
end

local past = Gain(c, 19)
equal(Fixed(past) and Fixed(past).crafts, 7, "skill gained where a queued craft starts keeps its count")
equal(past.queued and #past.queued, 1, "and the queue's list")

-- The belt's pattern asks for skill the route has yet to reach, so other crafts lead up to it.
local LEATHERWORKING, BELT, BELT_PATTERN = 165, 1255138, 252769
local l = Client.load({ auctionator = false })
l.level = 60
l.player.faction = "Alliance"
l.professions = { { name = "Leatherworking", id = LEATHERWORKING, rank = 35, max = 150 } }
for _, recipeID in ipairs({ 2149, 2153, 2158, 2159, 2160, 2166 }) do
	l.known[recipeID] = true
end
for itemID, price in pairs({
	[2318] = 20,
	[2319] = 1,
	[2320] = 1,
	[2321] = 1,
	[4231] = 1,
	[249409] = 5,
	[249427] = 7,
	[252443] = 50,
	[BELT_PATTERN] = 300,
}) do
	l.ns.db.vendor[itemID] = price
end
l.ns.Changed("prices")
l.ns.QueueCraft(BELT, 3)
l.ns.db.routeTargets[LEATHERWORKING] = 100
l.ns.Changed("target")
local function Leather(rank)
	l.professions[1].rank = rank
	l.Fire("SKILL_LINES_CHANGED")
	l.Advance(0)
	return l.ns.PlanRoute(l.ns.RouteProfessions()[LEATHERWORKING])
end
equal(Fixed(Leather(35)).from, 60, "the belts wait for their pattern")
for _, rank in ipairs({ 36, 45, 59, 60, 61 }) do
	local at = Leather(rank)
	local label = " at " .. rank
	equal(Fixed(at) and Fixed(at).recipeID, BELT, "the belt stays queued" .. label)
	equal(Fixed(at).crafts, 3, "for its count" .. label)
	equal(Fixed(at).from, math.max(rank, 60), "where it can be made" .. label)
	equal(at.queued and at.queued[1].placed, true, "and in the queue's list" .. label)
	local fee
	for _, step in ipairs(at.training) do
		fee = step.recipeID == BELT and step.fee or fee
	end
	equal(fee, 300, "with its pattern still to buy" .. label)
	equal(at.reached, 100, "on the way to the target" .. label)
end

Client.report("queue_subcraft_spec")
