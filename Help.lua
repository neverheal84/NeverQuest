-- NeverQuest help: an in-game guide to every feature, a full command list and troubleshooting.
-- /nq help opens it, /nq help <topic> jumps to a topic, /nq commands lists commands in chat.

local ADDON, ns = ...
local Help = {}
ns.Help = Help

local W, H, LIST_W = 680, 548, 170
local Y = "|cffffd100"   -- heading color
local E = "|r"

local function Lines(...) return table.concat({ ... }, "\n") end

Help.TOPICS = {
	{ key = "start", title = "Getting started", text = function() return Lines(
		Y .. "Getting started" .. E,
		"",
		"NeverQuest plans your leveling route, points the way and tracks your quests. Most of it works the moment you log in:",
		"",
		"  1. Open the main window with " .. Y .. "/nq" .. E .. " or the minimap button.",
		"  2. The " .. Y .. "Guide" .. E .. " tab shows your best next steps. The arrow follows the top one.",
		"  3. Accept quests as usual. The guide plans one short route through them.",
		"  4. The tracker on the right lists your quests in the order you'll do them.",
		"",
		Y .. "Setup wizard" .. E .. ": " .. Y .. "/nq setup" .. E .. " walks through the main settings in a few steps.",
		Y .. "Options" .. E .. ": " .. Y .. "/nq options" .. E .. ", the Options button, or Esc > Options > AddOns > NeverQuest. Type in the search box to find any setting. Almost every feature can be turned off.",
		Y .. "Tooltips" .. E .. ": hover rows, pins and buttons for details and what clicks do.",
		Y .. "Discord" .. E .. ": the Discord button at the top of the main window, or " .. Y .. "/nq discord" .. E ..
			", gives you a link you can copy. Bug reports, help and suggestions each have a channel.",
		"",
		"Pick a topic on the left to learn more.")
	end },
	{ key = "guide", title = "Guide and route", text = function() return Lines(
		Y .. "The guide" .. E,
		"The Guide tab always shows your best next move. Steps are objectives, turn-ins, quest pickups and tips such as \"Time to move on\".",
		"",
		Y .. "Route planner" .. E,
		"Your objectives, turn-ins and nearby pickups are put into one short route so you don't walk back and forth. Quests worth too little XP for the trip wait for later, while a worthwhile quest right on the way is done on the same visit. Quests more than 3 levels above you wait until you're within 3 levels (the guide lists them for later with the level they open at); finished ones are handed in whatever their level. Stops are put in the shortest order that keeps every turn-in after its objective. Quests ready to hand in where you stand (anywhere in town when you're in a town or city) are handed in before you leave, unless you're working on an objective close by, and a turn-in the route passes is handed in the first time by, not on a later visit. Distances are walks over real ground where the zone's terrain is known (cliffs, deep water, the way round a mountain), not straight lines, and the map line follows them (/nq paths). The time and XP it plans with are your own: it watches how long a kill, an item and an object take you (gathering stops included) and what your kills give, and uses those once it has seen a few (/nq pace). Quests worth taking that are on offer where you stand are picked up before you leave, and a quest giver the route passes is visited the first time by. As you move, the order changes when another one saves 20 seconds or more, but not over a few yards, and a stop you were sent away from isn't gone back to until your quests change, so the arrow doesn't flip back and forth. The \"Route:\" row shows the trip's time, XP and XP per hour; " .. Y .. "/nq route" .. E .. " lists it in chat.",
		"",
		Y .. "Quest chains" .. E,
		"Quests that open follow-ups count for more, so chains you start get finished. Steps show \"chain: Name 3/7\".",
		"",
		Y .. "Clicking steps" .. E,
		"  Click: point the arrow at it.",
		"  Right-click: a menu with Skip, Not now, Drop, Go back for it and Open in quest log.",
		"  Shift+click: link the quest in chat.",
		"",
		Y .. "Why a step is there, and what was left out" .. E,
		"Hover a step or the arrow to see why the route sends you there. Click the route line (\"Route: 9 stops\") for the quests it leaves out and the reason; click one there to put it on the route anyway.",
		"",
		Y .. "Not now" .. E,
		"The Not now button (or " .. Y .. "/nq later" .. E .. ") sets the quest the arrow is on aside for 30 minutes, or until you leave the zone. It comes back by itself; " .. Y .. "/nq later back" .. E .. " brings it back sooner.",
		"",
		Y .. "A step that's wrong" .. E,
		"Wrong step? (or " .. Y .. "/nq wrong" .. E .. ") copies a report with everything that decided the step. Paste it in #bug-reports on Discord and add what you expected.",
		"",
		Y .. "Skipping and going back" .. E,
		"The Skip button (or " .. Y .. "/nq skip" .. E .. ") skips the quest the arrow is on. Skipped quests, quests you drop and quests you leave open in zones you've moved on from all go on your " .. Y .. "missed list" .. E .. ": the Quests tab > Missed, or " .. Y .. "/nq missed" .. E .. ". Pick one there and choose Go back for it, and the route sends you there first. Gray quests show too when you tick Gray.",
		"",
		Y .. "Grab and drop" .. E,
		"Pickups go on the route when they're worth the walk, valued by how much XP the quest gives and how long its objectives take. In the Optimized style the guide also says which quests in your log aren't worth finishing (too slow, gone gray, in a zone you've outleveled, or needing a group); " .. Y .. "/nq drop" .. E .. " lists them. Class, profession and dungeon quests and long chains are never suggested.",
		"",
		Y .. "Holiday guides" .. E,
		"Guides tab > " .. Y .. "Holiday quests..." .. E .. " (or " .. Y .. "/nq holiday" .. E .. "): pick a holiday and its quests load as a guide, nearest first, each part of a chain after the one before. Quests you can hand in again and again are listed at their givers; quests picked up inside a dungeon or from an item are noted at the end. Choosing one also shows its quests on the maps whatever the date, for when the game has the holiday running and NeverQuest's calendar doesn't. " .. Y .. "Live guide" .. E .. " in the Guides tab (or " .. Y .. "/nq holiday off" .. E .. ") goes back. The guides are made from QuestieDB's quests.",
		"",
		Y .. "Recorded guides" .. E,
		Y .. "/nq record Name" .. E .. " records your route; " .. Y .. "/nq stop" .. E .. " saves it. Replay it on alts from the Guides tab, and share it with Export and Import.")
	end },
	{ key = "plan", title = "Leveling styles", text = function() return Lines(
		Y .. "Two leveling styles" .. E,
		"  " .. Y .. "Optimized 1-60" .. E .. ": at every level the guide picks the zone with the most XP per hour from the quests you can take there, travel included, and stays until another zone is clearly better. Your 1-60 plan's zones get a small edge and take over when the data is thin. Slow quests are left out and you're told which to drop.",
		"  " .. Y .. "Zone by zone" .. E .. ": the completionist way. Every quest in a zone goes on the route, gray ones too, and nothing is left out for being slow. You move on when the zone is done, or when you're four levels past it, to the best zone from where you are.",
		"",
		Y .. "It follows you" .. E,
		"Go somewhere the plan didn't say (another race's starting zone, the Barrens instead of Silverpine, a boat to the other continent) and the guide works from there: it stays while that zone has quests for you, then picks the next zone from where you are. Your plan is a tiebreaker, not a leash.",
		"",
		Y .. "/nq zones" .. E .. " lists the zones that fit your level by XP per hour. Both halves can be switched off under Options > Guide & Routes.",
		"",
		"Switch with " .. Y .. "/nq style" .. E .. ", the style button in the plan view, or Options > Guide & Routes.",
		"",
		Y .. "The 1-60 plan" .. E,
		Y .. "/nq plan" .. E .. " (or the 1-60 plan button) shows your route leg by leg with class quests, talents, riding, dual spec and dungeon windows. Browse any race and class with the Race and Class buttons; Mine goes back to yours.",
		"",
		"The Optimized routes are worked out from QuestieDB's quest data: every quest your race can take was levelled 1-60 in a simulator, and the route is the order of zones and level windows that kept you questing with the least time spent with nothing to do. Every leg is at least two levels in a zone that fits them.",
		"",
		"Quests in the zones your plan wants count for more, and a \"Time to move on\" or \"Zone done\" step points the arrow at the next zone.",
		"",
		Y .. "Dungeon quests" .. E,
		"With \"Get dungeon quests and their pre-quests first\" on (Options > Guide & Routes, or the setup wizard), the route picks up the quests for each dungeon you've ticked a couple of levels before its window. A quest that isn't open to you yet sends you to the first quest of the chain that opens it. These count for a lot more on the route than ordinary quests, and the steps say what they're for (\"pre-quest for Red Silk Bandanas (The Deadmines)\"). Dungeon quests in your log wait for the dungeon instead of sending you to its entrance alone.",
		"Choose dungeons with " .. Y .. "/nq dungeons pick" .. E .. ", the Choose dungeons button in Options, or the wizard page. " .. Y .. "/nq dungeons list" .. E .. " lists them in chat with what's waiting, and " .. Y .. "/nq dungeons <name>" .. E .. " ticks or unticks one.",
		"",
		Y .. "The Dungeons window" .. E,
		Y .. "/nq dungeons" .. E .. " (or the minimap button's menu, or Quests tab > Show > Dungeon quests) opens it. On the left, every dungeon near your level, or all of them, each with a tick: ticked dungeons have their quests gathered by the route. Click a dungeon to see its quests on the right: who gives each one and where, the earlier quest that opens it, or whether it's in your log, opens at a later level, or is done.",
		"Tick a quest to go and get it now: it goes on your route like a quest you went back for, whatever level the dungeon is. Get all does that for the whole dungeon, and Entrance points the arrow at it. Click a quest to point the arrow at its giver (one in your log points at the entrance); right-click to skip it or open it in your quest log.",
		"",
		Y .. "Instance keys" .. E,
		"The keys a quest gives you (Shadowforge Key, Scepter of Celebras, Krol'dok Compound Key, Skeleton Key, Seal of Ascension) are gathered from each key's level, ahead of other quests: the quest that gives it, or the first open quest of its chain. Quests that lead to a key say so in the guide. The Dungeons window lists them first under Instance keys, with a tick each to go and get it now. To switch it off, untick " .. Y .. "Get instance keys first" .. E .. " (Options > Guide & Routes, or the setup wizard), the Instance keys tick in the Dungeons window, or use " .. Y .. "/nq dungeons keys" .. E .. "; it works apart from dungeon quests. Keys that only drop inside a dungeon aren't on the list.")
	end },
	{ key = "arrow", title = "Arrow and waypoints", text = function() return Lines(
		Y .. "Waypoint arrow" .. E,
		"Points at the guide's top step, your own waypoints (they come first), or your corpse after you release. It shows distance, how long it takes and coordinates, and when a target needs a special path it says what to do (enter a cave, take a tunnel, fly).",
		"Where the ground is known it walks you round ridges, cliffs and lakes instead of pointing straight over them. A target in another zone: it leads to the way out of your zone that makes the shortest walk (a road, a pass, a tunnel), then on through the next zone, and says so (\"Walk to Riverglades\", \"Take the tunnel to Searing Gorge\"). It flies you instead when you know the flight masters at both ends and flying is clearly faster. The ways between zones were worked out from the game's terrain; islands and the insides of cities are still straight lines.",
		"It follows the exact way on foot, corner by corner: round buildings, fences, walls, rocks and cliffs, in towns and cities too. Where the way goes off a ledge or down a steep side of 4 yards or more it says \"jump down ahead\" as you come up to it (no single fall is over 13 yards). " .. Y .. "/nq mesh jumps" .. E .. " keeps it to ways you can walk; " .. Y .. "/nq mesh off" .. E .. " goes back to the coarser lines. Lifts, boats, zeppelins and the tram are not part of the walk.",
		"Times are at your speed: on foot, and mounted too when you have a mount and it saves time. On a flight leg it adds the flight, and the \"then:\" line has the whole trip. Every flight you take is timed and counted down from then on; ~ means an estimate. " .. Y .. "/nq flights" .. E .. " lists the timed ones.",
		"The arrow itself is NeverQuest's own art, drawn well above the size it shows at, so it stays clean at any size and at every angle. Four sizes under Options > Display & Maps, and the whole panel scales separately under Scale & Text.",
		"",
		"  Right-click: clear the current waypoint.  Shift+right-click: clear all.  Drag: move it.",
		"",
		Y .. "Waypoints" .. E,
		"  " .. Y .. "/way 45.2 63.8 Innkeeper" .. E .. "  in your zone",
		"  " .. Y .. "/way Westfall 52 30" .. E .. "  in another zone",
		"  " .. Y .. "/way list" .. E .. ", " .. Y .. "clear" .. E .. ", " .. Y .. "next" .. E .. ", " .. Y .. "closest" .. E .. ", " .. Y .. "here" .. E,
		"  Alt+click the world map to drop a waypoint. Blizzard's own map pin (Ctrl+click) is followed too.",
		"",
		"If another addon owns /way, use " .. Y .. "/nqway" .. E .. ".")
	end },
	{ key = "maps", title = "Maps and spawns", text = function() return Lines(
		Y .. "World map" .. E,
		"Your waypoints, numbered, and a route preview of the guide's next steps joined by a line. The line goes through every stop on the route in order; turn-ins for quests you haven't finished yet are small unnumbered markers on it. The line and its thickness are under Options > Display & Maps.",
		"Between stops in your zone the line follows the exact way on foot (Options > Display & Maps > " .. Y .. "Exact lines round buildings, rocks and cliffs" .. E .. ", on by default). Where two floors lie over each other on one map, which one a spot is on can be a guess.",
		"",
		Y .. "Quest givers" .. E,
		"Quests you can pick up show on the world map with their level in the difficulty color (green, yellow, orange). Open another zone to plan ahead. Click one for a waypoint.",
		"Hover any quest icon on either map for the quest's name and level. Dungeon, raid, elite, group and PvP quests say so; ordinary ones show nothing more.",
		"",
		Y .. "Spawns and objectives" .. E,
		"NeverQuest learns as you play: where quest mobs died, what dropped quest items, and where explore objectives ticked over. Colored dots on the world map show the spots for your open objectives; hover one for details. The guide sends you to known spots and tours them.",
		"With QuestieDB, the dots also show where your open objectives' mobs are, which mobs and objects drop your quest items, and which objects to use, before you've been there (they say \"From QuestieDB\"; spots you learn yourself replace them).",
		"The minimap shows tiny dots for your quests' spots (and your own marks), known quests near you, and NeverQuest's pins, small. All on by default. Sizes: Options > Scale & Text > Minimap pins.",
		"",
		Y .. "Marking spots" .. E,
		"  Alt+right-click the world map to mark a spawn, an objective, a mob by name or a note.",
		"  Hover a spawn dot: the first line says what it is (quest mob, drops something you need, quest object, rare) and its level if NeverQuest saw it, then the quests it belongs to and how often you've seen it there.",
		"  Dots for mobs far below you are hidden, so an old zone isn't buried under spots you've outgrown. Anything a quest in your log points at always shows, whatever its level.",
		"",
		Y .. "Nameplates and tooltips" .. E,
		"Every mob your quests want gets a small icon on its nameplate: a sword to kill, a bag when it drops something you need, and a skull on the one the guide is sending you at, with your count underneath. They are drawn on your screen only (the game no longer lets addons place raid markers) and need enemy nameplates showing. Hover a mob NeverQuest has learned as a drop source and its tooltip says which quest and how far along; in a party it shows everyone's progress. Items say which quest wants them. Options > Display & Maps and Options > NeverQuest > Tooltips.",
		"  " .. Y .. "/nq mark" .. E .. " marks your target's spawn where you stand; " .. Y .. "/nq mapnote" .. E .. " leaves a note.",
		"  Right-click a spot to set a waypoint or forget it; Shift+click removes a mark.",
		"",
		Y .. "/nq spawns" .. E .. " shows a summary; " .. Y .. "/nq spawns export" .. E .. " and " .. Y .. "import" .. E .. " share everything as text.")
	end },
	{ key = "explore", title = "Exploring the world", text = function() return Lines(
		Y .. "The Explore achievements" .. E,
		"WoW Forever counts exploring with achievements: discover every area of a zone for its Explore achievement, every zone of a continent for Explore Eastern Kingdoms (23 zones) or Explore Kalimdor (20), both for Explore Azeroth, and having a character with that earns the Legacy challenge Explorer for your account. It all has to be done on one character.",
		"",
		Y .. "The exploring window" .. E .. " (" .. Y .. "/nq explore" .. E .. ", the minimap button's menu, the Quests tab's Show menu, or a key under Key Bindings > AddOns)",
		"  Every zone the achievements count, under its continent, with how many of its areas you've found (a check once it's done). Click a zone to see its areas: the ones left first, with their level, then the ones you've found.",
		"  Click an area to point the arrow at it. " .. Y .. "Point the arrow" .. E .. " picks the zone's nearest area left. " .. Y .. "Explore this zone" .. E .. " has the guide take you there, through every area left, then on to the nearest zone with areas left.",
		"  At the bottom: the guide's help (below) and the map pins.",
		"",
		Y .. "Help from the guide" .. E .. " (off until you switch it on: the exploring window, Options > Guide & Routes > Exploration, or " .. Y .. "/nq explore way" .. E .. ")",
		"  " .. Y .. "On the way" .. E .. ": an area you haven't found that's close to the way to your next step goes into the guide just before that step, and the arrow takes you through it. One near you goes right after your next step. The rest of the zone waits in a line at the bottom of the guide: click it for the nearest.",
		"  " .. Y .. "Every area in this zone first" .. E .. " (" .. Y .. "/nq explore zone" .. E .. "): every area left where you are comes before your quests, in a walking order that saves backtracking, and then the nearest zone with areas left. Zones well above your level come last.",
		"  On the way leaves out areas you'd rather not stroll into: the other faction's capital (its guards attack you) and areas more than five levels above you. They still show on the maps, and they're in the list for the zone.",
		"",
		Y .. "On the maps" .. E,
		"Each area you haven't found shows as a compass on the world map, and near you on the minimap. Hover one for its name and how the zone is coming along; click it to point the arrow there. Options > Guide & Routes > Undiscovered areas on the maps hides them.",
		"",
		Y .. "/nq explore status" .. E .. " says in chat how many areas of your zone you've found and names the ones left, and how many zones of each continent are done. " .. Y .. "/nq explore list" .. E .. " names the zones left; " .. Y .. "/nq explore off" .. E .. " switches the guide's help off.",
		"",
		"How NeverQuest knows what you've found: from the achievement itself where the game tells addons, from the world map's fog (what it has revealed), and from the areas it has seen you stand in. Where each area is comes from the game's own map data, the ground of each area, so the arrow takes you inside it, not just near it.",
		"Discovering an area gives XP too, more for higher areas.")
	end },
	{ key = "tracker", title = "Quest tracker", text = function() return Lines(
		Y .. "Quest tracker" .. E,
		"Lists your quests on the right side of the screen, grouped by zone (your zone first) and numbered in the order the guide will do them. Each quest shows level, distance, objectives, who to turn it in to, its chain and party progress.",
		"",
		"  Click a quest: point the arrow at it.  Shift+click: link it in chat.",
		"  Right-click a quest: point the arrow, open it in the quest log, show it on the map, link it, share it with your party, abandon it, pin it, skip it or hide it.",
		"  Click a zone header: fold it up. The tracker shrinks up towards its top edge.",
		"  Right-click the tracker header: sorting and quick options. Drag the header to move it.",
		"  Drag the bottom corner to size it. It lists every quest and scrolls (mouse wheel) when they don't all fit.",
		"",
		Y .. "Blizzard's quest list" .. E,
		"By default it's emptied while NeverQuest's tracker shows. You can keep it in NeverQuest's order or leave it alone instead (Options > Tracker). " .. Y .. "/nq tracker" .. E .. " shows or hides the tracker.",
		"While it's emptied, NeverQuest also turns off the game's automatic quest watching and parks Blizzard's tracker frame out of sight, because emptying the list alone doesn't stop the game showing that frame again each time you accept or finish a quest. Both are undone the moment you stop hiding the list, and neither is ever changed during combat. If you want Blizzard's bonus objectives or scenario text visible, turn off \"Also keep Blizzard's tracker frame out of sight\" under Options > Tracker.")
	end },
	{ key = "drops", title = "Drops window", text = function() return Lines(
		Y .. "Drops window" .. E,
		"A second, smaller window for the things you still have to collect: quest item drops and anything you pick up off the ground. Each one shows the item, how many you have of how many you need, and under it the mobs you have seen it drop from with the distance to the nearest one NeverQuest knows about. Mobs you only have to kill stay with the TARGET button; this window is for what you are short of.",
		"",
		"  Click an item: point the arrow at the nearest spot you know.",
		"  Shift+click: put the item in chat.",
		"  Right-click an item: point the arrow, link it, or forget its spots.",
		"  Right-click the header: sorting, the source line, lock and hide. Drag the header to move it.",
		"",
		"It's off until you turn it on, with " .. Y .. "/nq drops" .. E .. ", the key binding, or Options > Tracker > Drops window. " .. Y .. "/nq drops list" .. E .. " prints the same list in chat.",
		"",
		"The drop sources are yours, not a shipped database: a mob is listed once you have earned credit from it, so a brand new item shows nothing until the first one drops for you.")
	end },
	{ key = "raids", title = "Raid attunements", text = function() return Lines(
		Y .. "Raid attunements" .. E,
		"The Raids tab (" .. Y .. "/nq raids" .. E .. ") lists every step of the Onyxia's Lair attunement for your faction: who gives it, where, what to do, and whether you need a group or a dungeon.",
		"",
		"  Steps tick off as you play: finished quests, turn-ins, the quest you're on, or the amulet in your bags.",
		"  Right-click a step to mark it done or not done yourself.",
		"  Click the raid row to follow it: its next step joins your guide (first once you're at the level cap).",
		"  \"Show Horde/Alliance\" browses the other faction's chain.",
		"",
		"The Barrow Deeps and Hyjal Summit need no attunement. Raid details may change as the raids open; right-click a step if it ticks off wrongly.")
	end },
	{ key = "class", title = "Class quests", text = function() return Lines(
		Y .. "Class quests" .. E,
		"The Class tab (" .. Y .. "/nq class" .. E .. ") gathers the quests only your class gets.",
		"",
		"  At the top: any class quests in your quest log right now, read from the game. Click one to point the arrow at it. Quests Forever has added for your class show here too.",
		"  Below: a checklist of what your class has coming and at which level, what each one gives you and where it starts. Rows you have the level for say \"now\". Click a row to tick it off, and again to untick it.",
		"",
		"Every class also gets a quest at 50 that sends it into the Sunken Temple for a pick of three rare items.",
		"",
		Y .. "Profession quests" .. E,
		"The Professions button at the bottom of the tab (" .. Y .. "/nq professions" .. E .. ") lists the places a profession waits on a quest instead of a trainer: Artisan First Aid, Cooking and Fishing, the blacksmithing, leatherworking and engineering paths, and smelting dark iron. Each row shows the skill it needs against the skill you have, and says \"now\" when you have both the skill and the level. Only your own professions are listed unless you turn that off.",
		"",
		"Both sections are options under Options > Guide & Routes. Turn one off and the tab keeps the other; turn both off and the tab is removed.",
		"The checklist is written for this addon from how the classes work. Your trainer is the authority: if Forever has moved something, the quest your trainer offers is the one to follow.")
	end },
	{ key = "party", title = "Playing in a group", text = function() return Lines(
		Y .. "Party view" .. E,
		"In a party, the tracker opens with a Party section: a line for each member (how many quests you share, how many they've finished, how far away they are), quests ready to hand in together, quests they need that you can help with (\"Help:\") and quests they're on that you lack (\"They're on:\"). Click a member to point the arrow at them, click a Help line to point it at the work, click the Party header to fold it.",
		"Members without NeverQuest are included too: the game says which of your quests and nearby offers they're on, though not how far along.",
		"",
		Y .. "Party alerts" .. E,
		"A short line in your chat (with a sound) when a party member finishes an objective of a quest you share, is ready to hand one in, or when everyone is ready to hand in together. Only you see these. On by default.",
		"To turn them off: right-click the tracker's Party header, or " .. Y .. "/nq party alerts off" .. E .. " (" .. Y .. "/nq party sound off" .. E .. " for just the sound).",
		"",
		Y .. "Map help" .. E,
		"Party icons on the minimap and the zoomed-in world map mark where the work is for quests your party still needs and you can help with. Click one to point the arrow there.",
		"",
		Y .. "Party sync" .. E,
		"Party members who also run NeverQuest see each other's progress on shared quests, which objectives are done, and spawn spots one of you learns show up for the other.",
		"Switches for all of this: Options > NeverQuest > Party, right-click the tracker's Party header, or " .. Y .. "/nq party" .. E .. ".",
		"",
		Y .. "Party catch-up" .. E,
		"The guide and route adapt so everyone keeps up: shared quests first, turn-ins wait while someone still needs that quest (with a \"Help\" step back to its objective), quests a party member is on count for more, and zones are picked for the lowest level in the party. \"Share with your party\" rows share a quest when clicked.",
		"",
		Y .. "Party announcements" .. E,
		"Your group hears about finished objectives, quests ready to turn in and raid attunement steps in party chat. Turn-ins can be added; every type has its own switch under Options.",
		"  " .. Y .. "/nq announce off" .. E .. " / " .. Y .. "on" .. E .. "  all of them",
		"  " .. Y .. "/nq announce test" .. E .. "  send a test line")
	end },
	{ key = "buttons", title = "Buttons, XP and journal", text = function() return Lines(
		Y .. "Quest item bar" .. E,
		"Usable quest items for your next steps, with cooldowns. Keybindable.",
		"",
		Y .. "Target button" .. E,
		"Targets the NPC or mob for your next step. NPC names are learned from your quest conversations. The TARGET button on the quest item bar is off by default: turn it on under Options > Display & Maps > Buttons, or with " .. Y .. "/nq buttons target" .. E .. ". The key binding (Target next NPC or mob) works either way.",
		"",
		Y .. "XP panel" .. E,
		"XP per hour, time to level, quests or kills to level and rested XP. Right-click it to open the main window. " .. Y .. "/nq xp" .. E .. " prints the numbers in chat.",
		"",
		Y .. "Quests, Nearby and Journal tabs" .. E,
		"Quests ranks your log by XP per distance. Nearby lists quests you can pick up close by. Journal lists every quest you've turned in, and Splits compares each level's time with your fastest character.",
		"",
		Y .. "The main window" .. E,
		"Drag its bottom right corner to make it bigger or smaller; the lists show as many rows as fit. " .. Y .. "/nq reset" .. E .. " puts it back to its standard size. Buttons with a down arrow open a menu of choices.",
		"",
		Y .. "Tooltips" .. E,
		"NeverQuest's own tooltips show one line by default. Options > Display & Maps > Hover tooltips switches them off, or to every detail.")
	end },
	{ key = "automation", title = "Automation", text = function() return Lines(
		Y .. "Quests" .. E,
		"NeverQuest can accept quests and turn in finished ones for you, and pick quests in NPC dialog windows. Gray and repeatable quests are skipped by default. In a dungeon or a group, escort and event quests are left for you to accept: accepting one starts it, and the rest of the group may not have done the quest before it yet.",
		"\"Which quests\" can be set to only the ones the route will do: quests the guide plans to do, class and profession quests, quests for your chosen dungeons and attunement, and others worth their time against your route. Dungeon and raid quests wait for a group. Anything else you can still accept by hand.",
		"",
		Y .. "Quest rewards" .. E,
		"With several rewards to choose from, NeverQuest checks each one against what you're wearing, using the stats your class cares about, and marks the best with a green arrow. Chat says why (for example \"+6 Agility, +2 Stamina over your old belt\"). With no upgrade it marks the one that sells for the most. Under Options you can let it take upgrades, or always take the highest vendor value.",
		"",
		Y .. "Auto loot" .. E,
		"Takes everything from a loot window at once. Items waiting on a group roll are left alone, and bind-on-pickup items still ask you. " .. Y .. "/nq loot" .. E .. " turns it on or off.",
		"",
		Y .. "Group invites" .. E,
		"NeverQuest can accept group invites for you, and invite anyone who whispers a keyword. Accepting is off until you choose otherwise, and you can limit it to guildmates and friends rather than anyone: an invite is how someone pulls you into an instance, into a raid, or to wherever they are standing. Hold Shift to answer one yourself. " .. Y .. "/nq invites" .. E .. " sets both, or use Options > Automation.",
		"",
		Y .. "Sell junk" .. E,
		"Gray items are sold when you open a vendor, and chat says what they brought in. Changed your mind? The vendor's Buyback tab has the most recent ones. " .. Y .. "/nq junk" .. E .. " sells them now at a vendor, or tells you what they're worth anywhere else.",
		"",
		Y .. "Repairs" .. E,
		"Opening a vendor that can repair fixes all your gear and says what it cost. It can use guild funds first when your rank allows it (" .. Y .. "/nq repair guild" .. E .. "). " .. Y .. "/nq repair" .. E .. " repairs now at a vendor.",
		"",
		Y .. "Hold Shift" .. E .. " while talking to an NPC, looting, or opening a vendor to skip automation that time.")
	end },
	{ key = "upkeep", title = "Reminders and travel", text = function() return Lines(
		Y .. "Quest log full" .. E,
		"When your log is full the guide shows which quests to drop first: failed, gray, far away, or little XP for the walk. Quests ready to hand in and your attunement chain are never suggested. Talking to a quest giver with a full log says it in chat too.",
		"",
		Y .. "Supplies and bags" .. E,
		"The guide reminds you when food and water run low, when a hunter's ammo runs low, and when your bags are nearly full. With full bags it lists quest items you can safely delete because their quest is already done.",
		"",
		Y .. "Rested XP" .. E,
		"Logging out away from an inn or city gives you no rested XP. NeverQuest reminds you, and mentions your Cozy Sleeping Bag if you have one.",
		"",
		Y .. "Flight paths" .. E,
		"A guide step points you to any flight master in your zone you haven't talked to yet. Close ones go right after your next step.",
		"",
		Y .. "Hearthstone" .. E,
		"NeverQuest notes where you bind your hearthstone. When it's ready, nothing is left near you, and finished quests are handed in near your inn, the guide's first step says to hearth back, and the hearthstone appears on your quest item bar. At an inn far from your hearth spot it can suggest binding there.",
		"",
		Y .. "Updates" .. E,
		"The game gives addons no way to check the internet, so copies of NeverQuest in your guild and group tell each other which version they are (a short addon message when you log in or join a group). When someone's is newer than yours, chat says so once a session, and at each login until you update. " .. Y .. "/nq updates" .. E .. " shows the newest seen; " .. Y .. "/nq updates off" .. E .. " stops it (yours then doesn't say its version either).",
		"",
		Y .. "Session summary" .. E,
		Y .. "/nq session" .. E .. " shows time played, XP and XP per hour, levels, quests, kills, gold and deaths since you logged in.",
		"",
		Y .. "Asking for a group" .. E,
		"Ctrl-click an elite or group quest in the guide (or use its right-click menu in the tracker) to put a looking-for-group message with the quest link in your chat box. Nothing is sent until you press Enter. " .. Y .. "/nq lfg" .. E .. " does it for your next elite quest.")
	end },
	{ key = "database", title = "Quest database", text = function() return Lines(
		Y .. "What it is" .. E,
		"A list of every quest the game has shown any of your characters: name, level, zone, and where the quest giver stands. It's built only from the game itself, never copied from another addon or website. A slow background scan asks which quests each zone offers (one zone every couple of seconds, paused in combat), and quests you see or accept as you play are added too. Alts benefit from what your other characters have seen.",
		"",
		Y .. "Quests you can't take yet" .. E,
		"The zone scan only sees what the game would offer you right now, so on its own a low-level character would know almost nothing. A quest you can see tells the game which chain it belongs to, so NeverQuest asks for the names and levels of the rest of that chain, quests well above your level included. Asks are spread out and paused in combat. This is what fills the map in before you've played a zone.",
		"",
		Y .. "Where the data comes from" .. E,
		"NeverQuest's own data, and your own client always wins: what you have seen, what your other characters have seen, what your party and guild pass on, and the quest starts built into the addon, gathered the same way by NeverQuest's own scan. If one of them is wrong, the first time you walk past the real giver your own client corrects it, for good.",
		"Then QuestieDB fills in what NeverQuest hasn't seen yet. QuestieDB is the quest database the Questie team builds and keeps up to date. It's an addon of its own, installed with NeverQuest (the CurseForge app does that for you), and NeverQuest reads it without copying it: nothing from it is ever saved, exported or shared as NeverQuest's own. Thanks to the Questie team for it.",
		"A QuestieDB quest only gets a marker when this character can take it now or on level alone: not another race's or class's, not a profession quest without the profession and skill, not a part of a quest you aren't on, and not one behind an earlier quest you haven't done.",
		"",
		Y .. "QuestieDB, or build your own" .. E,
		"With QuestieDB (the default) the map is full from your first login, and each QuestieDB update reaches you through the CurseForge app. " .. Y .. "Build my own" .. E .. " leaves QuestieDB alone, even when it's installed, and goes by NeverQuest's own data only, so the map starts emptier and fills in as you play. The setup wizard asks; " .. Y .. "/nq db bundled on" .. E .. " or " .. Y .. "off" .. E .. " and the Options switch change it any time. " .. Y .. "/nq lib" .. E .. " says whether QuestieDB is in use.",
		"",
		Y .. "When QuestieDB's data is wrong" .. E,
		"NeverQuest notices and writes it down. Stand where QuestieDB puts a quest giver, and if the game, asked again, doesn't offer you that quest, the place is dropped for characters of your race and class (some quests are for certain races or classes only). Take a quest or hand it in well away from where QuestieDB said, and a note keeps where it really was. " .. Y .. "Ctrl+click" .. E .. " a known quest on the world map to say it isn't there yourself; that hides it for all your characters. QuestieDB itself is never changed.",
		"If the game later offers you the quest, the note settles itself. " .. Y .. "/nq db fixes" .. E .. " lists the notes, and they go out with " .. Y .. "/nq db export" .. E .. " (places only) so they can be reported to the Questie team.",
		"",
		Y .. "Building it from other players" .. E,
		"Quest starts pass between NeverQuest users in your party and your guild as they're learned. A guild is the useful one: fifty people at fifty levels across both factions know most of the world between them, and a new character inherits it over a few sessions. " .. Y .. "/nq db ask" .. E .. " asks your guild outright and gets a bounded answer from a few of them.",
		"Somewhere you have been yourself is never overwritten by someone else's report. Reports fill gaps and correct each other: two people agreeing on a spot outweighs one who disagrees, and the moment your own client sees the giver, that becomes the answer for good.",
		"",
		Y .. "Sharing it" .. E,
		Y .. "/nq db export" .. E .. " gives you a text string of the quest starts you know. Paste it to a friend, who imports it with " .. Y .. "/nq db import" .. E .. ", or send it in on Discord to be built into the addon for everyone. It carries quests and places only: no character names, no realm, nothing about you. " .. Y .. "/nq db share" .. E .. " turns party sharing on and off.",
		"",
		Y .. "Using it" .. E,
		"  " .. Y .. "/nq db" .. E .. "  your zone: known quests, how many are done, in your log, available, or for later levels",
		"  " .. Y .. "/nq db <name>" .. E .. "  find quests by name (or quest ID)",
		"  " .. Y .. "/nq db zone <zone>" .. E .. "  the same list for another zone",
		"  " .. Y .. "/nq db way <id>" .. E .. "  point the arrow at a quest's giver",
		"  " .. Y .. "/nq db scan" .. E .. "  scan every zone again now",
		"  " .. Y .. "/nq db export" .. E .. "  the quest starts you know, as text to share",
		"  " .. Y .. "/nq db import" .. E .. "  take in quest starts from someone else",
		"  " .. Y .. "/nq db ask" .. E .. "  ask your guild for the quest starts they know",
		"  " .. Y .. "/nq db map" .. E .. "  known quest starts on the world map, on or off",
		"  " .. Y .. "/nq db minimap" .. E .. "  known quest starts on the minimap, on or off",
		"  " .. Y .. "/nq db sources" .. E .. "  say in each known quest's map tooltip where its place came from (off for now)",
		"  " .. Y .. "/nq db bundled on|off" .. E .. "  use QuestieDB, or build your own",
		"  " .. Y .. "/nq lib" .. E .. "  whether QuestieDB is in use; " .. Y .. "/nq lib <id>" .. E .. " shows what it says about a quest and where that quest stands for this character",
		"  " .. Y .. "/nq db fixes" .. E .. "  where QuestieDB's data was wrong; " .. Y .. "undo <id>" .. E .. " brings one back, " .. Y .. "clear" .. E .. " forgets them all",
		"  " .. Y .. "/nq db ready" .. E .. "  whether anything is still running, and how much is known",
		"",
		Y .. "On the world map" .. E,
		"Quests you know about that aren't on offer to you right now show as faded markers with their level: ones that open in a few levels, or ones after an earlier quest. Click one for a waypoint, Ctrl+click one that isn't there to hide it. " .. Y .. "/nq db map" .. E .. " turns them off.",
		"",
		Y .. "Questie" .. E,
		"If you also run Questie, NeverQuest leaves quest givers and spawn spots on the maps to it, so they aren't drawn twice. Your guide, route and arrow keep working. " .. Y .. "/nq questie" .. E .. " switches this.")
	end },
	{ key = "language", title = "Language", text = function() return Lines(
		"NeverQuest speaks " .. Y .. "English, German, French, Spanish, Portuguese and Russian" .. E .. ". It follows your game's language unless you pick another.",
		"",
		"Pick one on the first page of the setup wizard (" .. Y .. "/nq setup" .. E .. "), at the top of Options > NeverQuest, or with " .. Y .. "/nq lang de" .. E .. " (also fr, es, pt, ru, en, and auto for the game's language).",
		"",
		"The guide, tracker, arrow, XP panel and windows switch at once; the settings pages and the main window's tabs after " .. Y .. "/reload" .. E .. ".",
		"Quest, NPC, item and place names stay as your game shows them: they come from the game and QuestieDB, not from NeverQuest.",
		"These help pages, /nq check and /nq report stay in English.",
		"",
		"Russian needs a game font with Cyrillic letters. On a Russian client that's always there; on another client, if you see boxes instead of letters, pick another language.",
		"",
		"Zones, dungeons and the 1-60 plans work on every client language: the plans name zones by map number, so a German or French client finds Wald von Elwynn and Forêt d'Elwynn just the same.",
		"Spotted a clumsy translation? Tell us on Discord (" .. Y .. "/nq discord" .. E .. ") with the English and what it should say.")
	end },
	{ key = "commands", title = "All commands", text = function()
		local out = { Y .. "All commands" .. E, "", "Type these in chat. " .. Y .. "/neverquest" .. E .. " works in place of " .. Y .. "/nq" .. E .. ".", "" }
		local lines = {}
		for _, line in ipairs(ns.slashHelp) do table.insert(lines, line) end
		table.sort(lines)
		for _, line in ipairs(lines) do
			local cmd, what = line:match("^(%S+[^%-]-)%s+%-%s+(.+)$")
			if cmd then
				-- (1.34.0) a bar is written twice, or the game reads "|r" in "pt|ru" as a colour code
				table.insert(out, "  " .. Y .. cmd:gsub("|", "||") .. E .. "  " .. what:gsub("|", "||"))
			else
				table.insert(out, "  " .. line)
			end
		end
		return table.concat(out, "\n")
	end },
	{ key = "keys", title = "Key bindings", text = function() return Lines(
		Y .. "Key bindings" .. E,
		"Esc > Options > Keybindings > AddOns > NeverQuest:",
		"",
		"  Open or close NeverQuest",
		"  Use quest item 1 and quest item 2",
		"  Target next NPC or mob",
		"  Open or close the drops window",
		"  Skip guide step",
		"  Mark a spawn where I stand",
		"  Open or close the exploring window")
	end },
	{ key = "news", title = "What's new", text = function() return Lines(
		Y .. "1.36.0" .. E,
		"  " .. Y .. "Why am I going here?" .. E .. ": hover a route step, or the arrow, and it says what the quest still needs (\"it needs Tender Strider Meat: you have 0 of 1\") and what earned it its place: good XP for the time, on your way, close enough for the same trip, or because you said so. " .. Y .. "/nq why" .. E .. " says it in chat.",
		"  " .. Y .. "Not now" .. E .. ": next to Skip in the guide window, and on a quest's right-click menu. It sets the quest aside for 30 minutes, or until you leave the zone, and then it comes back by itself. It isn't put on your missed list. " .. Y .. "/nq later" .. E .. " does the same, " .. Y .. "/nq later back" .. E .. " brings them all back.",
		"  " .. Y .. "What was left out, and why" .. E .. ": click the route line at the top of the guide for every quest in your log that isn't on the route, with the reason (too far, too little XP, too high, waits for a group...). Click one to put it on the route anyway; it stays there until it's handed in. Also " .. Y .. "/nq left" .. E .. ".",
		"  " .. Y .. "Wrong step?" .. E .. ": one click copies a report about the step you're on: the quest and its objectives, what you hold, where the spot came from, the route and what was left out. Paste it in #bug-reports on Discord; no screenshots needed. Also " .. Y .. "/nq wrong" .. E .. ".",
		"",
		Y .. "1.35.7" .. E,
		"  " .. Y .. "Trial of the Sea Lion" .. E .. ": with the first half of the pendant in your bags, the route still kept you at the lockbox you had just emptied. Opening it had taught the addon where \"the object for this objective\" is, and that one learned spot then stood for the whole objective, hiding the other lockbox and the shrine. A learned spot at a place whose item you now hold no longer counts, a learned object only stands in for the same place and not for others QuestieDB gives, and while a part is still missing the route goes to the part, not to where the parts are joined. This applies to every quest made of parts found in different places.",
		"",
		Y .. "1.35.6" .. E,
		"  " .. Y .. "Kyle's Gone Missing!" .. E .. ": the route kept sending a player to the plainstriders for Tender Strider Meat that was already in the bags. Whether you have what a quest needs first was asked of the game by the item's number alone; when that says none, the bags are now looked through as well, by number and by the item's name. The same goes for every quest that needs something before its objective (the slime samples, the key through the fire).",
		"",
		Y .. "1.35.5" .. E,
		"  " .. Y .. "Every zone checked for quests left for a second trip" .. E .. ": 1.35.4 fixed Camp Narache; the same thing was then looked for at every quest hub of every zone, for all eight races (784 cases). The 700 yards of 1.35.4 was still too tight: The Grizzled Den and Ammo for Rumbleshot in Coldridge Valley, Dwarven Digging and Dangers of the Windfury from Bloodhoof, Supplies for the Crossroads and a hundred more in 29 zones were left off a route that had most of its half hour free. With time to spare, a quest in your log now goes on the trip when it's within 3,000 yards of extra walking there and back and not hopeless for its time. What stays off: a quest far across the zone or in another one, one worth very little for its time, and whatever doesn't fit in the half hour.",
		"  " .. Y .. "Quests you walk past are picked up" .. E .. ": while an objective was close by, the route did nothing \"right here\", so in the middle of a quest area it sent you past quest givers without a word. A quest you may do, given within 100 yards of you, is now a stop even then, and one up to 200 yards of extra walking off your route is taken on the way (60 before).",
		"",
		Y .. "1.35.4" .. E,
		"  " .. Y .. "Nearby quests go on the same trip" .. E .. ": the route leaves out quests that give too little XP for their time, measured against the best quest you have. One quick errand set that mark so high that ordinary kill quests fell under it: at Camp Narache the route was the water pitcher and back, and the cougars and battleboars you had walked past came up afterwards as trips of their own. While the plan has time to spare, a quest that's a short detour off the route (700 yards) now goes on the same trip. The same start now reads boars, pitcher, Seer Graytongue, cougars, camp, in one loop.",
		"",
		Y .. "1.35.3" .. E,
		"  " .. Y .. "QuestieDB 1.1.17" .. E .. ": checked against the newest quest database (20 new quests, most of them at level 60 and on Mount Hyjal; no quest lost its start, its turn-in or its objectives). A Winter Veil Gift, the present under the tree, is part of the Feast of Winter Veil guide.",
		"  " .. Y .. "Help" .. E .. ": the Arrow and Maps pages say how the exact walking lines and \"jump down ahead\" work.",
		"",
		Y .. "1.35.2" .. E,
		"  " .. Y .. "Camping 101" .. E .. ": the profession quests (Camping 101: Cooking, Mining and the rest) are done wherever you are, but the route walked you to the NPC they're handed to before there was anything to hand in. They're off the route and the arrow until they're finished; then they're a turn-in like any other.",
		"  " .. Y .. "The arrow and the minimap line agree" .. E .. ": a corner you'd walked past a little to one side still counted as ahead, so the arrow swung sideways or back at it while the minimap line pointed somewhere else, then snapped on when you got close. The arrow now turns for the next corner once it's a straight walk from where you stand, eases round instead of jumping, and the minimap line starts from the same corner.",
		"  " .. Y .. "Two ways to one place" .. E .. ": with two worked-out ways to the same spot a few yards apart, the arrow and line no longer swap between them as you walk.",
		"  " .. Y .. "Changes its mind less" .. E .. ": once the route sends you somewhere, that stop holds for at least 45 seconds unless your quests change or something worth doing is right beside you. Quest givers coming into range no longer let it go back on a stop it had already moved you on from, and it no longer switches between straight-line and walking distances as new stops come into range.",
		"",
		Y .. "1.35.1" .. E,
		"  " .. Y .. "A Sample of Slime... and ... and a Batch of Ooze" .. E .. ": the route went straight to the Testing Equipment in Undercity with nothing to test. The slimes of Felwood (or Un'Goro) come first now, until you carry a sample for each one you still need; then it's Undercity.",
		"  " .. Y .. "Undercity and Orgrimmar" .. E .. ": the exact walking lines took the wrong floor where one lies over another. In Undercity a spot counted as being up in the ruins' courtyard, so a short walk to the Apothecarium ran out through the sewers and back; in Orgrimmar it could be the ground buried under the streets. A spot is now on the main walkable floor, and on Undercity's map on the lower one.",
		"",
		Y .. "1.35.0" .. E,
		"  " .. Y .. "The planner measures on the same ground as the line" .. E .. ": the order of your stops was still worked out on the old coarse terrain, while the line and the arrow followed the exact way on foot (1.34.0). The planner's walking distances in all 43 zones are now worked out from that same fine map, so buildings, fences, walls and cliffs count in the order too. Checked on 344 walks against exact routes: 7.5% off on average (11% before), and 4 walks out by half or more (19 before).",
		"  " .. Y .. "Zone to zone" .. E .. ": the walks between the ways out of every zone (the arrow's route across several zones, and whether a flight is worth it) were measured again on the new distances. They had still counted hillsides as slow and came out about a fifth too long.",
		"  " .. Y .. "Jump down ahead" .. E .. ": when the exact way goes off a ledge or down a steep side, the arrow says so as you come up to it, so you don't stop at the edge looking for a path (drops of 4 yards and more).",
		"  " .. Y .. "Time to walk" .. E .. ": the arrow's time is worked out from the exact way's own length when it's following one.",
		"  " .. Y .. "Rock tops and roofs" .. E .. ": the fine map now tells ground you can walk to from ground you can only jump off. A spot on a rock's top or a roof no longer sends the search looking for a way up that isn't there.") .. "\n\n" .. Lines(   -- (one call can't take the whole list)
		Y .. "1.34.2" .. E,
		"  " .. Y .. "One addon again" .. E .. ": the fine map of walkable ground (1.34.0) came as a second folder, NeverQuest_Nav. It's now inside NeverQuest itself. If you installed 1.34.0 or 1.34.1 by hand, delete the NeverQuest_Nav folder from AddOns.",
		"",
		Y .. "1.34.1" .. E,
		"  " .. Y .. "Jumps down and steep slopes down" .. E .. ": the exact walking lines (1.34.0) kept to ground you can walk both ways, so they went the long way round where you'd just drop off a ledge or run down the side of a hill. The fine map now also knows where you can step off a ledge (no fall over 13 yards, under the height that hurts) and where a slope too steep to climb can be walked down, and takes them when that's shorter. In Thousand Needles one walk between two quest givers went from 899 yards to 328. /nq mesh jumps switches it off.",
		"",
		Y .. "1.34.0" .. E,
		"  " .. Y .. "Exact walking lines" .. E .. ": the route line and the arrow now follow the exact way on foot, round buildings, fences, boulders and short cliffs, and through towns and cities, instead of only bending round hills and deep water. NeverQuest has its own fine map of the walkable ground for this (in its Nav folder, made from the game's terrain, buildings and objects), and finds the way on it in a few thousandths of a second, a little each frame. Checked on 377 walks between quest givers in 42 zones: lines that crossed 20 yards or more of ground you can't walk went from 1 in 5 to 1 in 300. The arrow turns at each real corner. Where two floors lie over each other it can pick the wrong one, and it doesn't yet jump down ledges. Options > Display & Maps > \"Exact lines round buildings, rocks and cliffs\", or /nq mesh off, goes back to the coarser way.",
		"  " .. Y .. "Hills no longer count as slow" .. E .. ": walking distances the route planner uses counted every hillside three or four times, though you run uphill as fast as on the flat. In hilly zones (Mulgore, Arathi, Thousand Needles) stops looked far further apart than they are, which changed the order of stops and which zone looked worth the trip. Measured against exact routes, the estimates were 31% off on average and are now 11% off.",
		"  " .. Y .. "Steadier frames" .. E .. ": working out walking distances is paced by the clock (2 thousandths of a second a frame, half that in combat) instead of a fixed amount of work however long it took.",
		"  " .. Y .. "Help fixes" .. E .. ": command lists no longer lose letters (/nq lang ... pt|ru), /nq help names every topic, and Key bindings lists the exploring window.",
		"",
		Y .. "1.33.5" .. E,
		"  " .. Y .. "Dungeon hand-ins wait for a group" .. E .. ": a finished quest that is handed in inside a dungeon (Into the Depths, at the altar in the Sunken Temple) no longer sits at the top of your route while you're alone. It comes back when you join a group or step inside a dungeon. On by default; the switch is in the setup wizard's dungeon page and in Options > Guide & Routes.",
		"",
		Y .. "1.33.4" .. E,
		"  " .. Y .. "Handed in inside a dungeon" .. E .. ": Into the Depths and Secret of the Circle end at the Altar of Hakkar inside the Sunken Temple, and count as ready to turn in from the moment you take them. With no place for the altar, the guide went by the quest text (\"in Swamp of Sorrows\") and pointed at the middle of the swamp, which is Stonard. A quest handed in inside a dungeon now points at the dungeon's entrance and says so. That goes for about 200 quests.",
		"  The holiday guides' notes for elders inside dungeons now carry the entrance too.",
		"",
		Y .. "1.33.3" .. E,
		"  " .. Y .. "No more trips for one or two quests" .. E .. ": a zone was worth a trip once it had 45 minutes of quests, and past 50, where one quest is put at twenty minutes, two quests were enough. A trip now needs four quests as well. A shorter visit needs three, on your own continent, paying what a typical quest does with the trip counted.",
		"  " .. Y .. "Fewer sea crossings" .. E .. ": your own continent comes first. The guide crosses only when nothing there is worth a trip and the other continent has six quests and 90 minutes of them. In test runs that was about 40% fewer crossings, with no fewer quests done.",
		"  From a capital with nowhere that passes for a trip, the guide picks the zone with the most to do, not the best rate for one quest.",
		"",
		Y .. "1.33.2" .. E,
		"  " .. Y .. "Zones you can't fly to" .. E .. ": the guide counted every far zone as a flight away. A zone with no flight master for your side (Swamp of Sorrows, Badlands and Thousand Needles for the Alliance, Blasted Lands for the Horde, Alterac for both) now costs ten minutes more, for the ride in from the zone next door and the ride back out, so it has to offer more before the guide sends you there. The game's own list of flight masters is used when it gives one.",
		"",
		Y .. "1.33.1" .. E,
		"  " .. Y .. "A quest marker in the wrong place" .. E .. ": the guide went wherever the game marks a quest. WoW Forever marks Cleansing Felwood out in Hyjal, 2,000 yards from the Irontree Cavern where the Warpwood elementals are, so the route sent you there. When the game's marker is more than 1,000 yards from every place QuestieDB has the objective (and it has at least three), the guide now goes to QuestieDB's places.",
		"",
		Y .. "1.33.0" .. E,
		"  " .. Y .. "Fewer \"nothing is worth a trip\" stops" .. E .. ": the guide only looked at zones whose level range fits you, so at 40 it could send you to kill mobs while Desolace still had a dozen quests that were not gray, and the level 55 to 60 quests WoW Forever added to Alterac were never counted. Now, when no zone for your level has 45 minutes of quests worth doing, it goes to a zone outside its levels that does. Only quests that are not gray, not too far above you and worth their time are counted, and zones for your level still come first. In 1-60 test runs on QuestieDB's data that was 150 to 200 more quests done and far less time left to killing mobs, for about 20 more changes of zone.",
		"  " .. Y .. "Short visits that pay" .. E .. ": with nowhere offering 45 minutes of quests, a shorter visit is taken when it pays what a typical quest does with the trip counted (five quests in Searing Gorge at 47, say).",
		"  " .. Y .. "Too little known?" .. E .. " The guide fell back to your 1-60 plan when the best-scoring zone had fewer than four quests, even if another had fifteen. It now goes by the zone with the most.",
		"  " .. Y .. "Holiday guides" .. E .. ": Guides tab > " .. Y .. "Holiday quests..." .. E .. " (or " .. Y .. "/nq holiday" .. E .. ") makes a guide through a holiday's quests: Winter Veil, New Year's Eve, the Lunar Festival, Love is in the Air, Children's Week, Midsummer, the Harvest Festival and Hallow's End. Pickups, objectives and hand-ins, nearest first, for your side and level. Choosing one shows its quests whatever the date; Live guide goes back.",
		"  " .. Y .. "Each holiday on its own dates" .. E .. ": Hallow's End and Love is in the Air quests no longer show during Winter Veil, Children's Week no longer shows all year, and the Harvest Festival shows in September.",
		"  Hand-ins with several places (the Lunar Festival's heralds) are never the one in the other side's capital.",
		"  " .. Y .. "Checked against QuestieDB 1.1.15" .. E .. ": 20 new quests, 23 opened to both factions (the Hyjal, Gelkis, Magram and Library quests), Rexxar's path and others fixed. Nothing NeverQuest uses was lost.",
		"",
		Y .. "1.32.3" .. E,
		"  " .. Y .. "Checked against QuestieDB 1.1.14" .. E .. ", which brings WoW Forever's own data for many quests, mobs and objects. No quest lost a place to pick it up or hand it in, and the guide's zone choices come out the same.",
		"  " .. Y .. "One stop, not two" .. E .. ": What We Lost (Riverglades), An Enchanting Lesson and Fetch 'n' Fletch listed the same mobs or woodpiles twice now that QuestieDB has them too. The one stop also counts what you've gathered.",
		"  " .. Y .. "Rapid Escape and Argent Arbiter" .. E .. " (Eastern Plaguelands): QuestieDB has no one to hand them to, so the guide points to the Argent Medics, by Light's Hope Chapel and northwest of Blackwood Lake, whenever the game itself shows nowhere.",
		"  A placeholder quest new in QuestieDB 1.1.14 (Praise from the Emerald Circle) stays out of the guide and searches.",
		"",
		Y .. "1.32.2" .. E,
		"  " .. Y .. "How far above your level" .. E .. ": a new setting, Options > Guide & Routes > " .. Y .. "Levels above you" .. E .. ", from +0 to +8 (+3 as before by default). It sets how many levels above you a quest can be and still go into the guide and the route. Higher sends you to harder quests sooner, good with a group or strong gear; lower keeps you to easier ones. Quests above it wait at the bottom of the guide with the level they join the route at, and the guide's zone choice counts the quests within it.",
		"  Red quests (five or more levels above you) go into the guide when the setting reaches them; the map's own red quest switch is for the maps.",
		"",
		Y .. "1.32.1" .. E,
		"  " .. Y .. "Help discovering the world" .. E .. ": a new setting, Options > Guide & Routes > Exploration (or " .. Y .. "/nq explore" .. E .. "), for the Explore achievements and the Legacy challenge Explorer. Off by default. " .. Y .. "On the way" .. E .. " puts an area you haven't found into the guide when it's close to the way to your next step, and the arrow takes you through it. " .. Y .. "Every area in this zone first" .. E .. " lists every area left where you are ahead of your quests, in a good walking order, then sends you to the nearest zone with areas left.",
		"  " .. Y .. "The exploring window" .. E .. " (" .. Y .. "/nq explore" .. E .. ", the minimap button's menu, or the Quests tab's Show menu): every zone the achievements count, how many of its areas you've found, and the ones left. Click an area to point the arrow at it, or " .. Y .. "Explore this zone" .. E .. " to have the guide take you there and through it.",
		"  Areas you haven't found show as a compass on the world map and, near you, the minimap.",
		"  All 549 areas of the 43 zones the achievements count, Riverglades, Mount Hyjal and Shen'dralas included, placed from the game's own map data so the arrow takes you inside each one.",
		"  The help window's topic list fits the window again.",
		"",
		Y .. "1.31.0" .. E,
		"  " .. Y .. "A new look" .. E .. ": NeverQuest's windows now share one style, taken from the logo: deep navy glass with gold trim, gold headings and teal highlights. Buttons, tabs, lists, scroll bars and dropdowns are all redrawn, and window titles use the game's own title lettering (not with Only my own lettering on).",
		"  " .. Y .. "Its own settings window" .. E .. ": " .. Y .. "/nq options" .. E .. " and the Options button open a window of their own, with the six pages down the side, on/off switches, sliders for the sizes and a search box. Type a word and every setting with it in its name or tooltip is listed; click one to go straight to it. Changes are saved as you make them. Esc > Options > AddOns > NeverQuest has a button that opens it.",
		"  " .. Y .. "Dropdowns" .. E .. " open a NeverQuest list right under the button, with your current choice marked.",
		"  " .. Y .. "Unchanged" .. E .. ": the quest tracker, the XP panel, the drops panel, the button bar, the main window's tabs, and where your windows sit and how big they are.",
		"",
		Y .. "1.30.1" .. E,
		"  " .. Y .. "Fewer trips between zones" .. E .. ": the Optimized guide used to send you to another zone whenever that zone's best few quests beat what was left where you were, so in the middle levels you were always on the move, often across the sea and often for less than 45 minutes. Now you stay in the zone you're in while it has quests worth doing (not gray, and paying at least a fifth of a typical quest for your level).",
		"  " .. Y .. "Where next" .. E .. ": when your zone is done, the next one is the zone that pays best for the whole trip: getting there, the bother of moving, and up to two hours of quests at the other end. A zone needs 45 minutes of quests to be worth a trip, and one across the sea has to earn the crossing.",
		"  " .. Y .. "Nothing worth a trip" .. E .. ": when nowhere has 45 minutes of quests for you, the guide says so (a dungeon, or the mobs where you are, until your next level opens more) instead of sending you a long way for two quests.",
		"  " .. Y .. "Only quests you'd be sent to" .. E .. " hold you in a zone or bring you to one: not a quest more than three levels above you, not one done inside a dungeon, and not an elite or group quest unless you're in a group. And with little known anywhere, a few quests where you stand keep you there rather than a trip to your plan's zone.",
		"  " .. Y .. "What it does" .. E .. ": worked out by levelling all six starting races from 1 to 60 in a simulator on QuestieDB 1.1.12: about 37 zone changes instead of 65, and 11 sea crossings instead of 24, in the same number of hours. Zone by zone is unchanged. " .. Y .. "/nq zones" .. E .. " lists the zones.",
		"",
		Y .. "1.29.3" .. E,
		"  " .. Y .. "Ready for QuestieDB 1.1.12" .. E .. ": NeverQuest now asks QuestieDB for its data the new way (GetLibQuestieDB). The old way, the LibQuestieDB global, is going away, and a coming QuestieDB will tell players to update every addon that still uses it. Older QuestieDB versions still work.",
		"  " .. Y .. "QuestieDB's own objectives first" .. E .. ": QuestieDB 1.1.12 now has the objectives for most of the WoW Forever quests NeverQuest was filling in itself (Powering the Pylons, Blood of My Blood, Abominable Magics and others). Where it has them, NeverQuest uses QuestieDB's and only adds what it leaves out, like the quest log's own wording, so nothing is shown twice.",
		"  " .. Y .. "Steps the quest log doesn't list" .. E .. " read better: \"Throw the Depleted Crystal Heart into it\" says \"into the Unstable Mana Rift\". Notes on Draenethyst now says to use the Burning Keystone at the Wall of Fire.",
		"  " .. Y .. "The same quest under two numbers" .. E .. " is known as one even when its giver has no place on the map.",
		"",
		Y .. "1.29.2" .. E,
		"  " .. Y .. "The Darkmoon Faire" .. E .. ": a new window (" .. Y .. "/nq faire" .. E .. ", or Darkmoon Faire... in the Quests tab's Show menu) lists the Faire's people and what each takes for prize tickets: the items, how many, how many you have in your bags and bank, what each hand-in pays, and the level and reputation it needs. It says where the Faire is and when: in WoW Forever it opens on the Monday after the first Friday of the month for a week, in Elwynn Forest in odd months and Mulgore in even ones, and meeting its people somewhere settles it for the month. Click a row to point the arrow at the right person at the right site. A Faire quest in your log now points to the site the Faire is at, not just the nearer one. When the Faire is open and you have things to hand in, NeverQuest says so when you log in (" .. Y .. "/nq faire remind" .. E .. " turns that off).",
		"  " .. Y .. "Holiday quests in season only" .. E .. ": quests for the Lunar Festival, Midsummer, Hallow's End, Winter Veil, the New Year and Love is in the Air showed as quests to pick up all year, though their givers are only there for the holiday. Now they're offered only around the holiday's dates.",
		"  " .. Y .. "Quests with many ways in" .. E .. ": a quest that opens after any one of a long list of earlier quests (one for each class or race) stayed locked if yours was the seventh or later on the list, and a quest that a dozen others shut (the first riding quests) could still be offered after you'd done one of them. NeverQuest now reads the whole list.",
		"  " .. Y .. "Same name, different quest" .. E .. ": quests with the same title from the same giver were taken for one quest, so doing The Binding at 10 hid The Binding at 20, and a battleground's quest for one bracket hid the next one. Now they count as one quest only when the level, the turn-in and the objectives match as well.",
		"  " .. Y .. "Each objective has its own places" .. E .. ": where a quest has several objectives with one name (four Fragments of the Nightmare's Corruption, from four places), each now goes with its own line in the quest log, so finishing one no longer takes the others off the map. And objectives the quest log words its own way (\"Check First Cage\", \"Western Tower Ablaze\") now find their line, so their places go once they're done.",
		"  " .. Y .. "Places spread over the whole range" .. E .. ": for a mob or object with more than 40 places in a zone, the map showed the first 40 that QuestieDB lists, and those can all sit in one corner (the Young Forest Bears in Elwynn). Now the 40 are spread over its whole range.",
		"  " .. Y .. "The right mobs for an item" .. E .. ": for an item many mobs drop, the map showed the first six QuestieDB lists, wherever they live. Now it's the ones in the quest's own zone first: the spiders in Loch Modan for Thelsamar Blood Sausages.",
		"  " .. Y .. "Collapsed headers" .. E .. ": quests under a header you've collapsed in the quest log no longer drop off the guide, the arrow and the maps.",
		"  " .. Y .. "Things a quest needs that the log doesn't count" .. E .. ": for about 80 quests, QuestieDB knows an item you need along the way that isn't an objective: the key to a cage, the feathers for the raptor nests in The Angry Scytheclaws, the cones to grind into salve. Now, until you have as many as the quest text asks for, where they drop is on the map and a stop for the quest, and the guide says so: \"Get the Sunscale Feather from the Sunscale Screecher\". Once you have them, they come off the map, and if you use one up they come back.",
		"  " .. Y .. "Keys and tools first, from mobs too" .. E .. ": the things to get before an objective can be reached (1.28.35) can now come from mobs as well as objects. New: Illari's key for No Honor Among Thieves, Vindael's unfinished sword for Phantasmal Problems, a Twilight Champion's key for each scout in Break Their Chains and No Soldier Left Behind, Mus'hale's supplies for Supplies and Studies, and the plainstriders' tender meat for Kyle's Gone Missing!.",
		"  " .. Y .. "WoW Forever quests with nothing to go on" .. E .. ": we checked every quest QuestieDB knows for gaps like Powering the Pylons. Sixteen WoW Forever quests that QuestieDB gives no objectives for now have places on the map, from its own mobs and objects: the Lost Ones of Fallow Sanctuary for Blood of My Blood, the woodpiles for Fetch 'n' Fletch, the trolls and kobolds whose trinkets disenchant into Luminous Residue, the skunks by Johun's camp, the hops at Dun Garok, and more.",
		"  " .. Y .. "More Peacebloom and Silverleaf" .. E .. ": WoW Forever's own Peacebloom and Silverleaf nodes, which QuestieDB doesn't tie to any quest, are now on the map for quests that ask for those herbs.",
		"  " .. Y .. "No more routes up cliffs" .. E .. ": NeverQuest's map of the ground counted a cliff face as very hard going rather than impossible, so where the way round was long enough, the route line and the arrow went straight up it: north out of Camp Mojache in Feralas, for one. Now a cliff is no way at all, in all 43 zones. A place that only a cliff joins to the rest (one you reach by a lift, a bridge or a walkway the ground doesn't show, like Blackrock Mountain's door or Thunder Bluff) keeps one way in, so it's still on the map but never a shortcut.",
		"  " .. Y .. "The route line between zones" .. E .. ": a line to a stop in the next zone now goes through the way out of your zone, as the arrow does, instead of straight over the mountains.",
		"  " .. Y .. "Powering the Pylons" .. E .. ": QuestieDB has no objectives for it, so only the pylon the game marked was ever a stop. Now, until you have the Mana Sieve, the quest's stop is the temple where it is; the guide says to gather mana with it from the Unstable Mana Rifts; and both pylons are on the map.",
		Y .. "1.28.35" .. E,
		"  " .. Y .. "What a quest needs first" .. E .. ": Notes on Draenethyst sends you to Gimashi's tower in Desolace, but a wall of fire rings it, and nothing in the quest data says you need the Burning Keystone to get through. Now, until you have the keystone, the quest's stop is where it's looted, in the ravine below the tower (82.4, 81.0), and the guide says why. Once it's in your bags, the stop moves on to Gimashi.",
		"  " .. Y .. "Steps the quest log doesn't list" .. E .. ": some quests have a step the log leaves out, like putting the Gem of the Serpent on the Serpent Statue to summon Lord Kragaru for Book of the Ancients. The guide now says it, from QuestieDB: \"Summon Lord Kragaru at the Serpent Statue, using the Gem of the Serpent\".",
		Y .. "1.28.34" .. E,
		"  " .. Y .. "The minimap shows just the line you're on" .. E .. ": the minimap's route line now goes from where you stand to where the arrow points, and stops there: the route's next leg (a flight master, a tunnel, the way into the next zone), your own waypoint, or the guide step you're on. The rest of the route was a tangle of lines in a small circle. The world map still joins up the whole route, and its first piece is the same line as the minimap's.",
		"  " .. Y .. "One route line on both maps" .. E .. ": the minimap's line and the world map's often went different ways. The minimap's went to your own waypoint and stopped; the world map's ran past it through the guide's steps. And the world map left out a stop that's off the map you're looking at (the next zone's, say) and joined the others. Now both are drawn from the same stops: with your waypoint first, both go there and stop (the world map still shows the guide's numbered steps); a stop off the map bends the world map's line too, cut at the map's edge as the minimap's is at its rim; and the world map numbers the steps by their place on the route, so a number means the same step everywhere. Near you, both work the way round a ridge out again every 15 yards.",
		"  " .. Y .. "Lines start where the arrow points" .. E .. ": when the arrow is on a guide step that isn't the first (one you clicked, or one it kept while a new step came in above it), the world map's line went to the first step anyway. Now it goes where the arrow goes, then on through the others in the guide's order.",
		"  " .. Y .. "Quests picked up inside a dungeon" .. E .. ": a quest whose giver is only inside a dungeon (Marshal Windsor and Kharan Mighthammer in Blackrock Depths, Knot Thimblejack and Lorekeeper Lydros in Dire Maul, Belnistrasz in Razorfen Downs, the Sparklematic 5200 in Gnomeregan, Commander Folkar in Alcaz Prison) was put on the route as a stop at the giver's spot on the dungeon's own map, which the arrow can't lead to from outside. Now the Dungeons window says \"from Marshal Windsor inside Blackrock Depths\", clicking it points the arrow at the entrance, and its tick puts a waypoint there. The route no longer makes them stops out in the world; once you're inside, they're picked up like any other quest.",
		"  " .. Y .. "Items that drop inside the classic dungeons" .. E .. ": the dropped-item quests (below) also know when the item only drops inside a dungeon that has its own map (An Unsent Letter from Edwin VanCleef in the Deadmines, the Grime-Encrusted Ring in Gnomeregan, A Crumpled Up Note in Blackrock Depths, General Drakkisath's Command in Blackrock Spire, the Dire Maul class books), and lead to the entrance rather than to a spot on that map. Items dropped by a thing, not a mob (the Dusty Tomes in Dire Maul), are known too.",
		"  " .. Y .. "Givers with no spot at all" .. E .. " (Celebras the Redeemed for the Scepter of Celebras, Franclorn Forgewright for the Shadowforge Key, Vaelan for the Seal of Ascension: they're only there once you're in, or only to ghosts): the line names them, \"from Vaelan, no map spot known yet\", and points to the dungeon's entrance with a tick, instead of a dead end.",
		"  " .. Y .. "Quests that start from a dropped item" .. E .. ": NeverQuest only knew quests that start at an NPC or a thing in the world, so one that starts from an item you loot showed as \"needs an earlier quest NeverQuest can't place yet\" and gave you nowhere to go. The Krol'dok Compound Key was the one people met: its chain starts with Krol'dok Moulding, from an item Tunk drops inside Krol'dok Stronghold.",
		"  Now the Dungeons window says so (\"Krol'dok Moulding: from an item Tunk drops inside Krol'dok Stronghold  ·  then Key Ingredients\"). Click it to point the arrow at the dungeon's entrance (or at the mob, when it drops out in the world), and its tick is back: ticked, a waypoint goes there, first in line, and goes when you arrive or untick it.",
		"  An instance key whose chain NeverQuest still can't work out at all points to its dungeon's entrance the same way, with a tick, instead of a dead end. A quest that's open but whose giver isn't known now says that, not \"needs an earlier quest\".",
		"",
		Y .. "1.28.30" .. E,
		"  " .. Y .. "Walking between zones" .. E .. ": with a target in another zone, the arrow pointed straight at it, over the mountains if they were in the way (from Kargath in the Badlands to Krom'rosh in the Riverglades, for one). Now it leads to the way out of your zone that makes the shortest walk, then on through the next zone, and says so: \"Walk to Riverglades\", \"Take the tunnel to Searing Gorge\". From Kargath that's east across the Badlands and down through the gap in its southern edge.",
		"  The ways between zones were worked out from the game's own terrain and zone borders, tunnels included (the South and North Gate passes, Dun Algaz, Blackrock Mountain, Timbermaw Hold, Talondeep Path). The walk to the way out, and from the way in to your target, is measured over the ground a moment after you set the target, and the arrow's \"then:\" time is the whole walk.",
		"  " .. Y .. "The arrow follows the ground in your zone too" .. E .. ": where the route line on the map bends round a ridge or a lake, the arrow turns toward the next bend instead of pointing straight over it.",
		"  " .. Y .. "Flights" .. E .. ": a flight is weighed against the walk as it really goes, so a long way round a mountain range makes flying count for more. It still only flies between flight masters you know (open a flight map once at any flight master); without the flight path at the far end, it walks you.",
		"  Both follow Options > Guide & Routes > " .. Y .. "Follow the game's paths" .. E .. " (on), and the arrow's bends follow the route lines switch (" .. Y .. "/nq paths line" .. E .. ").",
		"  " .. Y .. "Told when there's an update" .. E .. ": copies of NeverQuest in your guild and group now tell each other which version they are, and when someone's is newer than yours, chat says so (\"a newer version is out: 1.28.31 (you have 1.28.30)\"), once a session and at each login until you update. Switch: Options > NeverQuest > " .. Y .. "Tell me when a newer NeverQuest is out" .. E .. ", or " .. Y .. "/nq updates off" .. E .. ". It can only hear from people who have 1.28.30 or later.",
		"  " .. Y .. "Updated while the game was running" .. E .. " (the CurseForge app does that): WoW reads an addon's list of files only when the game starts, so after a /reload the new code runs without the files it added. NeverQuest now notices and says in chat to exit the game and start it again.",
		"  " .. Y .. "Escort quests wait for your group" .. E .. ": accepting an escort or event quest starts it (Belnistrasz begins the ritual in Razorfen Downs), and it's often offered straight after the quest before it is turned in, before the rest of the group has done that one. In a dungeon or a group, auto-accept now leaves these for you to accept when everyone's ready, and says so in chat. Solo and outside, they're taken as before.",
		"",
		Y .. "1.28.26" .. E,
		"  " .. Y .. "NeverQuest in your language" .. E .. ": German, French, Spanish, Brazilian Portuguese and Russian, alongside English. The guide, tracker, arrow, XP panel, windows, settings and setup wizard are all translated.",
		"  It follows your game's language. To pick another, use the " .. Y .. "Language" .. E .. " choice on the setup wizard's first page or at the top of Options > NeverQuest, or " .. Y .. "/nq lang de" .. E .. " (fr, es, pt, ru, en, auto).",
		"  Quest, NPC, item and place names stay as your game shows them. Help pages and bug reports stay in English.",
		"  " .. Y .. "Works on every client" .. E .. ": zones and dungeons are now found by map and instance number, so the 1-60 plans, zone levels and dungeon quests work on German, French, Spanish, Portuguese and Russian clients too.",
		"  Fixed along the way: a level-up milestone you ticked off in the plan stays ticked whichever language you use.",
		"",
		Y .. "1.28.24" .. E,
		"  " .. Y .. "Quest items in your bank" .. E .. ": NeverQuest remembers what's in your bank each time you open it. At the bank it lists what to take for the quests in your log (\"8 Linen Cloth for Cloth for the Hungry, enough to finish it\"), and items there that start a quest.",
		"  The guide notes \"in your bank: 5 Linen Cloth\" on a quest that collects something you've banked. When everything a quest still needs is in your bank, the route sends you to the nearest bank for it instead of out to farm (the banks you've opened, and the bankers QuestieDB knows). It only ever sends you for items it saw in your bank on your last visit: never before you've opened your bank, and never for something that isn't there or that you've taken out.",
		"  The switch is Options > Guide & Routes > " .. Y .. "Check my bank for quest items" .. E .. ", or " .. Y .. "/nq bank on" .. E .. " / " .. Y .. "off" .. E .. "; " .. Y .. "/nq bank" .. E .. " shows what it knows.",
		"  " .. Y .. "Sturdier" .. E .. ": an instance key you already hold (in your bags or bank) is no longer gathered again. A flight is only timed from a flight master you're standing at, and the flight map's shorter names find the same master. Quest items are matched to their quests on clients that write objectives count first (\"2/10 Linen Cloth\"). A game event this client doesn't have can no longer stop part of the addon loading (/nq check lists any).",
		"",
		Y .. "1.28.21" .. E,
		"  " .. Y .. "Dungeon quests stay off the route" .. E .. ": a dungeon quest in your log whose work is inside the dungeon no longer turns into a stop at the dungeon's door once you're past the dungeon's levels, or when the dungeon is unticked or dungeon quests are off. The game's waypoint for it points at the entrance, and that sent players back across the map (from Camp Taurajo to Blackfathom Deeps at 27, and round again). The guide lists it under later; inside the dungeon it's routed as usual, and once it's done the hand-in is a stop.",
		"  " .. Y .. "No quests from the other faction's capitals" .. E .. ": a quest whose giver stands in Stormwind, Ironforge or Darnassus is never offered to the Horde, nor one in Orgrimmar, Thunder Bluff or the Undercity to the Alliance, even where QuestieDB marks the giver as friendly to both (In Search of Thaelrid sent Horde characters to Darnassus).",
		"  " .. Y .. "Bags and quest items" .. E .. ": quests holding items in your bags count for more on the route once your free bag space drops below a share you choose (15% to start) or quest items pile up (more than 4 slots of them, even with room to spare), and new quests that collect items count for less. With your bags all but full and items still to collect, hand-ins that free bag slots within 2,000 yards come first. The guide says \"frees 3 bag slots\" on those steps.",
		"  The setting is Options > Guide & Routes > " .. Y .. "Free bag space" .. E .. " (Off, or below 10% to 50%), or " .. Y .. "/nq bags 20" .. E .. " / " .. Y .. "/nq bags off" .. E .. "; " .. Y .. "/nq bags" .. E .. " on its own shows where you stand.",
		"  " .. Y .. "Hand in before you move on" .. E .. ": when the guide sends you to another zone, finished quests handed in in the zone you're in come first, however far across the zone, and the move-on row says how many. Before, only ones within 300 yards did, so the arrow could send you on and you'd come back for the rest.",
		"",
		Y .. "1.28.19" .. E,
		"  " .. Y .. "Travel times on the arrow" .. E .. ": how long it takes at your speed, standing still or not. On foot with a mount you've ridden, it says how long mounted too, when that saves time.",
		"  On a flight leg it adds the flight (\"+ 1m 17s flight\") and the \"then:\" line has the whole trip: the walk to the flight master, the flight and the way from where you land.",
		"  Every flight you take is timed, the ones you choose yourself too, for all your characters. From then on the arrow shows its own time and counts it down while you fly; a flight you haven't taken is estimated at the pace of the ones you have (~ marks an estimate). The route planner weighs flights by the same times. " .. Y .. "/nq flights" .. E .. " lists them.",
		"  The switch is Options > Display & Maps > " .. Y .. "Travel times" .. E .. ".",
		"",
		Y .. "1.28.18" .. E,
		"  " .. Y .. "Instance keys first" .. E .. ": the Shadowforge Key (Blackrock Depths), the Scepter of Celebras (Maraudon), the Krol'dok Compound Key, the Skeleton Key (Scholomance) and the Seal of Ascension (Upper Blackrock Spire). From each key's level the route picks up the quest that gives it, or the first open quest of its chain, ahead of other quests, and the quests of its chain in your log count for more. Once you have the key it stops.",
		"  Quests that lead to a key say so in the guide (\"leads to the Shadowforge Key (Blackrock Depths)\", \"gives the ...\"), on hand-in steps too.",
		"  The Dungeons window lists Instance keys first, with what to do next for each and a tick to go and get it now; a dungeon's own page names its key.",
		"  It has its own switch, " .. Y .. "Get instance keys first" .. E .. " (Options > Guide & Routes, the setup wizard's dungeon page, the Instance keys tick in the Dungeons window, or " .. Y .. "/nq dungeons keys" .. E .. "): off means no key gathering and no key notes. It works with dungeon quests on or off.",
		"",
		Y .. "1.28.15" .. E,
		"  " .. Y .. "The Dungeons window" .. E .. " (" .. Y .. "/nq dungeons" .. E .. ", the minimap button's menu, or Quests tab > Show > Dungeon quests): every dungeon near your level, or all of them, on the left, each with a tick for the route to gather its quests. Click one to see its quests on the right: who gives each one and where, the earlier quest that opens it, or whether it's in your log, opens later or is done.",
		"  Tick a quest to go and get it now, whatever level the dungeon is; Get all does the whole dungeon. Click a quest to point the arrow at its giver, or Entrance to point at the dungeon. " .. Y .. "/nq dungeons list" .. E .. " prints the old summary in chat.",
		"",
		Y .. "1.28.13" .. E,
		"  " .. Y .. "Up to date with QuestieDB 1.1.7" .. E .. ", and NeverQuest now reads more of what it knows about each quest:",
		"  " .. Y .. "Mount quests" .. E .. " wait until you've learned riding, the way the game offers them. Learning a spell has the route worked out again.",
		"  " .. Y .. "Reputation" .. E .. ": a quest that asks for reputation (Friendly with a Desolace centaur clan, say) waits until you have it, and a faction's early quests drop off once you're past them.",
		"  " .. Y .. "Quests offered only before, after or while another one is" .. E .. " are held back or let go at the right time.",
		"  " .. Y .. "Exploration and escort quests" .. E .. ": the route heads for the place to explore, or where the escort ends, and the guide says \"go to\". Steps the quest log doesn't list, like the cage to open or the altar to summon a boss at, are on the map.",
		"  " .. Y .. "The new dungeons' quests" .. E .. " (The Drowned City, Krol'dok Stronghold, Alcaz Prison, Blackmaw Hold) are known as dungeon quests, and the engineering specialization quests are only for engineers.",
		"  " .. Y .. "Elite and group quests" .. E .. " are planned like any other quest, solo or not: the guide takes it you'll find a group when you get to them. They're no longer marked down, skipped in passing, held back from auto-accept or suggested for dropping. Ctrl-click one in the guide to ask for a group.",
		"  " .. Y .. "1-60 plans" .. E .. " worked out again on the new data: small changes for dwarves and tauren, and undead now go Thousand Needles, Arathi, Badlands, Riverglades, Stranglethorn and Tanaris through their 20s and 40s.",
		"",
		Y .. "1.28.12" .. E,
		"  " .. Y .. "The guide follows your own path, not your race" .. E .. ": in the Optimized style the zone it picks now goes by where you've actually been questing. Once you've handed in 10 quests over your last few levels, your race's 1-60 plan stops counting, and if most of them were on one continent, zones there count for 30% more. A human who went to Darkshore, or anyone who stayed in the Eastern Kingdoms through their 20s, is guided on from there instead of being pulled back to the plan. Until then the plan still helps, fading as your own path builds up.",
		"  In the simulator this means two to five fewer trips across the sea for most players on the way to 60, and leveling about as fast or faster. " .. Y .. "/nq zones" .. E .. " says what it's going by.",
		"",
		Y .. "1.28.11" .. E,
		"  " .. Y .. "A smoother move into the 30s" .. E .. ": the 1-60 plans for some races sent you to Ashenvale at 28 for two levels, at the very top of a zone that ends at 30. Plans now only send you to a zone with at least three levels left in it when you arrive, and every race's plan has been searched again with that rule (around 28 to 30 that means zones like Thousand Needles, Desolace, Arathi Highlands or Stranglethorn Vale).",
		"  " .. Y .. "The guide's own zone choice" .. E .. " uses the same three levels (it was two in 1.28.9), going by the lower of the game's top level for a zone and NeverQuest's, so a zone the game lists higher than its quests really go still counts as outgrown. The zone you're standing in is still yours to finish.",
		"  " .. Y .. "Leftover quests" .. E .. ": an unfinished quest in a zone you've moved on from and nearly outgrown now counts for about a third as much on the route, so a few old quests no longer drag you back across the map. Finished ones still do, since handing them in is free XP. " .. Y .. "/nq drop" .. E .. " lists quests worth dropping.",
		"",
		Y .. "1.28.10" .. E,
		"  " .. Y .. "Minimap route line off by default" .. E .. ": the line on the minimap is now off unless you want it. Everyone who had it from 1.28.5 has it switched off once; turn it back on with Options > Display & Maps > Minimap > \"Route line on the minimap\", or " .. Y .. "/nq mmline" .. E .. ". The world map's line is unchanged.",
		"",
		Y .. "1.28.9" .. E,
		"  " .. Y .. "Quieter chat" .. E .. ": the quest database's background scan no longer announces itself. \"quest database scan done\" and \"learned N more quests from your chains\" are off unless you tick Options > NeverQuest > \"Say in chat when a scan finishes\". A scan you start yourself with " .. Y .. "/nq db scan" .. E .. " still says when it's done, and " .. Y .. "/nq db status" .. E .. " tells you where things stand.",
		"  " .. Y .. "No more trips back to a zone you've nearly outgrown" .. E .. ": in the Optimized style the guide could send a level 29 back to Ashenvale (18 to 30), because the zone still counted as fitting your level and its leftover quests scored well. Now a zone you'd have to travel to needs at least two levels left in it. The zone you're standing in and the zones your 1-60 plan names for now are not affected. " .. Y .. "/nq zones" .. E .. " shows the scores.",
		"",
		Y .. "1.28.8" .. E,
		"  " .. Y .. "Quest chests and named mobs you can see on the map" .. E .. ": where QuestieDB knows only a few places for something a quest needs (the three Document Chests holding the Secret Notes for Grimtotem Spying, a named mob like Rok'Alim the Pounder), each was drawn as one faint dot that was easy to miss. They're now clear gold-ringed markers on the world map and the minimap. With 1.28.7's rough areas the route goes to the nearest one still needed.",
		"",
		Y .. "1.28.7" .. E,
		"  " .. Y .. "A rough area for quests the game doesn't mark" .. E .. ": some quests have no marker on the map at all (Test of Strength in Thousand Needles, for one: kill a named mob for an item). The route had nowhere to send you until you'd found the mob yourself. Now it heads for the place QuestieDB says the mob, object or drop is: the middle of its nearby spawn points. The guide says \"rough area\" and what you're looking for there. Once you've found it yourself, the spot you learned takes over.",
		"",
		Y .. "1.28.6" .. E,
		"  " .. Y .. "Setup wizard brought up to date" .. E .. " (" .. Y .. "/nq setup" .. E .. "): the Leveling page now has measuring the route by the walk, picking up quests along the way and learning from your pace. Maps has the minimap route line and lines that follow the walkable way. Automation has which quests to accept. Reminders and travel has using your flight paths, with the tip to open a flight map once. Playing in a group has the alerts when your party makes progress. The last page lists " .. Y .. "/nq route" .. E .. ", " .. Y .. "/nq zones" .. E .. ", " .. Y .. "/nq missed" .. E .. " and " .. Y .. "/nq paths" .. E .. ". Nothing about your settings changes unless you change it there.",
		"",
		Y .. "1.28.5" .. E,
		"  " .. Y .. "Travel worked out on the new ground data" .. E .. ": the order of your stops, which quests are grouped into one trip and what a quest is worth for its time are measured by the walk over real ground again (off since 1.28.2 while the data was put right). Switch: Options > Guide & Routes > \"Plan the route by walking distance\", or " .. Y .. "/nq paths off" .. E .. ".",
		"  " .. Y .. "Your flight paths count" .. E .. ": when two stops are far apart and you know a flight master near each, the route counts that trip as walk, fly, walk, so a quest across the continent by a flight you have ranks ahead of one half as far on foot. NeverQuest knows a flight master is yours once your flight map has shown it (open the map at any flight master) or when you discover a new one. The arrow says \"Fly from X to Y\" as before.",
		"  " .. Y .. "Picked up in passing" .. E .. ": a quest you may do (your level, not gray, no group needed) is picked up when its giver is within about 100 yards of you or 60 yards of the way you're going, whether or not it looks worth its time yet. Five quest log slots are always kept free. A slow quest is only suggested for dropping once the log is nearly full.",
		"  " .. Y .. "1-60 plans re-run" .. E .. " on the corrected ground data, for every race.",
		"",
		Y .. "1.28.4" .. E,
		"  " .. Y .. "Route lines that go round the mountain" .. E .. ": the lines on the world map and the minimap follow the walkable way again, by default, and that way is worked out properly now. Before, each 33-yard square of a zone had one number for how rough it was, and a square that was mostly cliff with a patch of open ground counted as open, so a line could run straight up a mountainside (the hills above the Dragonmaw camp in the Wetlands, for one). Now the walk from each square to each of its neighbours is measured on a map four times finer, so a ridge between two squares blocks the way whatever the squares look like.",
		"  " .. Y .. "Valleys before hillsides" .. E .. ": a slope you can walk up is no longer as good as flat ground. Gentle ground is free, a hillside costs up to two and a half times as much and a scramble up to ten, so the way goes by the valley or the road when there is one.",
		"  " .. Y .. "Two switches" .. E .. ": \"Route lines follow the walkable way\" (Options > Display & Maps > World map, on; " .. Y .. "/nq paths line" .. E .. ") only changes how the lines are drawn. \"Plan the route by walking distance\" (Options > Guide & Routes, off; " .. Y .. "/nq paths on" .. E .. ") changes the order of your stops and is still experimental.",
		"  A line is straight for a moment after the route changes, while the way is worked out, and always straight in cities, caves and buildings. Tunnels and bridges that are buildings rather than ground (Dun Algaz, for one) show as costly ground, not as the easy way they are.",
		"",
		Y .. "1.28.3" .. E,
		"  " .. Y .. "Route line on the minimap" .. E .. ": the gold line that joins the guide's next steps on the world map is now on the minimap too, from where you stand to your next stop and on towards the ones after, cut off at the minimap's edge. It turns with a rotating minimap. With a waypoint of your own set, it goes to that. Off by default from 1.28.10: Options > Display & Maps > Minimap > \"Route line on the minimap\", or " .. Y .. "/nq mmline" .. E .. ".",
		"",
		Y .. "1.28.2" .. E,
		"  " .. Y .. "The route stops sending you back and forth" .. E .. ": the walking distances added in 1.28.0 jumped by a whole map cell (about 33 yards) as you moved, and that kept flipping which stop was \"close enough to do first\". The arrow could swap between two stops for as long as you stood there. Walking distances are now " .. Y .. "off unless you switch them on" .. E .. " (Options > Guide & Routes, or " .. Y .. "/nq paths on" .. E .. "), so the route measures the way it did in 1.27.4.",
		"  " .. Y .. "And for those who switch them on" .. E .. ": distances now change smoothly as you walk, two NPCs standing together keep their own distances, the route is never built from a mix of straight and walked measures, and it keeps at most 24 spots' distances in memory (the Barrens could run past 100 MB).",
		"  " .. Y .. "Dungeon quests, properly this time" .. E .. ": when a dungeon quest was the only thing left to do nearby, the guide fell back to its plain nearest-first list and pointed the arrow at the turn-in NPC anyway. That list and the arrow now leave unfinished dungeon and raid quests alone too.",
		"",
		Y .. "1.28.1" .. E,
		"  " .. Y .. "Dungeon quests" .. E .. ": an unfinished dungeon or raid quest whose only map marker is the NPC you hand it to (Blueleaf Tubers at Ratchet, for one) no longer sends you to that NPC. The work is inside the instance, so it stays off the route until it's done; the guide lists it for later.",
		"",
		Y .. "1.28.0" .. E,
		"  " .. Y .. "Real walking distances" .. E .. ": NeverQuest now knows the ground in 43 zones: where the cliffs are, where the water is deep enough to swim, where lava and tar are, and the way round a mountain. The route measures the walk over that ground, not a straight line, so the quest just across a ridge no longer counts as next door. It's worked out from the game's own terrain.",
		"  " .. Y .. "The map line follows the way" .. E .. ": on a zone's map the route line now bends round cliffs and lakes the way you'd actually walk.",
		"  " .. Y .. "1-60 plans re-run" .. E .. " with real zone sizes and walking distances. The simulator that builds each race's Optimized route now uses every zone's real size and the real walk between quest spots, so big zones and long hauls cost what they should. Every race's route changed a little: for example humans now stay in Loch Modan until 17 and Redridge until 25, and do Searing Gorge at 45 instead of Tanaris.",
		"  Distances are worked out in the background a moment after the route first appears. Cities, caves and buildings aren't covered yet and use straight lines. From 1.28.2 this is off unless you switch it on: Options > Guide & Routes > \"Plan the route by walking distance\", or " .. Y .. "/nq paths on" .. E .. ".",
		"",
		Y .. "1.27.4" .. E,
		"  " .. Y .. "The route watches how you play" .. E .. ": it now measures how long a kill, a quest item and an object really take you, and how much XP your kills give, and plans with those instead of standard figures (22 seconds a kill for everyone, and no XP but the quest reward). Stops to gather, drink or fight an extra mob are in the measurement, so the time estimates fit how you actually play. Kill and drop quests count the XP from the kills themselves, in the route, in drop suggestions and in the Route row.",
		"  It follows you as you level, change gear, group up or start gathering. Time away doesn't count as slow killing, and XP from discovering an area isn't taken for a kill. " .. Y .. "/nq pace" .. E .. " shows what it has learned, " .. Y .. "/nq pace reset" .. E .. " forgets it, and the switch is under Options > Guide & Routes: \"Learn from my XP gain and pace\".",
		"",
		Y .. "1.27.3" .. E,
		"  " .. Y .. "Take quests before you leave" .. E .. ": a quest worth taking that's on offer right where you stand is picked up first, and a quest giver the route passes on the way out is visited then, not on the way back. A quest taken on the way out gets done on this trip instead of the next one.",
		"  " .. Y .. "No pacing up and down" .. E .. ": the route decides whether to change its first stop by asking how much longer the same stops take with the old one first. And a stop you were sent away from isn't gone back to until something changes in your quests.",
		"  " .. Y .. "Honest XP figures" .. E .. ": the Route row and /nq route show the quests' own XP. Before, they showed the planner's ranking score, which counts chains, your leveling style and quests you went back for. Drop suggestions and \"Only ones the route will do\" are measured against the plain figure too, so going back for a quest no longer makes every other quest look worthless.",
		"  " .. Y .. "Elite and group quests" .. E .. " are only marked down while you're alone. In a group they're planned like any other quest.",
		"",
		Y .. "1.27.2" .. E,
		"  " .. Y .. "Route order as you move" .. E .. ": the route used to stick with its first stop unless a new order made the whole trip 15% better, so after you walked on it could keep sending you the long way round (west to one hand-in, north-east to a camp, then back down). Now it also changes when another order saves 20 seconds or more. It still won't flip back and forth over a few yards.",
		"  " .. Y .. "Map line" .. E .. ": with the world map open, the route line's first leg now starts where you are, and follows you as you walk.",
		"",
		Y .. "1.27.1" .. E,
		"  " .. Y .. "Hand in before you leave" .. E .. ": quests ready to hand in where you stand are handed in first, so the route doesn't send you out of town and back for them. In a town or city that covers the whole town. A turn-in the route passes on the way out is handed in then, not when you come back. Not while you're working on an objective close by.",
		"",
		Y .. "1.27.0" .. E,
		"  " .. Y .. "Route order" .. E .. ": stops go in the shortest order that keeps every turn-in after its objective. Besides reversing stretches, the route now moves single stops or runs of up to three to wherever they save walking, so it doesn't zigzag across a zone when a straighter order covers the same stops.",
		"  " .. Y .. "While you're there" .. E .. ": a worthwhile quest right on the way is done on the same visit, even when the route already fills its half hour.",
		"  " .. Y .. "Not too high" .. E .. ": quests more than 3 levels above you stay off the route until you're within 3 levels (change how many under Options > Guide & Routes > Levels above you, from +0 to +8), and quests above your level count as taking longer. The guide lists them for later with the level they join at. Finished quests are handed in whatever their level.",
		"  " .. Y .. "The map line" .. E .. ": the yellow line goes through every stop on the route in order, with small unnumbered markers where unfinished quests get handed in. Before, it skipped those turn-ins and could cut straight across the map between stops the route doesn't join.",
		"  " .. Y .. "Auto-accept only the route's quests" .. E .. ": Options > NeverQuest > Which quests. Quests the guide plans to do, class and profession quests, quests for your chosen dungeons and attunement, and others worth their time are accepted; the rest you can accept by hand.",
		"  " .. Y .. "New 1-60 plans" .. E .. ": the Optimized routes for Human, Dwarf and Gnome, Night Elf, Orc and Troll, Tauren and Undead are now worked out from QuestieDB's quest data: every quest your race can take, with its level, where it's given, where its work is and where it's handed in, levelled 1-60 in a simulator that routes each zone the way the guide does. The routes keep you questing instead of sending you to zones that have run dry. Skyborne keep their route.",
		"") .. "\n" .. Lines(   -- (split: Lua allows only so many arguments in one call)
		Y .. "1.26.1" .. E,
		"  " .. Y .. "Quest icon tooltips" .. E .. ": hover a quest icon on the world map or the minimap (quest givers, known quests, objectives, turn-ins, party icons) and you get the quest's name and level, plus Dungeon, Raid, Elite, Group or PvP when it's one of those. Nothing else, whatever the tooltip setting; party icons also say who needs it.",
		"",
		Y .. "1.26.0" .. E,
		"  " .. Y .. "Party view" .. E .. ": in a party, the tracker opens with a Party section: each member with how many quests you share and they've finished and how far away they are, quests to hand in together, and what they need that you can help with. Click a member to point the arrow at them, or a Help line to point it at the work.",
		"  " .. Y .. "Works without NeverQuest" .. E .. ": party members who don't run NeverQuest are included. The game says which of your quests and nearby offers they're on, though not how far along.",
		"  " .. Y .. "Party alerts" .. E .. ": a short line in your chat, with a sound, when a member finishes an objective of a quest you share, is ready to hand one in, or when everyone is ready to hand in together. Only you see these. On by default; right-click the tracker's Party header or type " .. Y .. "/nq party alerts off" .. E .. " to turn them off.",
		"  " .. Y .. "Map help" .. E .. ": party icons on the minimap and the zoomed-in world map mark where the work is for quests your party still needs.",
		"  The tracker's right-click menu on a party quest, and the guide's quest menu, have Share with party. Switches for all of it are under Options > NeverQuest > Party, and " .. Y .. "/nq party" .. E .. ".",
		"  " .. Y .. "Mobs, drops and objects from QuestieDB" .. E .. ": the spawn dots on the minimap and the world map now show where QuestieDB says your open objectives' mobs are, which mobs and objects drop your quest items, and which objects to use, before you've been there. Spots you learn yourself replace them.",
		"  " .. Y .. "On by default" .. E .. ": the minimap's dots for your quests' mobs, objects and drops, and known quests near you, are switched on for everyone with this update. Turn them off under Options > Spawns & Objectives and Options > NeverQuest.",
		"",
		Y .. "1.25.0" .. E,
		"  " .. Y .. "Truly adaptive zones" .. E .. ": the guide chooses zones from the quest data at every level now, not just from 10, and in both styles. Wherever you go (another race's starting zone on your continent, the Barrens instead of Silverpine, a boat across the sea), it works from there: it stays while that zone has quests for you, then picks the next zone from where you are. The 1-60 plan only breaks ties, or takes over when too little is known.",
		"  Zone by zone stays in whatever zone you're in until it's done, and picks the next zone by the quest data instead of strictly following the plan. A character who sails to Teldrassil at level 5 now stays and carries on to Darkshore instead of being sent home.",
		"",
		Y .. "1.24.0" .. E,
		"  " .. Y .. "Dropdowns" .. E .. ": every button and setting with choices opens a menu of them instead of stepping through them on click (leveling style, Race and Class in the plan view, gray quests, the Quests tab's view, the raid faction, and every setting in Options and the setup wizard).",
		"  " .. Y .. "Resize by dragging" .. E .. ": the main window and the quest tracker have a corner to drag. The tracker lists every quest and scrolls when they don't all fit. " .. Y .. "/nq reset" .. E .. " puts the main window back to its standard size.",
		"  " .. Y .. "Folds to the top" .. E .. ": folding the tracker or a zone in it (and the drops window) shrinks it up towards its top edge instead of the middle.",
		"  " .. Y .. "Tracker right-click" .. E .. ": Share with party and Abandon quest are always there, with Show on the map and Link in chat. Share is greyed out when you can't share.",
		"  " .. Y .. "Fewer tooltips" .. E .. ": NeverQuest's tooltips show one line by default, and none on the arrow. Options > Display & Maps > Hover tooltips: Off, One line or Full.",
		"  " .. Y .. "Minimap" .. E .. ": tiny dots for your quests' mobs and objects are on by default, and NeverQuest's minimap pins are smaller.",
		"",
		Y .. "1.23.0" .. E,
		"  " .. Y .. "Smarter zones" .. E .. ": in the Optimized style, from level 10 the guide reads every quest you can take in each zone (its XP, where its objectives are, how much there is to kill or collect) and sends you where the XP per hour is best, travel included. It stays put until another zone is clearly better and leans away from zones across the sea. " .. Y .. "/nq zones" .. E .. " shows the scores.",
		"  " .. Y .. "Skip and go back" .. E .. ": the Skip button now works on any quest step. Quests you skip, drop or leave behind in a zone go on a missed list (Quests tab > Missed, or " .. Y .. "/nq missed" .. E .. "). Choose Go back for it and the route takes you there first.",
		"  " .. Y .. "Grab and drop" .. E .. ": pickups are valued by the quest's real XP and how long it takes, and the Optimized style suggests quests worth dropping (" .. Y .. "/nq drop" .. E .. "). Right-click a quest in the guide or tracker for Skip, Drop or Go back for it.",
		"  " .. Y .. "Zone by zone is completionist" .. E .. ": every quest in the zone goes on the route, gray ones included, before you move on. Untick it under Options > Guide & Routes for the old behaviour.",
		"",
		Y .. "1.22.2" .. E,
		"  A Credits page in this window (" .. Y .. "/nq credits" .. E .. ") names QuestieDB and the people who build it. The quest database option and the login line say where the quest data comes from too.",
		"",
		Y .. "1.22.1" .. E,
		"  The new WoW Forever races are read correctly: they were being told that every race-limited quest wasn't for them.",
		"  A quest that opens after any one of several earlier quests (the same step under another race's or class's number) now opens when you've done one of them. It used to wait for all of them, which never came.",
		"  Fewer markers for quests you can't take: profession quests only show for characters with that profession and enough skill, battleground quests stop showing once you're past their level bracket, parts of a bigger quest wait until that quest is in your log, and placeholder quests the game never offers are gone.",
		"  What a quest asks of you (an earlier quest, a profession, your race) now also holds for quests NeverQuest has its own place for, so a quest another of your characters saw no longer shows as open when it isn't yet.",
		"  Dungeon quests are found by QuestieDB's own dungeon list, which catches the ones filed under a dungeon's other area number: most of Gnomeregan's, Uldaman's and Zul'Farrak's, and the new WoW Forever dungeons.",
		"  Loading QuestieDB's quests after login is spread out by time, so slower machines don't hitch, and the memory used for it is handed back once the list is built.",
		"  " .. Y .. "/nq lib <quest id>" .. E .. " now ends with where that quest stands for this character and why. " .. Y .. "/nq questiedb" .. E .. " is another name for " .. Y .. "/nq lib" .. E .. ".",
		"  The setup wizard's Quest database page says whether QuestieDB is installed. If you had switched the old library off with " .. Y .. "/nq lib off" .. E .. ", you stay on Build my own.",
		"",
		Y .. "1.22.0" .. E,
		"  Quest data now comes from QuestieDB, the quest database the Questie team builds and keeps up to date. It's installed as its own addon next to NeverQuest (the CurseForge app does that for you), so each QuestieDB update reaches you without waiting for a NeverQuest release. Thanks to the Questie team.",
		"  NeverQuest no longer ships quest data from anywhere else: the LibQuestDB library, the copy of QuestieDB's WoW Forever data and the Warcraft Wiki lookups are gone, and the download is a fraction of the size.",
		"  " .. Y .. "Build my own" .. E .. " is unchanged and never reads QuestieDB, even when it's installed. Choose it in the setup wizard, under Options > Quest database, or with " .. Y .. "/nq db bundled off" .. E .. ".",
		"  Without QuestieDB installed, NeverQuest says so once at login and works from what it has learned itself. " .. Y .. "/nq lib" .. E .. " and " .. Y .. "/nq check" .. E .. " show whether it's in use.",
		"",
		Y .. "1.21.7" .. E,
		"  New option: get dungeon quests and their pre-quests first. For each dungeon you tick, the route picks up its quests a couple of levels early, and the quests that have to come before them. They count for a lot more than ordinary quests. Choose dungeons in the setup wizard, in Options (Choose dungeons), or with " .. Y .. "/nq dungeons" .. E .. ".",
		"  Dungeon quests in your log wait for the dungeon instead of sending you to its entrance alone.",
		"  Fixed: being on the first part of a chain whose parts all share a title and giver (The Defias Brotherhood) no longer marks the later parts as done.",
		"",
		Y .. "1.21.6" .. E,
		"  Choose where quest data comes from: the bundled database (the default, a full map from your first login) or " .. Y .. "Build my own" .. E .. " from what you see in the game. The setup wizard has a page for it, Options has the switch, and " .. Y .. "/nq db bundled on|off" .. E .. " works too.",
		"  Where the bundled data is wrong, NeverQuest notes it and stops showing the wrong place: a quest giver you stood in front of that the game didn't offer, or a giver or turn-in somewhere else. Ctrl+click a known quest on the world map to say so yourself. " .. Y .. "/nq db fixes" .. E .. " lists the notes, and Export starts sends them in.",
		"",
		Y .. "1.21.5" .. E,
		"  Quests on the minimap show their level beside the marker, in its difficulty color: quests to pick up, quests you are working on and turn-ins. Known quests on the world map now use difficulty colors too. Both follow the \"Show quest levels\" option.",
		"",
		Y .. "1.21.4" .. E,
		"  NeverQuest is now free software under the GNU General Public License v3, because it includes GPLv3 quest data. LICENSE.md in the addon folder has the details and the credits.",
		"",
		Y .. "1.21.3" .. E,
		"  No more being sent to fly somewhere with no flight master. The world map's list of flight masters includes places you cannot fly to, and the route trusted it. Flights are now planned only between flight masters your own flight map has shown as reachable: open the flight map at any flight master once and flights come back, and a flight path you discover is added on the spot.",
		"",
		Y .. "1.21.2" .. E,
		"  No more being told to kill mobs you don't need. Picking a quest item off the ground while a dead mob was still targeted recorded that mob as the item's source, and from then on its nameplate, tooltip and the guide sent you after it. Loot is now matched to where the game says it came from, and the bad links learned before are cleared once.",
		"  Friendly NPCs the game links to a quest (the people you hand in to) never get a sword on their nameplate.",
		"  A mob whose tooltip once named a quest is only marked while the game still says it is part of that quest.",
		"",
		Y .. "1.21.1" .. E,
		"  A test build. A known quest's map tooltip no longer says where its place came from; " .. Y .. "/nq db sources" .. E .. " brings that line back.",
		"",
		Y .. "1.21.0" .. E,
		"  The people your quests send you to are marked. A question mark sits on the nameplate of whoever a finished quest is handed to, and an exclamation mark on someone with a quest for you, next to the sword, bag and skull that quest mobs already wear.",
		"  Point at them and the tooltip says which quest, with the same icon. That works with nameplates off.",
		"  " .. Y .. "/nq db harvest" .. E .. " asks the game about every quest the library lists, the new WoW Forever ones included: name, level, zone, and the starting place if the game will give one. About twenty minutes in the background, and it carries on where it left off. What the game answers becomes NeverQuest's own data.",
		"  The map starts full. NeverQuest now includes the LibQuestDB quest library (by Pimptasty, MIT licence), which knows where about four thousand quests start and end. Givers you can take a quest from show on the world map from your first login, and turn-ins are found even for quests nobody has handed in yet.",
		"  Places for about 730 of the quests that are new in WoW Forever, from QuestieDB's data (GPLv3, by the Questie contributors), checked against what the game told NeverQuest. They are marked as not yet seen in game and give way to anything NeverQuest sees for itself.",
		"  Routes look past the zone you are in: the next zone is chosen by how many quests are open to you there, the route picks up quests in it before you arrive, and quests that start chains count for more even on a first character.",
		"  Quests you could pick up are off the minimap now unless you ask for them: " .. Y .. "/nq db minimap" .. E .. ". The world map is the place for those.",
		"  Anything NeverQuest has seen in the game for itself still wins, and the library's data is kept apart from NeverQuest's own: it is never saved, exported or shared. " .. Y .. "/nq lib" .. E .. " shows what is loaded; " .. Y .. "/nq lib off" .. E .. " goes back to NeverQuest's own data only.",
		"  The icons sit on nameplates, so the game has to be drawing them. " .. Y .. "/nq plates show" .. E .. " turns them on for enemies and friendly NPCs. " .. Y .. "/nq plates npcs" .. E .. " turns the new icons off.",
		"",
		Y .. "1.20.1" .. E,
		"  A yellow question mark now only ever means \"hand a quest in here\". Quests you are still working on were drawn with one too, on the map, the minimap and in the guide, so the route looked as if it wanted you to turn in where the work is. They now show a sword (kill), a bag (collect) or a cog (anything else).",
		"",
		Y .. "1.20.0" .. E,
		"  A top to bottom review of the addon. Nothing new to learn; a lot that now behaves.",
		"  What other players send is checked before it is kept: quest starts and spawn spots from your party and guild must look real, titles are cleaned, and nobody can flood your saved data.",
		"  " .. Y .. "/nq db ask" .. E .. " answers arrive whole. They used to be sent faster than the game allows, so about a third of every answer was dropped. Only a few guildmates answer each ask now.",
		"  Auto-accepting invites from \"people I know\" goes by who the inviter really is, so a stranger with a guildmate's name on another realm is not let in, and Battle.net friends are recognised.",
		"  Right-click the arrow to dismiss a step and it moves to the next one instead of going blank.",
		"  Blizzard's tracker comes back inside dungeons and raids, where it shows boss objectives. Your quests and settings are handed back at logout, so removing NeverQuest leaves nothing switched off.",
		"  No more \"ready to turn in\" the moment you accept a talk-to quest.",
		"  Lighter: nothing is rebuilt while you stand still, and the arrow and minimap do far less work each frame.",
		"",
		Y .. "1.19.0" .. E,
		"  Group invites: accept automatically from guildmates and friends, and invite whoever whispers a keyword. Both off until you turn them on. " .. Y .. "/nq invites" .. E .. ".",
		"",
		Y .. "1.18.0 to 1.18.4" .. E,
		"  Quest starts ship with the addon, pass between NeverQuest users in your party and guild, and draw on the minimap as well as the world map. " .. Y .. "/nq db" .. E .. ".",
		"  NeverQuest learns quests you cannot take yet by asking the game for the rest of a chain you can see.",
		"  Blizzard's tracker no longer flashes up when you accept or finish a quest with its list hidden.",
		"  The arrow no longer tells you to fly out of a town you have already left.",
		"",
		Y .. "1.17.0" .. E,
		"  Spawn dots say what they are: hover one and the first line now says whether it's a quest mob, something that drops what you need, a quest object or a rare, with its level when NeverQuest saw it.",
		"  Mobs you have long outgrown are left off the map. Anything a quest in your log points at is always shown, whatever its level, and so is anything above you. Options > Display & Maps sets how far below to cut.",
		"",
		Y .. "1.16.1" .. E,
		"  Fixes 1.16.0: finished quests whose hand-in is only known as a zone were put above everything, so they outranked work at your feet and the arrow followed one to the middle of a zone. They now sit above travel but below what is in front of you, and never steer the arrow on their own.",
		"",
		Y .. "1.16.0" .. E,
		"  Finished quests are never left behind. One NeverQuest has no hand-in spot for used to drop to the bottom of the guide under \"later\", so the route would send you out of the zone past it. They now sit at the top, with a count of the ones waiting where you are standing.",
		"  A reminder when a profession is within ten points of its current rank, so you train the next rank on your next trip to a town instead of grinding into the ceiling.",
		"",
		Y .. "1.15.0" .. E,
		"  New Class tab: the class quests in your log, and a checklist of what your class has coming at which level, what it gives you and where it starts. " .. Y .. "/nq class" .. E .. " opens it.",
		"  Profession quests in the same tab: the quests your professions wait on, with the skill each needs against the skill you have. " .. Y .. "/nq professions" .. E .. ".",
		"  Both are options (Options > Guide & Routes); with both off the tab is removed.",
		"",
		Y .. "1.14.0" .. E,
		"  New drops window: the quest items you still have to collect, how far along each one is, and the mobs you have seen them drop from. " .. Y .. "/nq drops" .. E .. " opens it.",
		"  Quest icons on nameplates: a sword on mobs to kill, a bag on mobs that drop something you need, and a skull on the one the guide is sending you at. Drawn on your screen only. " .. Y .. "/nq plates" .. E .. " switches them.",
		"  Tooltips: mobs learned as a drop source say which quest and how far along, mobs show your party's progress, and items say which quest wants them.",
		"  The guide tells you when something in your bags beats what you're wearing, and which junk is cheapest when your bags are full.",
		"  Flights are timed the first time you take them, and counted down on the arrow after that.",
		"  New option: share each quest with your party as you pick it up (Options > NeverQuest > Party).",
		"  Kill objectives are read with your client's own wording, so the target button and spawn maps work in every language.",
		"  The waypoint arrow is NeverQuest's own art now, drawn at 256 pixels instead of borrowing the game's small one, so it stays sharp at any size and while it turns. Options > Display & Maps sets how big it is.",
		"  NeverQuest has a Discord now: the button at the top of the main window, or " .. Y .. "/nq discord" .. E .. ". Bug reports, help and suggestions each have a channel.",
		"",
		Y .. "1.13.2" .. E,
		"  A finished quest is never hidden for being gray. It was worth its XP when you did the work, so the route sends you to collect it however far you have levelled past it.",
		"  Once a pile of hand-ins is judged worth the trip, the whole pile goes on the route, instead of one quest at the end of a long walk.",
		"",
		Y .. "1.13.1" .. E,
		"  Finished quests waiting in another zone are now judged as one trip, so a pile of them gets you sent back to hand them in. One on its own still waits its turn.",
		"  A finished quest moves up the list the further you out-level it, because its XP shrinks as you go.",
		"",
		Y .. "1.13" .. E,
		"  Reminders in the guide (full log, supplies, bags, flight paths, hearth) can be right-clicked away until you log in again.",
		"  Two-handed weapons are compared with your main hand and off-hand together.",
		"  A reward is never judged or taken while the game is still loading its stats.",
		"  The quest database scan waits outside dungeons and battlegrounds and no longer redraws the guide and maps for every zone it checks.",
		"  A new flight path drops its guide step the moment you learn it.",
		"",
		Y .. "1.12" .. E,
		"  Reward upgrades: the best quest reward for your class gets a green arrow.",
		"  Auto repair, with guild funds if you want (" .. Y .. "/nq repair" .. E .. ").",
		"  Quest database: " .. Y .. "/nq db" .. E .. " knows every quest your characters have been shown.",
		"  Reminders: full quest log, food and water, ammo, bags, rested XP.",
		"  Flight paths you're missing and when to hearth back.",
		"  " .. Y .. "/nq session" .. E .. " for a session summary, " .. Y .. "/nq lfg" .. E .. " to ask for a group.",
		"  The TARGET button is off by default (" .. Y .. "/nq buttons target" .. E .. ").",
		"",
		Y .. "1.11" .. E,
		"  Setup wizard, this help window, auto loot and junk selling, hand-ins in other zones, a smaller button bar.")
	end },
	{ key = "credits", title = "Credits", text = function()
		-- The names come from QuestieDB's own author line when it is installed, so they stay
		-- theirs to keep up to date.
		local who = ns.Library and ns.Library:Authors()
		return Lines(
		Y .. "Quest data: QuestieDB" .. E,
		"Where quests start and end, what has to be done first, and which quests belong to which dungeon come from " .. Y .. "QuestieDB" .. E .. ", the quest database built and curated by the Questie team over many years. NeverQuest reads it as a separate addon and ships no copy of it.",
		who and ("QuestieDB's authors, in their own words: " .. who .. ".") or "Code by Logonz; data by Muehe, TheCrux (BreakBB), Drejjmit, Dyaxler, Cheeq, TechnoHunter, Yttrium and everyone else who has contributed to Questie.",
		"QuestieDB is free software under the GNU General Public License v3: github.com/Questie/QuestieDB",
		"NeverQuest is not affiliated with or endorsed by Questie. If the quest data helps you, the thanks belong to them.",
		"",
		Y .. "NeverQuest" .. E,
		"By NeverHeal84, free software under the GNU General Public License v3. Source: github.com/neverheal84/NeverQuest",
		"NeverQuest's own quest starts were gathered in game by NeverQuest and the players who sent theirs in. Thank you to everyone who tests it and reports what's wrong.")
	end },
	{ key = "trouble", title = "Troubleshooting", text = function() return Lines(
		Y .. "Something isn't working" .. E,
		"  " .. Y .. "/nq check" .. E .. " runs a self-test on your client and shows what's working, in a window you can copy.",
		"  " .. Y .. "/nq report" .. E .. " gives a copyable bug report with recent errors.",
		"  " .. Y .. "/nq debug" .. E .. " shows what NeverQuest is doing in chat.",
		"",
		Y .. "Common fixes" .. E,
		"  The guide is empty: open the world map for a moment so your zone's quests load, or check the Nearby tab.",
		"  A panel is off screen: " .. Y .. "/nq reset" .. E .. " puts panels back.",
		"  A feature stopped: if it hit repeated errors NeverQuest pauses just that feature and tells you; " .. Y .. "/reload" .. E .. " brings it back.",
		"  Dots or steps point somewhere odd: right-click the spot and forget it; spots improve as you play.",
		"",
		Y .. "Settings" .. E .. " are saved per account (" .. Y .. "NeverQuestDB" .. E .. ") and per character (" .. Y .. "NeverQuestCharDB" .. E .. ").",
		"",
		Y .. "Still stuck?" .. E .. " " .. Y .. "/nq discord" .. E .. " gives you a link you can copy. Paste the output of " ..
			Y .. "/nq report" .. E .. " in the bug reports channel and say what you were doing; that report has your version, client and recent errors in it.")
	end },
}

function Help:Find(query)
	query = (query or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	if query == "" then return self.TOPICS[1] end
	for _, t in ipairs(self.TOPICS) do if t.key == query then return t end end
	for _, t in ipairs(self.TOPICS) do if t.title:lower():find(query, 1, true) then return t end end
	-- Any word of the query in a topic's text.
	for _, t in ipairs(self.TOPICS) do
		if t.text():lower():find(query, 1, true) then return t end
	end
end

function Help:Create()
	if self.frame then return self.frame end
	local U = ns.UI
	local f = CreateFrame("Frame", "NeverQuestHelp", UIParent, "BackdropTemplate")
	f:SetSize(W, H)
	f:SetPoint("CENTER", 0, 40)
	f:SetFrameStrata("DIALOG")
	f:SetToplevel(true)
	ns.Theme:Window(f, { header = 56 })
	f:SetMovable(true)
	f:EnableMouse(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", f.StartMoving)
	f:SetScript("OnDragStop", f.StopMovingOrSizing)
	f:Hide()
	table.insert(UISpecialFrames, "NeverQuestHelp")
	self.frame = f

	local logo = f:CreateTexture(nil, "ARTWORK")
	logo:SetTexture(ns.LOGO)
	logo:SetSize(40, 40)
	logo:SetPoint("TOPLEFT", 14, -10)
	f.logo = logo
	local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	ns.Theme:Title(title)
	title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -3)
	title:SetText("NeverQuest Help")
	local by = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	by:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
	by:SetText("v" .. ns.version .. "  ·  by " .. ns.AUTHOR)
	f.by = by
	ns.Theme:CloseButton(f, -6, -6)

	-- Topic list (1.31: a side list in the theme, the open topic marked in gold)
	f.buttons = {}
	-- (1.32) As many rows as fit the window's height: the last ones ran off its bottom edge.
	local step = math.min(25, math.floor((H - 64 - 10) / #self.TOPICS))
	for i, t in ipairs(self.TOPICS) do
		local b = ns.Theme:NavItem(f, t.title, nil, LIST_W, step - 1, function() Help:Show(t.key) end)
		b:SetPoint("TOPLEFT", 12, -64 - (i - 1) * step)
		f.buttons[t.key] = b
	end

	-- Text, scrolling
	local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", LIST_W + 30, -62)
	scroll:SetPoint("BOTTOMRIGHT", -34, 48)
	ns.Theme:Inset(scroll)
	ns.Theme:SkinScroll(scroll)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(W - LIST_W - 70, 400)
	scroll:SetScrollChild(content)
	local text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("TOPLEFT", 4, -4)
	text:SetWidth(W - LIST_W - 78)
	text:SetJustifyH("LEFT")
	text:SetJustifyV("TOP")
	text:SetSpacing(3)
	f.scroll, f.content, f.text = scroll, content, text

	local setup = U.Button(f, "Setup wizard", 120, function() f:Hide() ns.Setup:Open() end)
	setup:SetPoint("BOTTOMRIGHT", -16, 14)
	local opts = U.Button(f, "Options", 90, function() f:Hide() ns.UI:OpenOptions() end)
	opts:SetPoint("RIGHT", setup, "LEFT", -8, 0)
	local check = U.Button(f, "Self-test", 90, function() ns.slash.check() end)
	check:SetPoint("RIGHT", opts, "LEFT", -8, 0)
	return f
end

function Help:Show(key)
	local f = self:Create()
	local topic = self:Find(key) or self.TOPICS[1]
	self.current = topic.key
	for k, b in pairs(f.buttons) do
		if k == topic.key then b:LockHighlight() else b:UnlockHighlight() end
	end
	f.text:SetText(topic.text())
	local h = (f.text.GetStringHeight and f.text:GetStringHeight()) or 400
	f.content:SetHeight(math.max(400, (h or 0) + 16))
	if f.scroll.SetVerticalScroll then f.scroll:SetVerticalScroll(0) end
	return topic
end

function Help:Open(key)
	local f = self:Create()
	local topic = self:Show(key)
	f:Show()
	return topic
end

local function PrintCommands()
	ns.Print("commands (" .. Y .. "/nq help" .. E .. " explains them):")
	for _, line in ipairs(ns.slashHelp) do DEFAULT_CHAT_FRAME:AddMessage("   " .. (line:gsub("|", "||"))) end
end

-- /nq help [topic]: replaces the plain chat list with the help window.
ns.slash.help = function(arg)
	local topic = Help:Find(arg)
	if not topic then
		ns.Print("no help topic matches \"" .. tostring(arg) .. "\"; showing the topics instead.")
	end
	Help:Open(topic and topic.key or nil)
end
table.insert(ns.slashHelp, "/nq help [topic] - how everything works (topics: start, guide, plan, arrow, maps, explore, tracker, drops, raids, class, party, buttons, automation, upkeep, database, language, commands, keys, news, credits, trouble)")
ns:AddSlash("discord", function()
	if ns.UI and ns.UI.ShowDiscord then ns.UI:ShowDiscord() end
	ns.Print("Discord: " .. ns.DISCORD)
end, "/nq discord - the NeverQuest Discord: bug reports, help and suggestions")
ns:AddSlash("news", function() Help:Open("news") end, "/nq news - what changed in recent versions")
ns:AddSlash("credits", function() Help:Open("credits") end, "/nq credits - who made the quest data NeverQuest reads, and NeverQuest itself")
ns:AddSlash("commands", PrintCommands, "/nq commands - list every command in chat")
