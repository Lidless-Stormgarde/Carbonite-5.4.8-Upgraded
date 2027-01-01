-------------------------------------------------------------------------------
-- Quest givers: learned givers and the quest info window (with the quest chain)
-- Stormgarde (5.4.8) edition by Lidless. Released under GPL, like Carbonite.
-------------------------------------------------------------------------------

local Nx = Nx
local Quest = Nx.Quest

--------
-- Is the quest turned in, by the server's own record?

function Quest:IsDone (qId)
	return IsQuestFlaggedCompleted and qId and IsQuestFlaggedCompleted (qId) and true or false
end

--------
-- Can the quest be turned in? A quest without objectives ("Report to ...") is never flagged complete

function Quest:IsReady (cur)
	return cur.CompleteMerge or (cur.LBCnt == 0 and (cur.QI or 0) > 0) or false
end

--------
-- Names of the NPCs where one of our finished quests can be turned in

function Quest:TurnInNPCs()

	local t = {}
	for _, cur in ipairs (self.CurQ or {}) do
		if cur.Q and self:IsReady (cur) then
			local name = self:UnpackSE (cur.Q["End"] or cur.Q["Start"])
			if name and name ~= "?" then
				t[name] = true
			end
		end
	end
	return t
end

--------
-- The quest string of a database entry, or nil
-- Nx.Quests also has numbers (patch flags, under negative ids) and quests without any data yet

local function QuestInfo (id)

	local q = type (id) == "number" and id > 0 and Nx.Quests[id]
	return type (q) == "table" and q["Quest"] or nil
end

-------------------------------------------------------------------------------
-- Learned quest givers: an NPC offers a quest that the database does not have from this NPC.
-- Saved for all characters: Nx.qdb.global.LearnedGivers[mapId][npc] = { X, Y, Q = { [title] = {...} } }
--   L = quest level, ML = lowest player level it was offered at, D = daily, R = repeatable, I = quest id
-------------------------------------------------------------------------------

-- Quest title -> names of the NPCs that start it in the database
function Quest:KnownStarters()

	if self.KnownStartersT and self.KnownStartersFor == Nx.Quests then
		return self.KnownStartersT
	end

	local known = {}
	for id, q in pairs (Nx.Quests or {}) do
		local info = QuestInfo (id)
		local title = info and self:UnpackName (info)
		if title then
			known[title] = known[title] or {}
			local npc = self:UnpackSE (q["Start"])
			if npc then
				known[title][npc] = true
			end
		end
	end

	self.KnownStartersT = known
	self.KnownStartersFor = Nx.Quests
	return known
end

local function GiverName()

	for _, unit in ipairs ({ "questnpc", "npc" }) do
		if UnitExists (unit) then
			return not UnitIsPlayer (unit) and UnitName (unit) or nil
		end
	end

	-- Some servers leave these units empty: use the name in the window, if it is our target
	for _, name in ipairs ({ "GossipFrameNpcNameText", "QuestFrameNpcNameText" }) do
		local fs = _G[name]
		local text = fs and fs:IsVisible() and fs:GetText()
		if text and UnitExists ("target") and not UnitIsPlayer ("target") and UnitName ("target") == text then
			return text
		end
	end
end

function Quest:LearnGiver (offers)

	if not (Nx.qdb and Nx.qdb.global) then
		return
	end

	local map = Nx.Map:GetMap (1)
	local mapId = map and map.RMapId
	if not mapId or mapId == 9000 or not Nx.Map.MapWorldInfo[mapId] or Nx.Map:IsInstanceMap (mapId) then
		return
	end
	if not map.PlyrRZX or (map.PlyrRZX == 0 and map.PlyrRZY == 0) then
		return
	end

	local npc = GiverName()
	if not npc then
		return
	end

	local known = self:KnownStarters()
	local add = {}
	for _, o in ipairs (offers) do
		if o.T and o.T ~= "" and not (known[o.T] and known[o.T][npc]) then
			tinsert (add, o)
		end
	end
	if #add == 0 then
		return
	end

	local all = Nx.qdb.global.LearnedGivers or {}
	Nx.qdb.global.LearnedGivers = all
	all[mapId] = all[mapId] or {}
	local giver = all[mapId][npc] or { Q = {} }
	all[mapId][npc] = giver
	giver.X = map.PlyrRZX
	giver.Y = map.PlyrRZY

	local plLvl = UnitLevel ("player")
	for _, o in ipairs (add) do
		local old = giver.Q[o.T] or {}
		giver.Q[o.T] = {
			L = (o.L and o.L > 0) and o.L or old.L or 0,
			ML = min (plLvl, old.ML or plLvl),
			D = o.D or old.D,
			R = o.R or old.R,
			I = o.I or old.I,
		}
	end

	map.Guide:UpdateMapIcons()
end

--------
-- Remember that a learned quest was turned in on this character

function Quest:LearnedTurnedIn (title)

	if not (title and Nx.qdb and Nx.qdb.char) then
		return
	end
	for _, zone in pairs (Nx.qdb.global.LearnedGivers or {}) do
		for _, giver in pairs (zone) do
			local q = giver.Q[title]
			if q then
				local done = Nx.qdb.char.LearnedDone or {}
				Nx.qdb.char.LearnedDone = done
				if q.D then
					done[title] = time() + (GetQuestResetTime and GetQuestResetTime() or 0)	-- Back tomorrow
				elseif not q.R then
					done[title] = true
				end
				return
			end
		end
	end
end

local function IsLearnedDone (title, q)

	local done = Nx.qdb.char.LearnedDone and Nx.qdb.char.LearnedDone[title]
	if done == true or (done and done > time()) then
		return true
	end
	return not q.D and not q.R and Quest:IsDone (q.I)
end

--------
-- Draw the learned givers of the shown map (called by the map guide with the other givers)

function Quest:DrawLearnedGivers (map, state)

	local zone = Nx.qdb and Nx.qdb.global and Nx.qdb.global.LearnedGivers
	local mapId = map:GetCurrentMapId()
	zone = zone and zone[mapId]
	local plLvl = Nx.CurCharacter["Level"]
	if not zone or not plLvl then
		return
	end

	local minLvl = plLvl - Nx.qdb.profile.Quest.MapQuestGiversLowLevel
	local maxLvl = plLvl + Nx.qdb.profile.Quest.MapQuestGiversHighLevel
	local turnIn = self:TurnInNPCs()

	local inLog = {}
	for i = 1, GetNumQuestLogEntries() do
		local title, _, _, _, isHeader = GetQuestLogTitle (i)
		if title and not isHeader then
			inLog[title] = true
		end
	end

	for npc, giver in pairs (zone) do

		local tip = npc
		local show
		local onlyDaily = true

		for title, q in pairs (giver.Q) do
			if not inLog[title] and not IsLearnedDone (title, q) and (state ~= 3 or q.D) then
				local lvl = (q.L and q.L > 0) and q.L or plLvl
				local from = min (q.ML or lvl, lvl)
				if lvl >= minLvl and from <= maxLvl then
					show = true
					if not q.D then
						onlyDaily = false
					end
					tip = format ("%s\n|cffbfbfbf%d|r %s%s", tip, lvl, title, q.D and " (Daily)" or "")
				end
			end
		end

		if show and giver.X and not turnIn[npc] then
			local wx, wy = Nx.Map:GetWorldPos (mapId, giver.X, giver.Y)
			local tx = onlyDaily and "Interface\\AddOns\\Carbonite\\Gfx\\Map\\IconExclaimB" or "Interface\\AddOns\\Carbonite\\Gfx\\Map\\IconExclaimG"
			local icon = map:AddIconPt (onlyDaily and "!GQD" or "!GQ", wx, wy, nil, tx)
			map:SetIconTip (icon, tip .. "\n|cff808080(learned)|r")
		end
	end
