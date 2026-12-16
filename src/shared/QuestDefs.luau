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

QuestDefs.OrderedIds = { "bandit_trouble", "stolen_iron_relic", "patch_den_ceiling", "meadow_bounty" }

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
	stolen_iron_relic = {
		id = "stolen_iron_relic",
		title = "The Stolen Iron Relic",
		npcId = "captain_bram",
		targetEnemyId = "BanditKing",
		targetDisplayName = "Bandit King",
		requiredAmount = 1,
		goldReward = 140,
		expReward = 110,
		repeatable = false,
		cooldownSec = 0,
		prereqQuestId = "bandit_trouble",
		shortObjective = "Recover the stolen Iron Relic inside Bandit King's Den",
	},
	patch_den_ceiling = {
		id = "patch_den_ceiling",
		title = "Patch the Den Ceiling",
		npcId = "captain_bram",
		targetEnemyId = "PatchCeiling",
		targetDisplayName = "Ceiling Hole",
		requiredAmount = 1,
		goldReward = 120,
		expReward = 100,
		repeatable = false,
		cooldownSec = 0,
		prereqQuestId = "stolen_iron_relic",
		shortObjective = "Patch the ceiling hole in Bandit King's Den",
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
		prereqQuestId = "patch_den_ceiling",
		shortObjective = "Defeat more Thieves for Gold",
	},
} :: { [string]: QuestDef }

function QuestDefs.Get(id: string): QuestDef?
	return QuestDefs.Defs[id]
end

return QuestDefs
