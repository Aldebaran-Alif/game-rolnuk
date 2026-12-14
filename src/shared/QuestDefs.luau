--!strict
-- Canonical Quest Definitions for Havenbrook Village Starter Loop (pilgrammed-npc-quests).
-- IDs are stable slugs; objective tracking & turn-in happen strictly server-side.

export type QuestDef = {
	id: string,
	title: string,
	npcId: string,
	targetEnemyId: string,
	targetDisplayName: string,
	requiredAmount: number,
	goldReward: number,
	expReward: number,
	repeatable: boolean,
	cooldownSec: number,
	prereqQuestId: string?,
	rewardWeaponChoices: { string }?,
	shortObjective: string, -- <= 8 words for young player accessibility
}

local QuestDefs = {}

QuestDefs.OrderedIds = { "bandit_trouble", "meadow_bounty" }

QuestDefs.Defs = {
	bandit_trouble = {
		id = "bandit_trouble",
		title = "Bandit Trouble",
		npcId = "captain_bram",
		targetEnemyId = "Thief",
		targetDisplayName = "Thief",
		requiredAmount = 5,
		goldReward = 150,
		expReward = 90,
		repeatable = false,
		cooldownSec = 0,
		prereqQuestId = nil,
		rewardWeaponChoices = { "MagicBranch", "IronSword", "Handwraps" },
		shortObjective = "Defeat Thieves in Bandit Meadows",
	},
	meadow_bounty = {
		id = "meadow_bounty",
		title = "Meadow Bounty",
		npcId = "captain_bram",
		targetEnemyId = "Thief",
		targetDisplayName = "Thief",
		requiredAmount = 5,
		goldReward = 120,
		expReward = 75,
		repeatable = true,
		cooldownSec = 5,
		prereqQuestId = "bandit_trouble",
		shortObjective = "Defeat more Thieves for Gold",
	},
} :: { [string]: QuestDef }

function QuestDefs.Get(id: string): QuestDef?
	return QuestDefs.Defs[id]
end

return QuestDefs