end

--------
-- One time repair: a bug marked wrong quests as done. The server knows which ones really are.

local function RepairDone()

	local ch = Nx.CurCharacter
	if not (ch and ch.Q and Nx.qdb and Nx.qdb.char) or Nx.qdb.char.DoneRepaired then
		return
	end
	local done = GetQuestsCompleted and GetQuestsCompleted()
	if type (done) ~= "table" or not next (done) then
		return
	end
	for id, v in pairs (ch.Q) do
		if type (v) == "string" and strsub (v, 1, 1) == "C" and not done[id] then
			ch.Q[id] = nil
		end
	end
	Nx.qdb.char.DoneRepaired = true
end

local function OnEvent (self, event)

	if event ~= "PLAYER_ENTERING_WORLD" and event ~= "QUEST_ACCEPTED" then
		Quest:SawNPC (GiverName())
	end

	if event == "GOSSIP_SHOW" then

		-- title, level, isTrivial, isDaily, isRepeatable, isLegendary
		local t = { GetGossipAvailableQuests() }
		local offers = {}
		for i = 1, select ("#", GetGossipAvailableQuests()), 6 do
			tinsert (offers, { T = t[i], L = tonumber (t[i + 1]), D = t[i + 3] and true or nil, R = t[i + 4] and true or nil })
		end
		Quest:LearnGiver (offers)
		Quest:SetGiverSeen (GiverName(), #offers > 0)

	elseif event == "QUEST_GREETING" then

		local offers = {}
		for i = 1, GetNumAvailableQuests() do
			local _, daily, repeatable = GetAvailableQuestInfo (i)
			tinsert (offers, { T = GetAvailableTitle (i), L = GetAvailableLevel (i), D = daily and true or nil, R = repeatable and true or nil })
		end
		Quest:LearnGiver (offers)
		Quest:SetGiverSeen (GiverName(), #offers > 0)

	elseif event == "QUEST_ACCEPTED" then

		Quest:SetGiverSeen (GiverName() or Quest.LastGiver, false)

	elseif event == "QUEST_DETAIL" then

		Quest.LastGiver = GiverName()

		if not (QuestIsFromAreaTrigger and QuestIsFromAreaTrigger()) then
			local id = GetQuestID and GetQuestID()
			Quest:LearnGiver ({ { T = GetTitleText(), D = QuestIsDaily and QuestIsDaily() and true or nil, I = id and id > 0 and id or nil } })
		end

	elseif event == "PLAYER_ENTERING_WORLD" then

		self:UnregisterEvent (event)
		Nx:ScheduleTimer (RepairDone, 10)
	end
end

local f = CreateFrame ("Frame")
f:RegisterEvent ("GOSSIP_SHOW")
f:RegisterEvent ("QUEST_GREETING")
f:RegisterEvent ("QUEST_DETAIL")
f:RegisterEvent ("QUEST_ACCEPTED")
f:RegisterEvent ("QUEST_PROGRESS")
f:RegisterEvent ("QUEST_COMPLETE")
f:RegisterEvent ("PLAYER_ENTERING_WORLD")
f:SetScript ("OnEvent", OnEvent)

hooksecurefunc ("GetQuestReward", function()		-- The quest is turned in
	Quest:LearnedTurnedIn (GetTitleText())
end)

-------------------------------------------------------------------------------
-- Quest Completion menu of the quest givers: asks before it changes anything
-------------------------------------------------------------------------------

StaticPopupDialogs["NXQuestCompletion"] = {
	text = "%s",
	button1 = YES,
	button2 = NO,
	OnAccept = function (self, data)

		Nx:SetQuest (data.QId, data.Done and "C" or "c", time())
		if data.Done then
			Quest:CalcPreviousDone (data.QId)
		end
		Nx.Map:GetMap (1).Guide:UpdateMapIcons()
	end,
	timeout = 0,
	whileDead = 1,
	hideOnEscape = 1,
	preferredIndex = 3,
}

function Quest:ConfirmCompletion (qId, done)

	local info = QuestInfo (qId)
	if not info then
		return
	end
	local name = self:UnpackName (info)

	if not done and self:IsDone (qId) then
		Nx.prt ("%s: turned in according to the server, cannot be unmarked", name)
		return
	end

	local text
	if done then
		text = format ("Mark this quest as completed?\n\n|cffffd200%s|r", name)

		local earlier = 0		-- CalcPreviousDone marks these too
		for _, id in ipairs (self:GetChain (qId)) do
			if id == qId then
				break
			end
			if self:GetStepState (id) ~= "C" then
				earlier = earlier + 1
			end
		end
		if earlier > 0 then
			text = text .. format ("\n\n%d earlier step%s of its quest chain will be marked too.", earlier, earlier > 1 and "s" or "")
		end
	else
		text = format ("Mark this quest as not completed?\n\n|cffffd200%s|r", name)
	end

	if Nx.Menu.Cur then
		Nx.Menu.Cur:Close()
	end

	local dialog = StaticPopup_Show ("NXQuestCompletion", text)
	if dialog then
		dialog.data = { QId = qId, Done = done }
	end
end

-------------------------------------------------------------------------------
-- Quest info window: level, start and end NPC, the whole quest chain with our progress
-------------------------------------------------------------------------------

--------
-- Quest id -> id of the step before it

function Quest:GetChainPrev()

	if not self.ChainPrev or self.ChainPrevFor ~= Nx.Quests then
		local prev = {}
		for id, q in pairs (Nx.Quests) do
			local info = QuestInfo (id)
			local next = info and self:UnpackNext (info)
			if next and next > 0 and next ~= id and not (prev[next] and prev[next] < id) then
				prev[next] = id
			end
		end
		self.ChainPrev = prev
		self.ChainPrevFor = Nx.Quests
	end
	return self.ChainPrev
end

--------
-- Is an earlier step of the chain still in our log? Then this one is surely not offered yet

function Quest:IsStepBlocked (qId)

	local prev = self:GetChainPrev()
	local id = prev[qId]
	for _ = 1, 50 do
		if not id then
			return false
		elseif self.QIds and self.QIds[id] then
			return true
		end
		id = prev[id]
	end
	return false
end

--------
-- Ids of the chain that has this quest, first step first

function Quest:GetChain (qId)

	local prev = self:GetChainPrev()
	local id = qId
	local seen = { [qId] = true }
	while true do
		local p = prev[id]
		if not p or seen[p] then
			break
		end
		seen[p] = true
		id = p
	end

	local chain = {}
	seen = {}
	while QuestInfo (id) and not seen[id] do
		seen[id] = true
		tinsert (chain, id)
		id = self:UnpackNext (Nx.Quests[id]["Quest"])
	end
	return chain
end

--------
-- C done, L in our log, T to do

function Quest:GetStepState (qId)

	if self.QIds and self.QIds[qId] then
		return "L"
	elseif Nx:GetQuest (qId) == "C" or self:IsDone (qId) then
		return "C"
	end
	return "T"
end

local function PlaceText (str)

	if not str then
		return
	end
	local name, zone, x, y = Quest:GetSEPos (str)
	if not name or name == "?" then
		return
	end
	local zname = zone and Nx.Zones[zone] and Nx.Split ("|", Nx.Zones[zone]) or "?"
	if x and y and (x ~= 0 or y ~= 0) then
		return format ("%s, %s (%.0f, %.0f)", name, zname, x, y)
	end
	return format ("%s, %s", name, zname)
end

function Quest:GotoPlace (qId, toEnd)

	local quest = Nx.Quests[qId]
	local str = quest and (toEnd and (quest["End"] or quest["Start"]) or quest["Start"])
	local name, zone, x, y
	if str then
		name, zone, x, y = self:GetSEPos (str)
	end
	local mapId = zone and Nx.Map.NxzoneToMapId[zone]
	if not mapId or not x or (x == 0 and y == 0) then
		Nx.prt (toEnd and "No quest end location" or "No quest starter location")
		return
	end
	Nx.Map:GetMap (1):SetTargetXY (mapId, x, y, "Goto: " .. self:UnpackName (quest["Quest"]))
end

local function CreateInfoWindow()

	local f = CreateFrame ("Frame", "NxQuestInfoFrame", UIParent)
	f:SetWidth (460)
	f:SetHeight (360)
	f:SetPoint ("CENTER")
	f:SetFrameStrata ("DIALOG")
	f:SetToplevel (true)
	f:SetMovable (true)
	f:EnableMouse (true)
	f:SetClampedToScreen (true)
	f:RegisterForDrag ("LeftButton")
	f:SetScript ("OnDragStart", f.StartMoving)
	f:SetScript ("OnDragStop", f.StopMovingOrSizing)
	f:SetBackdrop ({
		bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
		tile = true, tileSize = 32, edgeSize = 32, insets = { left = 11, right = 12, top = 12, bottom = 11 }
	})
	f:Hide()
	tinsert (UISpecialFrames, "NxQuestInfoFrame")		-- Esc closes it

	f.Title = f:CreateFontString (nil, "ARTWORK", "GameFontNormal")
	f.Title:SetPoint ("TOP", 0, -18)
	f.Title:SetWidth (400)

	f.Body = f:CreateFontString (nil, "ARTWORK", "GameFontHighlightSmall")
	f.Body:SetPoint ("TOPLEFT", 22, -42)
	f.Body:SetWidth (416)
	f.Body:SetJustifyH ("LEFT")
	f.Body:SetJustifyV ("TOP")

	local x = CreateFrame ("Button", nil, f, "UIPanelCloseButton")
	x:SetPoint ("TOPRIGHT", -6, -6)

	local go = CreateFrame ("Button", nil, f, "UIPanelButtonTemplate")
	go:SetWidth (200)
	go:SetHeight (22)
	go:SetPoint ("BOTTOMLEFT", 20, 18)
	go:SetScript ("OnClick", function (self)
		if self.QId then
			Quest:GotoPlace (self.QId, self.ToEnd)
		end
	end)
	f.Go = go

	local close = CreateFrame ("Button", nil, f, "UIPanelButtonTemplate")
	close:SetWidth (100)
	close:SetHeight (22)
	close:SetPoint ("BOTTOMRIGHT", -20, 18)
	close:SetText ("Close")
	close:SetScript ("OnClick", function() f:Hide() end)

	return f
end

function Quest:ShowQuestInfo (qId)

	local quest = Nx.Quests[qId]
	if not QuestInfo (qId) then
		Nx.prt ("No data for this quest")
		return
	end

	local f = self.InfoFrm or CreateInfoWindow()
	self.InfoFrm = f

	local name, _, lvl, minLvl = self:Unpack (quest["Quest"])
	f.Title:SetText (format ("%s  |cffbfbfbf(level %d)|r", name, lvl))

	local lines = {}
	local daily = self.DailyIds[qId] or self.DailyDungeonIds[qId]
	tinsert (lines, format ("Level %d%s%s", lvl, minLvl and minLvl > 0 and format (", requires level %d", minLvl) or "", daily and ", |cff4cacffdaily|r" or ""))

	local s = PlaceText (quest["Start"])
	if s then
		tinsert (lines, "Starts at: " .. s)
	end
	s = PlaceText (quest["End"] or quest["Start"])
	if s then
		tinsert (lines, "Ends at: " .. s)
	end
	tinsert (lines, "")

	local chain = self:GetChain (qId)
	local missing

	if #chain > 1 then

		tinsert (lines, format ("Quest chain (%d steps):", #chain))

		local before = true		-- Steps before this quest
		for i, id in ipairs (chain) do

			local qname, _, qlvl = self:Unpack (Nx.Quests[id]["Quest"])
			local state = self:GetStepState (id)
			local mark, col, note = "[ ]", "|cffffffff", ""

			if id == qId then
				before = false
			end
			if state == "C" then
				mark, col, note = "[x]", "|cff808080", " (done)"
			elseif state == "L" then
				mark, col, note = "[>]", "|cff80ff80", " (in your log)"
				if before then
					missing = missing or id
				end
			elseif before and not missing then
				missing = id
				col, note = "|cffff5050", " <- missing step"
			end
			if id == qId then
				note = note .. "  |cffffd200<- this quest|r"
			end
			tinsert (lines, format ("%s %s%d. %s|r |cffbfbfbf(%d)|r%s", mark, col, i, qname, qlvl, note))
		end
	else
		tinsert (lines, "No quest chain known for this quest.")
	end

	f.Body:SetText (table.concat (lines, "\n"))
	f:SetHeight (max (200, min (640, 42 + f.Body:GetStringHeight() + 60)))

	local go = f.Go
	local state = self:GetStepState (qId)
	if state == "C" then		-- Already done: no step is missing anymore
		go.QId = nil
		go:SetText ("Done")
	elseif missing and state ~= "L" then
		go.QId = missing
		go.ToEnd = self:GetStepState (missing) == "L"
		go:SetText (go.ToEnd and "Goto previous quest end" or "Goto missing step")
	else
		go.QId = qId
		go.ToEnd = state == "L"
		go:SetText (go.ToEnd and "Goto quest end" or "Goto quest giver")
	end
	if go.QId then
		go:Enable()
	else
		go:Disable()
	end

	f:Show()
end

---------------------------------------------------------------------------------------
-- The game has its own point for every quest in your log (the numbers on the default map).
-- If the database says something very different, the game is right most of the time: a server can
-- differ from the database, and some of the data is simply wrong. But the points of the server can
-- be wrong too, so for a turn in the database is kept if something proves it (see DecideEnd).
-- Only in the zone you are in. What was compared is kept in Nx.qdb.global.PointCheck.

local END_YARDS = 25			-- turn in: a single NPC
local OBJ_YARDS = 70			-- objective: the game marks the middle of an area

-- Distance in yards of a point and one location ("npc|zone|32|x|y" or "|zone|35|x|y|w|h")
local function YardsTo (str, zone, x, y, width)

	local _, z, typ, lx, ly, w, h = Nx.Split ("|", str)
	z, typ, lx, ly = tonumber (z), tonumber (typ), tonumber (lx), tonumber (ly)
	if z ~= zone or not lx or not ly then
		return
	end
	if typ == 32 then
		w, h = 0, 0
	else
		w = (tonumber (w) or 0) / 1002 * 100
		h = (tonumber (h) or 0) / 668 * 100
	end
	local dx = x < lx and lx - x or x > lx + w and x - lx - w or 0
	local dy = y < ly and ly - y or y > ly + h and y - ly - h or 0
	dx = dx * width / 100
	dy = dy * width / 150				-- Maps are 3 : 2
	return (dx * dx + dy * dy) ^ .5
end

-- Quest givers that are objects: they have no name plate, so without one they are not "missing"

local THINGS = {
	["A Dwarven Corpse"] = true,
	["A Weathered Grave"] = true,
	["A half-eaten body"] = true,
	["A. I. D.A. Terminal"] = true,
	["Abandoned Outhouse"] = true,
	["Adventure Board"] = true,
	["Alliance S.E.A.L. Equipment"] = true,
	["Amberseed"] = true,
	["Ancient Statue"] = true,
	["Ancient Tablets"] = true,
	["Ancient Vortex Runestone"] = true,
	["Antediluvean Chest"] = true,
	["Archivum Console"] = true,
	["Artruis's Phylactery"] = true,
	["Barrel of Doublerum"] = true,
	["Base of the Chamberlain"] = true,
	["Battered Ancient Book"] = true,
	["Battered Journal"] = true,
	["Beached Sea Turtle"] = true,
	["Belnistrasz's Brazier"] = true,
	["Big Nasty Plunger"] = true,
	["Black Shield"] = true,
	["Blood Crystal"] = true,
	["Bloodsail Correspondence"] = true,
	["Bounty Board"] = true,
	["Bridenbrad's Possessions"] = true,
	["Broken Bottle"] = true,
	["Broken Prong"] = true,
	["Broken Relic"] = true,
	["Broken Weapons Crate"] = true,
	["Buzzbox 413"] = true,
	["Buzzbox 723"] = true,
	["Captain Stillwater's Charts"] = true,
	["Captain's Footlocker"] = true,
	["Captain's Log"] = true,
	["Chester"] = true,
	["Clutter"] = true,
	["Codex of Shadows"] = true,
	["Control Console"] = true,
	["Crate of Foodstuffs"] = true,
	["Crate of Left Over Supplies"] = true,
	["Crate of Mandrake Essence"] = true,
	["Crucible of Nazsharin"] = true,
	["Crusader's Flare"] = true,
	["Cultist Shrine"] = true,
	["Cup of Elune"] = true,
	["Curious Text"] = true,
	["Damaged Crate"] = true,
	["Decrepit Skeleton"] = true,
	["Denalan's Planter"] = true,
	["Disgusting Workbench"] = true,
	["Dragonskin Scroll"] = true,
	["Drakkisath's Brand"] = true,
	["Dried Acorn"] = true,
	["Dusty Journal"] = true,
	["Earthen Ring Bonfire"] = true,
	["Echo Three"] = true,
	["Elaborate Disc"] = true,
	["Elder Atkanok"] = true,
	["Elder Mana'loa"] = true,
	["Elune's Brazier"] = true,
	["Elune's Handmaiden"] = true,
	["Empty Crate"] = true,
	["Empty Pedestal"] = true,
	["Enormous Skull"] = true,
	["Ettin Control Orb"] = true,
	["Fel Orc Plans"] = true,
	["Fjorn's Anvil"] = true,
	["Flagpole"] = true,
	["Flare Launcher"] = true,
	["Flesh-bound Tome"] = true,
	["Foebreaker Blueprints"] = true,
	["Forgemaster's Log"] = true,
	["Galaen's Journal"] = true,
	["Garadar Bulletin Board"] = true,
	["Gigantic Painite Cluster"] = true,
	["Glowing Amber"] = true,
	["Half-Buried Bottle"] = true,
	["Half-buried Barrel"] = true,
	["Half-buried Footlocker"] = true,
	["Harpoon Crate"] = true,
	["Head of the Chamberlain"] = true,
	["Headquarters Radio"] = true,
	["Heart of the Ancients"] = true,
	["Hero's Call Board"] = true,
	["Hidden Treasure"] = true,
	["Hodir's Helm"] = true,
	["Hodir's Horn"] = true,
	["Hodir's Spear"] = true,
	["Holly Preserver"] = true,
	["Horde Communication Panel"] = true,
	["Intrepid's Locked Strongbox"] = true,
	["Inventor's Library Console"] = true,
	["Iridescent Shards"] = true,
	["Jade Tiger Pillar"] = true,
	["Joseph's Chest"] = true,
	["Karnitol's Chest"] = true,
	["Keystone"] = true,
	["Klaxxi Sonic Relay"] = true,
	["Large Leather Backpacks"] = true,
	["Lashh'an Tome"] = true,
	["Legion Communicator"] = true,
	["Lightforged Arch"] = true,
	["Lightforged Crest"] = true,
	["Lightforged Rod"] = true,
	["Lin Family Scroll"] = true,
	["Locked Chest"] = true,
	["Loose Dirt"] = true,
	["Lower Scrying Stone"] = true,
	["Magister Duskwither's Journal"] = true,
	["Marble Slab"] = true,
	["Massive Glowing Egg"] = true,
	["Master Control Pump"] = true,
	["Maziel's Journal"] = true,
	["Mouthwatering Brew"] = true,
	["Musty Scroll"] = true,
	["Naga Power Stone"] = true,
	["Naga Tridents"] = true,
	["Necromantic Focus"] = true,
	["Old Jug"] = true,
	["Old Lion Statue"] = true,
	["Old Sign Fragment"] = true,
	["Orders From Drakuru"] = true,
	["Outhouse Hideout"] = true,
	["Paxton's Field Cannon"] = true,
	["Pile of Explosives"] = true,
	["Plague Cauldron"] = true,
	["Plagued Grain"] = true,
	["Platform Control Panel"] = true,
	["Prototype Console"] = true,
	["Pulsing Crystal"] = true,
	["Pure Twilight Egg"] = true,
	["Ravager Egg"] = true,
	["Research Equipment"] = true,
	["Rhea's Final Note"] = true,
	["Ringo's Sack"] = true,
	["Runeforge"] = true,
	["STAY OUT!"] = true,
	["Sand-Covered Hieroglyphs"] = true,
	["Sandscraper's Chest"] = true,
	["Sandy Cookbook"] = true,
	["Sandy Mound"] = true,
	["Saronite Bomb Stack"] = true,
	["Scourge Cauldron"] = true,
	["Scroll of Auspice"] = true,
	["Sealed Barrel"] = true,
	["Sealed Crate"] = true,
	["Sealed Supply Crate"] = true,
	["Secret Lab Squawkbox"] = true,
	["Sha-Haunted Crystal"] = true,
	["Shards of Myzrael"] = true,
	["Shovel"] = true,
	["Signal Fire"] = true,
	["Smouldering Stone"] = true,
	["Stolen Explorers' League Document"] = true,
	["Stone Slab"] = true,
	["Stone of Inner Binding"] = true,
	["Strange Fronded Plant"] = true,
	["Strange Fruited Plant"] = true,
	["Submerged Outhouse"] = true,
	["Sunken Crate"] = true,
	["Sunken Horde Chest"] = true,
	["Sunken Treasure"] = true,
	["Suspicious Hoofprint"] = true,
	["Telaar Bulletin Board"] = true,
	["The Commander's Cache"] = true,
	["The Discs of Norgannon"] = true,
	["The Sparklematic 5200"] = true,
	["The Tan-Chao"] = true,
	["The Twilight Apocrypha"] = true,
	["Theramore Guard Badge"] = true,
	["Tillers Shrine"] = true,
	["Timeworn Coffer"] = true,
	["Totem of Ruumbo"] = true,
	["Treasure Chest"] = true,
	["Treasure of the Shen'dralar"] = true,
	["Trove of the Watchers"] = true,
	["Twilight Cauldron"] = true,
	["Unguarded Thunder Ale Barrel"] = true,
	["Upper Scrying Stone"] = true,
	["Voidstone"] = true,
	["WANTED"] = true,
	["Wanted Board"] = true,
	["Wanted Poster"] = true,
	["Wanted Poster: Deathclasp"] = true,
	["Wanted Poster: Kel'gash the Wicked"] = true,
	["Wanted!"] = true,
	["Wanted: Thaelis the Hungerer"] = true,
	["Warchief's Command Board"] = true,
	["Weapons Cabinet"] = true,
	["Westfall Deed"] = true,
	["Winterfall Cauldron"] = true,
	["Woodpaw Battle Map"] = true,
	["Work Orders"] = true,
	["Wrecked Crab Trap"] = true,
	["Wrenchmen Recruitment Poster"] = true,
	["Yuriv's Tombstone"] = true,
	["Zim'Abwa"] = true,
	["Zim'Rhuk"] = true,
	["Zim'Torga"] = true,
	["Zukk'ash Pod"] = true,
}

-- Where we have talked to an NPC: [map][name] = { "x|y", ... }

function Quest:SawNPC (name)

	self:LearnFloor (name)
	local map = Nx.Map:GetMap (1)
	local mapId = map and map.RMapId
	local zone = mapId and Nx.MapIdToNxzone[mapId]
	local info = zone and Nx.Map.MapWorldInfo[mapId]
	if not (name and info and info[1] and Nx.qdb and Nx.qdb.global) or Nx.Map:IsInstanceMap (mapId) then
		return
	end
	local x, y = map.PlyrRZX, map.PlyrRZY
	if not x or (x == 0 and y == 0) then
		return
	end

	local seen = Nx.qdb.global.NPCSeen or {}
	Nx.qdb.global.NPCSeen = seen
	seen[zone] = seen[zone] or {}
	local list = seen[zone][name] or {}
	seen[zone][name] = list
	for _, pos in ipairs (list) do
		if YardsTo (format ("|%s|32|%s", zone, pos), zone, x, y, info[1] * 500) < 10 then
			return
		end
	end
	tinsert (list, 1, format ("%.2f|%.2f", x, y))
	list[9] = nil

	for key, e in pairs (Nx.qdb.global.PointCheck or {}) do
		if e.NPC == name then
			self:DecideEnd (key, e)
		end
	end
end

-- Did we talk to the NPC of this turn in at the point of the database ("DB") or of the game ("Game")?

local function Proof (e, zone, gx, gy)

	local seen = Nx.qdb.global.NPCSeen
	local game
	for _, pos in ipairs (seen and seen[zone] and seen[zone][e.NPC] or {}) do
		local x, y = Nx.Split ("|", pos)
		x, y = tonumber (x), tonumber (y)
		if e.DB and (YardsTo (e.DB, zone, x, y, e.Width) or 999) < 15 then
			return "DB"
		end
		if YardsTo (format ("|%s|32|%s|%s", zone, gx, gy), zone, x, y, e.Width) < 15 then
			game = "Game"
		end
	end
	return game
end

-- The turn in point of the database or of the game?

function Quest:DecideEnd (key, e)

	local id = tonumber (strmatch (key, "^(%d+)E$"))
	local quest = id and Nx.Quests[id]
	if not quest or not e.Width then
		return
	end

	local zone, gx, gy = Nx.Split ("|", e.Game)
	zone, gx, gy = tonumber (zone), tonumber (gx), tonumber (gy)
	local useGame = not e.Yards or e.Yards > END_YARDS

	if useGame and e.Yards and e.NPC then

		local proof = Proof (e, zone, gx, gy)
		if proof == "DB" then
			useGame = false

		elseif not proof then

			-- Who was right about the other NPCs of this zone, where they did not agree?
			local db, game = 0, 0
			for _, e2 in pairs (Nx.qdb.global.PointCheck) do
				if e2.Width and e2.NPC and e2.Yards and e2.Yards > END_YARDS then
					local z2, x2, y2 = Nx.Split ("|", e2.Game)
					if tonumber (z2) == zone then
						local p = Proof (e2, zone, tonumber (x2), tonumber (y2))
						if p == "DB" then
							db = db + 1
						elseif p == "Game" then
							game = game + 1
						end
					end
				end
			end
			if db >= 2 and db > game * 2 then
				useGame = false
			end
		end

		-- The game has different points for other quests of the same NPC at the same place
		for key2, e2 in pairs (Nx.qdb.global.PointCheck) do
			if proof ~= "Game" and key2 ~= key and e2.Width and e2.NPC == e.NPC and e2.DB and strfind (key2, "E$") then
				local _, z2, _, x2, y2 = Nx.Split ("|", e2.DB)
				if tonumber (z2) == zone and YardsTo (e.DB, zone, tonumber (x2), tonumber (y2), e.Width) < 15 then
					if YardsTo (format ("|%s|32|%s|%s", zone, gx, gy), zone, tonumber ((select (2, Nx.Split ("|", e2.Game)))), tonumber ((select (3, Nx.Split ("|", e2.Game)))), e.Width) > END_YARDS then
						useGame = false
					end
				end
			end
		end
	end

	e.Fixed = useGame or nil
	local point = useGame and format ("%s|%s|32|%.2f|%.2f", e.DB and Nx.Split ("|", e.DB) or "", zone, gx, gy) or e.DB
	if quest["End"] ~= point then
		quest["End"] = point
		Nx.Quest.Watch:Update()
	end
end

function Quest:CheckGamePoint (id, qi, quest, title, isComplete, lbCnt, mapId, zone)

	if mapId ~= Nx.Map:GetRealMapId() or (GetCurrentMapDungeonLevel() or 0) > 0 then
		return
	end
	local info = Nx.Map.MapWorldInfo[mapId]
	local width = info and info[1] and info[1] * 500
	local _, x, y = QuestPOIGetIconInfo (id)
	if not width or not x or not y or (x == 0 and y == 0) then
		return
	end
	x = x * 100
	y = y * 100

	local all = Nx.qdb.global.PointCheck or {}
	Nx.qdb.global.PointCheck = all
	local key = id .. (isComplete and "E" or "O")
	local point = format ("%s|%.2f|%.2f", zone, x, y)

	if isComplete then

		quest.DBEnd = quest.DBEnd or quest["End"]			-- As it was in the database
		local db = quest.DBEnd
		local e = all[key]
		if e and e.Width and e.Game == point and e.DB == db and quest["Checked" .. key] then
			return
		end
		quest["Checked" .. key] = true

		local yards = db and YardsTo (db, zone, x, y, width)
		local npc = db and self:UnpackSE (db)
		all[key] = { Title = title, Game = point, DB = db, Yards = yards and floor (yards), NPC = npc, Width = width }
		self:DecideEnd (key, all[key])
		for key2, e2 in pairs (all) do
			if key2 ~= key and npc and e2.NPC == npc then
				self:DecideEnd (key2, e2)
			end
		end
		return
	end

	if all[key] and all[key].Game == point then
		if not all[key].Fixed or quest["Checked" .. key] then
			return
		end
	end
	quest["Checked" .. key] = true

	local old, best
	do
		local objs = quest["Objectives"]
		if not objs then
			return
		end
		local open = {}
		for i = 1, lbCnt do
			local _, _, done = GetQuestLogLeaderBoard (i, qi)
			if not done then
				open[#open + 1] = i
				for _, str in pairs (objs[i] or {}) do
					local d = YardsTo (str, zone, x, y, width)
					if d and (not best or d < best) then
						best = d
						old = str
					end
				end
			end
		end
		local fixed = #open > 0 and (not best or best > OBJ_YARDS)
		if fixed then
			for _, i in ipairs (open) do
				objs[i] = { format ("|%s|32|%.2f|%.2f|6|6", zone, x, y) }
			end
		end
		all[key] = { Title = title, Game = point, DB = old, Yards = best and floor (best), Fixed = fixed or nil }
	end
	if all[key].Fixed then
		Nx.Quest.Watch:Update()
	end
end

---------------------------------------------------------------------------------------
-- What the game shows near us, as far as an addon can see it:
-- - the tooltip of the minimap has the names of the blips under the mouse. A quest giver that
--   is there has a quest for us now: its green ! turns yellow.
-- - the name plates. If we stand at a quest giver and it has no name plate, then it is on
--   another level (cave, tower) or not here now: its ! or ? is faded. Only with friendly name plates on.
--   Units behind the camera have no name plate, so once it was seen it counts as here until we leave.

local NEAR_YARDS = 25
local FAR_YARDS = 50

Quest.GiverSeen = {}			-- [name] = true: has a quest for us now
Quest.GiverMissing = {}			-- [name] = true: we were there, but it was not

function Quest:GiverState (name)
	return self.GiverSeen[name] and "seen" or self.GiverMissing[name] and "missing" or nil
end

local function Redraw()
	local map = Nx.Map:GetMap (1)
	if map and map.Guide then
		map.Guide:UpdateMapIcons()
	end
end

function Quest:SetGiverSeen (name, seen)

	if not name then
		return
	end
	seen = seen or nil
	if self.GiverSeen[name] ~= seen or (seen and self.GiverMissing[name]) then
		self.GiverSeen[name] = seen
		self.GiverMissing[name] = nil
		Redraw()
	end
end

local function Clean (text)
	text = text:gsub ("|c%x%x%x%x%x%x%x%x", ""):gsub ("|r", ""):gsub ("|T.-|t", ""):gsub ("|A.-|a", "")
	return strtrim (text)
end

-- The game puts an arrow before the names that are not on our level:
-- |TInterface\Minimap\Minimap-PositionArrows:0:0:0:0:16:32:0:16:16:32|t  (the lower half of the picture is the down arrow)

local LEVEL_TIPS = {
	above = "Above you",
	below = "Below you",
	other = "Above or below you",
}

Quest.GiverLevel = {}			-- [name] = "above", "below" or "other"

function Quest:SetGiverLevel (name, level)

	if self.GiverLevel[name] ~= level then
		self.GiverLevel[name] = level
		Redraw()
	end
end

-- Why to fade the icon of this NPC. nil if it should not be faded.

function Quest:FadeTip (name)

	local level = self.GiverLevel[name]
	if level then
		return LEVEL_TIPS[level]
	end
	return self.GiverMissing[name] and "Not seen here: above or below you, or not here now" or nil
end

local function TipLevel (line)

	local top = line:match ("PositionArrows:%d+:%d+:%-?%d+:%-?%d+:%d+:%d+:%d+:%d+:(%d+):")
	if top then
		return top == "0" and "above" or "below"
	end
	return line:find ("PositionArrows") and "other" or nil
end

function Quest:ReadMinimapTip()

	if not GameTooltip:IsShown() or GetMouseFocus() ~= Minimap then
		self.LastMiniTip = nil
		return
	end

	local text = ""
	for i = 1, GameTooltip:NumLines() do
		local fs = _G["GameTooltipTextLeft" .. i]
		text = text .. (fs and fs:GetText() or "") .. "\n"
	end
	if text == self.LastMiniTip then
		return
	end
	self.LastMiniTip = text

	local turnIn = self:TurnInNPCs()
	for line in text:gmatch ("[^\r\n]+") do
		local name = Clean (line)
		for _, g in ipairs (self.DrawnGivers or {}) do
			if g.Name == name and self:GiverYards (g) < 300 then
				self:SetGiverLevel (name, TipLevel (line))
				if not turnIn[name] then
					self:SetGiverSeen (name, true)
				end
				break
			end
		end
		if turnIn[name] then
			self:SetGiverLevel (name, TipLevel (line))
		end
	end
end

-- Distance of a drawn giver from us, if its map is the one we are in

function Quest:GiverYards (g)

	local map = Nx.Map:GetMap (1)
	local info = map and (g.MapId or self.DrawnMapId) == map.RMapId and Nx.Map.MapWorldInfo[map.RMapId]
	if not info or not info[1] or (map.PlyrRZX == 0 and map.PlyrRZY == 0) then
		return 99999
	end
	local dx = (g.X - map.PlyrRZX) * info[1] * 5
	local dy = (g.Y - map.PlyrRZY) * info[1] * 5 / 1.5
	return (dx * dx + dy * dy) ^ .5
end

local plates = {}
local children = 0

local function PlateNames()

	local num = WorldFrame:GetNumChildren()
	if num ~= children then
		children = num
		for _, f in ipairs ({ WorldFrame:GetChildren() }) do
			local n = f:GetName()
			if n and not plates[f] and n:find ("^NamePlate%d") then
				local _, names = f:GetChildren()
				plates[f] = names and names:GetRegions() or nil
			end
		end
	end

	local t = {}
	for f, fs in pairs (plates) do
		if f:IsShown() and fs.GetText then
			t[fs:GetText() or ""] = true
		end
	end
	return t
end

function Quest:CheckPlates()

	local changed

	-- We went in or out: the levels are not true any more
	local place = format ("%s %s", tostring (IsIndoors and IsIndoors() or false), tostring (GetCurrentMapDungeonLevel() or 0))
	if place ~= self.LevelPlace then
		self.LevelPlace = place
		if next (self.GiverLevel) then
			self.GiverLevel = {}
			changed = true
		end
	end
	if next (self.GiverLevel) then
		local names = PlateNames()
		for name in pairs (self.GiverLevel) do
			if names[name] then
				self.GiverLevel[name] = nil
				changed = true
			end
		end
	end

	if GetCVar ("nameplateShowFriends") ~= "1" then
		if next (self.GiverMissing) then
			self.GiverMissing = {}
			changed = true
		end
		if changed then
			Redraw()
		end
		return
	end

	-- The same name can be at several places: the nearest one counts
	local yards = {}
	local function add (g)
		if THINGS[g.Name] then
			return
		end
		local d = self:GiverYards (g)
		if d < (yards[g.Name] or 99999) then
			yards[g.Name] = d
		end
	end
	if Nx.db.char.Map.ShowQuestGivers ~= 1 then
		for _, g in ipairs (self.DrawnGivers or {}) do
			add (g)
		end
	end
	for _, cur in ipairs (self.CurQ or {}) do			-- The ? icons
		if cur.Q and self:IsReady (cur) then
			local name, zone, x, y = self:GetSEPos (cur.Q["End"] or cur.Q["Start"])
			if name and name ~= "?" and x and y then
				add ({ Name = name, MapId = Nx.Map.NxzoneToMapId[zone], X = x, Y = y })
			end
		end
	end

	local names
	self.NearSince = self.NearSince or {}
	self.PlateSeen = self.PlateSeen or {}
	for name, d in pairs (yards) do
		if d <= FAR_YARDS then
			names = names or PlateNames()
			if names[name] then
				self.PlateSeen[name] = true
			end
		else
			self.PlateSeen[name] = nil
		end
		if d <= NEAR_YARDS or self.GiverMissing[name] and d <= FAR_YARDS then
			if self.PlateSeen[name] then
				self.NearSince[name] = nil
				changed = changed or self.GiverMissing[name]
				self.GiverMissing[name] = nil
			elseif not self.GiverSeen[name] and not self.GiverMissing[name] then
				self.NearSince[name] = self.NearSince[name] or GetTime()
				if GetTime() - self.NearSince[name] > 2 then		-- The plates need a moment
					self.GiverMissing[name] = true
					changed = true
				end
			end
		else
			self.NearSince[name] = nil
			if d > FAR_YARDS and self.GiverMissing[name] then
				self.GiverMissing[name] = nil
				changed = true
			end
		end
	end
	if changed then
		Redraw()
	end
end

---------------------------------------------------------------------------------------
-- Bosses as quest targets. Our data has wrong places for some, and another order of the
-- objectives than the server. The game's own map knows where the bosses are.
-- Kept in Nx.qdb.global.BossSpots[area id][name] = "x|y"

local bossRead = {}

function Quest:ReadBossSpots()

	local map = Nx.Map:GetMap (1)
	local rid = map and map.RMapId
	local aid = GetCurrentMapAreaID()
	if not EJ_GetMapEncounter or not IsInInstance() or not rid or not Nx.Map:IsInstanceMap (rid) or Nx.IdToAId[rid] ~= aid then
		return
	end
	local level = max (GetCurrentMapDungeonLevel() or 1, 1)
	local key = aid .. " " .. level
	if bossRead[key] then
		return
	end
	local all = Nx.qdb.global.BossSpots or {}
	Nx.qdb.global.BossSpots = all
	for i = 1, 30 do
		local x, y, _, name, _, encounter = EJ_GetMapEncounter (i)
		if not name then
			break
		end
		if x and y and (x ~= 0 or y ~= 0) then
			all[aid] = all[aid] or {}
			-- its y goes up from the bottom; the floors are below each other
			all[aid][name] = format ("%.2f|%.2f", x * 100, (1 - y) * 100 + (level - 1) * 100)
			bossRead[key] = true
			if encounter then
				local info = Nx.qdb.global.BossInfo or {}
				Nx.qdb.global.BossInfo = info
				local _, creature, _, display = EJ_GetCreatureInfo (1, encounter)
				info[name] = { Face = display, Creature = creature }
			end
		end
	end
end

function Quest:FixBossTargets()

	local all = Nx.qdb.global.BossSpots
	if not all or not next (all) then
		return
	end
	local map = Nx.Map:GetMap (1)
	local here = IsInInstance() and map and Nx.IdToAId[map.RMapId or 0]
	local changed

	for qi = 1, GetNumQuestLogEntries() do
		local _, _, _, _, isHeader, _, _, _, id = GetQuestLogTitle (qi)
		local quest = not isHeader and id and Nx.Quests[id]
		local objs = type (quest) == "table" and (quest["Objectives"] or {})
		if objs then
			local zones = {}
			for _, obj in pairs (objs) do
				local _, zone = Nx.Split ("|", type (obj) == "table" and obj[1] or type (obj) == "string" and obj or "")
				zones[tonumber (zone) or 0] = true
			end
			for i = 1, GetNumQuestLeaderBoards (qi) do
				local text = GetQuestLogLeaderBoard (i, qi)
				if text and (i == 1 or objs[i - 1]) then
					for aid, spots in pairs (all) do
						if zones[aid] or aid == here then
							for name, pos in pairs (spots) do
								if strfind (text, name, 1, true) then
									local str = format ("|%s|32|%s|6|6", aid, pos)
									if type (objs[i]) ~= "table" or objs[i][1] ~= str or objs[i][2] then
										objs[i] = { str }
										quest["Objectives"] = objs
										changed = true
									end
								end
							end
						end
					end
				end
			end
		end
	end
	if changed then
		Nx.Quest.Watch:Update()
	end
end

---------------------------------------------------------------------------------------
-- The floors of the instances. The data has no floor, so everything was on the first one; on the
-- map the floors are below each other (y + 100 for each). Where we know the floor, the point goes
-- there, else to the floor we are on: we have to look for it there anyway.
-- Learned when we talk to or target it: Nx.qdb.global.Floors[area id][name] = floor

local FLOORS = {
	[691] = { ["The Sparklematic 5200"] = 2 },
}
local floorIndexes = {}			-- [area id] = index: the points as they were in the data
local floorIndex = {}			-- .Num, .Names, [n] = { T = table, K = key, A = before y, Y = y, B = after y, Name = name }

-- Area id and floor, if we are in an instance with more than one floor

function Quest:GetFloor()

	local map = Nx.Map:GetMap (1)
	local rid = map and map.RMapId
	if not rid or not IsInInstance() or not Nx.Map:IsInstanceMap (rid) or map.InstMapId ~= rid or #(map.InstMapInfo or {}) < 6 then
		return
	end
	local aid = Nx.IdToAId[rid]
	local x, y = GetPlayerMapPosition ("player")
	if not aid or GetCurrentMapAreaID() ~= aid or (x == 0 and y == 0) then
		return
	end
	return aid, max (GetCurrentMapDungeonLevel() or 1, 1)
end

function Quest:LearnFloor (name)

	local aid, floor = self:GetFloor()
	if not aid or not name or not (Nx.qdb and Nx.qdb.global) then
		return
	end
	local all = Nx.qdb.global.Floors or {}
	Nx.qdb.global.Floors = all
	all[aid] = all[aid] or {}
	if strfind (name, "^%d+:%d+$") and all[aid][name] and all[aid][name] ~= floor then
		floor = 0				-- An objective that is on several floors
	end
	if all[aid][name] ~= floor then
		all[aid][name] = floor
		self.FloorSet = nil
	end
end

-- An objective got further: it is on this floor

local progress = {}

function Quest:WatchObjectives()

	local inside = self:GetFloor()
	for qi = 1, GetNumQuestLogEntries() do
		local _, _, _, _, isHeader, _, _, _, id = GetQuestLogTitle (qi)
		if not isHeader and id then
			for i = 1, GetNumQuestLeaderBoards (qi) do
				local text, _, done = GetQuestLogLeaderBoard (i, qi)
				local key = id .. ":" .. i
				local num = text and tonumber (strmatch (text, "(%d+)%s*/%s*%d+")) or done and 1 or 0
				if inside and progress[key] and num > progress[key] then
					self:LearnFloor (key)
				end
				progress[key] = num
			end
		end
	end
end

local function IndexFloors (aid)

	for _, e in ipairs (floorIndexes[aid] or {}) do			-- More quests were loaded: start from the data again
		e.T[e.K] = format ("%s%s%s", e.A, e.Y, e.B)
	end
	floorIndex = { Names = {} }
	floorIndexes[aid] = floorIndex
	local function add (t, k, named, key)
		local str = t[k]
		if type (str) ~= "string" then
			return
		end
		local a, zone, y, b = strmatch (str, "^([^|]*|(%d+)|%d+|[^|]*|)([%d%.]+)(.*)$")
		y = tonumber (y)
		if tonumber (zone) == aid and y and y <= 100 and strsub (str, 1, 1) ~= "|" then		-- "|": from FixBossTargets
			floorIndex[#floorIndex + 1] = { T = t, K = k, A = a, Y = y, B = b, Name = named and Quest:UnpackSE (str) or key }
		end
	end
	for id, q in pairs (Nx.Quests) do
		if type (q) == "table" then
			add (q, "Start", true)
			add (q, "End", true)
			for i, obj in pairs (type (q["Objectives"]) == "table" and q["Objectives"] or {}) do
				if type (obj) == "table" then
					for k in pairs (obj) do
						add (obj, k, nil, id .. ":" .. i)
					end
				end
			end
		end
	end
end

function Quest:SetFloors()

	local aid, floor = self:GetFloor()
	local num = self.Sorted and #self.Sorted or 0
	if not aid or num == 0 then
		return
	end

	floorIndex = floorIndexes[aid] or {}
	if floorIndex.Num ~= num then
		IndexFloors (aid)
		floorIndex.Num = num
		for _, e in ipairs (floorIndex) do
			if e.Name then
				floorIndex.Names[e.Name] = true
			end
		end
		self.FloorSet = nil
	end
	local target = UnitName ("target")
	if target and floorIndex.Names[target] and not UnitIsPlayer ("target") and CheckInteractDistance ("target", 4) then
		self:LearnFloor (target)
	end
	if self.FloorSet == aid .. " " .. floor then
		return
	end
	self.FloorSet = aid .. " " .. floor

	local learned = Nx.qdb.global.Floors and Nx.qdb.global.Floors[aid] or {}
	local known = FLOORS[aid] or {}
	for _, e in ipairs (floorIndex) do
		local f = e.Name and (learned[e.Name] or known[e.Name]) or floor
		if f == 0 then
			f = floor
		end
		e.T[e.K] = format ("%s%.2f%s", e.A, e.Y + (f - 1) * 100, e.B)
	end
	if #floorIndex > 0 then
		if self.Watch and self.Watch.Update then
			self.Watch:Update()
		end
		Redraw()
	end
end

---------------------------------------------------------------------------------------
-- The bosses on the instance map, with a mark on the killed ones.
-- Nx.qdb.char.BossKills[area id] = { At = time we were there, K = { [name] = true } }

local function BossKills (aid, make)
	local all = Nx.qdb.char.BossKills
	if not all then
		all = {}
		Nx.qdb.char.BossKills = all
	end
	if make and not all[aid] then
		all[aid] = { At = time(), K = {} }
	end
	return all[aid]
end

local function ClearKills()
	if Nx.qdb.char then
		Nx.qdb.char.BossKills = nil
	end
end

-- An empty dungeon resets in half an hour, a raid once a week

function Quest:AgeBossKills()
	local map = Nx.Map:GetMap (1)
	local inside, typ = IsInInstance()
	local aid = inside and map and Nx.IdToAId[map.RMapId or 0]
	local e = aid and BossKills (aid)
	if e then
		if time() - e.At > (typ == "raid" and 7 * 86400 or 1800) then
			Nx.qdb.char.BossKills[aid] = nil
		else
			e.At = time()
		end
	end
end

function Nx.Map:DrawBosses()

	local frms = self.BossFrms or {}
	self.BossFrms = frms
	for _, f in ipairs (frms) do
		f.Used = nil
	end

	local aid = self.InstMapId and Nx.IdToAId[self.InstMapId]
	local spots = aid and Nx.qdb and Nx.qdb.global and Nx.qdb.global.BossSpots and Nx.qdb.global.BossSpots[aid]
	if spots and self.ScaleDraw > 30 then

		local kills = BossKills (aid)
		local infos = Nx.qdb.global.BossInfo or {}
		local n = 0
		for name, pos in pairs (spots) do
			n = n + 1
			local f = frms[n]
			if not f then
				f = CreateFrame ("Frame", nil, self.Frm)
				frms[n] = f
				f.NxMap = self
				f:SetScript ("OnMouseDown", self.IconOnMouseDown)
				f:SetScript ("OnMouseUp", self.IconOnMouseUp)
				f:SetScript ("OnEnter", self.IconOnEnter)
				f:SetScript ("OnLeave", self.IconOnLeave)
				f:SetScript ("OnHide", self.IconOnLeave)
				f:EnableMouse (true)
				f.texture = f:CreateTexture (nil, "ARTWORK")
				f.texture:SetAllPoints (f)
				f.Check = f:CreateTexture (nil, "OVERLAY")
				f.Check:SetTexture ("Interface\\RAIDFRAME\\ReadyCheck-Ready")
				f.Check:SetWidth (14)
				f.Check:SetHeight (14)
				f.Check:SetPoint ("BOTTOMRIGHT", 4, -4)
			end
			local face = infos[name] and infos[name].Face
			if f.Boss ~= name or (f.FaceTime or 0) < GetTime() then		-- The picture may load late
				f.Boss = name
				f.FaceTime = GetTime() + 5
				if face and face ~= 0 then
					SetPortraitTexture (f.texture, face)
				else
					f.texture:SetTexture ("Interface\\TargetingFrame\\UI-TargetingFrame-Skull")
				end
			end
			local killed = kills and kills.K[name]
			f.texture:SetDesaturated (killed)
			f.texture:SetVertexColor (1, 1, 1, killed and .6 or 1)
			if killed then
				f.Check:Show()
			else
				f.Check:Hide()
			end
			local x, y = Nx.Split ("|", pos)
			local wx, wy = self:GetWorldPos (self.InstMapId, tonumber (x), tonumber (y))
			f:SetFrameLevel (self.Level + 3)
			f.NXType = 4000
			f.NXData = { Name = name, X = wx, Y = wy, AId = aid }
			f.NxTip = killed and name .. "\n|cff80ff80Killed" or name
			f.Used = self:ClipFrameW (f, wx, wy, 24, 24, 0)
		end
	end

	for _, f in ipairs (frms) do
		if not f.Used then
			f:Hide()
		end
	end
end

function Nx.Map:OpenBossMenu (boss)

	if not boss then
		return
	end
	self.MenuBoss = boss
	if not self.BossMenu then
		local menu = Nx.Menu:Create (self.Frm)
		self.BossMenu = menu
		menu:AddItem (0, "Goto", function()
			local b = self.MenuBoss
			if Nx.Quest.Watch then
				Nx.Quest.Watch:ClearAutoTarget()
			end
			self:SetTarget ("Goto", b.X, b.Y, b.X, b.Y, false, 0, b.Name)
		end)
		self.BossMenuKill = menu:AddItem (0, "Mark as killed", function()
			local b = self.MenuBoss
			local e = BossKills (b.AId, true)
			e.K[b.Name] = not e.K[b.Name] or nil
		end)
	end
	local e = BossKills (boss.AId)
	self.BossMenuKill:SetText (e and e.K[boss.Name] and "Mark as alive" or "Mark as killed")
	self.BossMenu:Open()
end

do
	local reset = INSTANCE_RESET_SUCCESS and "^" .. gsub (gsub (INSTANCE_RESET_SUCCESS, "([%.%-%(%)])", "%%%1"), "%%s", ".+") .. "$"
	local grouped
	local f = CreateFrame ("Frame")
	f:RegisterEvent ("COMBAT_LOG_EVENT_UNFILTERED")
	f:RegisterEvent ("CHAT_MSG_SYSTEM")
	f:RegisterEvent ("GROUP_ROSTER_UPDATE")
	f:RegisterEvent ("PLAYER_ENTERING_WORLD")
	f:SetScript ("OnEvent", function (self, event, arg1, what, _, _, _, _, _, _, dead)
		if not (Nx.qdb and Nx.qdb.char and Nx.qdb.global) then
			return
		end
		if event == "COMBAT_LOG_EVENT_UNFILTERED" then
			if what ~= "UNIT_DIED" or not dead or not Nx.qdb.global.BossSpots or not IsInInstance() then
				return
			end
			local map = Nx.Map:GetMap (1)
			local aid = map and Nx.IdToAId[map.RMapId or 0]
			local infos = Nx.qdb.global.BossInfo or {}
			for name in pairs (aid and Nx.qdb.global.BossSpots[aid] or {}) do
				if dead == name or infos[name] and dead == infos[name].Creature then
					BossKills (aid, true).K[name] = true
				end
			end
		elseif event == "CHAT_MSG_SYSTEM" then
			if reset and type (arg1) == "string" and strfind (arg1, reset) then
				ClearKills()
			end
		else
			local now = IsInGroup()
			if grouped and not now then		-- The next group gets a new instance
				ClearKills()
			end
			grouped = now
		end
	end)
end

local live = CreateFrame ("Frame")
local tick = 0
live:SetScript ("OnUpdate", function (self, elapsed)

	self.Left = (self.Left or 0) - elapsed
	if self.Left > 0 then
		return
	end
	self.Left = .2
	if not (Nx.qdb and Nx.db) then
		return
	end
	Quest:ReadMinimapTip()
	tick = tick + 1
	if tick % 3 == 0 then
		Quest:CheckPlates()
	end
	if tick % 10 == 0 and Nx.QInit then
		Quest:ReadBossSpots()
		Quest:WatchObjectives()
		Quest:SetFloors()
		Quest:FixBossTargets()
		Quest:AgeBossKills()
	end
end)
