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

	if event == "GOSSIP_SHOW" then

		-- title, level, isTrivial, isDaily, isRepeatable, isLegendary
		local t = { GetGossipAvailableQuests() }
		local offers = {}
		for i = 1, select ("#", GetGossipAvailableQuests()), 6 do
			tinsert (offers, { T = t[i], L = tonumber (t[i + 1]), D = t[i + 3] and true or nil, R = t[i + 4] and true or nil })
		end
		Quest:LearnGiver (offers)

	elseif event == "QUEST_GREETING" then

		local offers = {}
		for i = 1, GetNumAvailableQuests() do
			local _, daily, repeatable = GetAvailableQuestInfo (i)
			tinsert (offers, { T = GetAvailableTitle (i), L = GetAvailableLevel (i), D = daily and true or nil, R = repeatable and true or nil })
		end
		Quest:LearnGiver (offers)

	elseif event == "QUEST_DETAIL" then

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
-- If the database says something very different, the game is right: a server can differ from
-- the database, and some of the data is simply wrong.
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
	if all[key] and all[key].Game == point then
		if not all[key].Fixed or quest["Checked" .. key] then
			return
		end
	end
	quest["Checked" .. key] = true

	local old, best
	if isComplete then
		old = quest["End"]
		best = old and YardsTo (old, zone, x, y, width)
		local fixed = not best or best > END_YARDS
		if fixed then
			quest["End"] = format ("%s|%s|32|%.2f|%.2f", old and Nx.Split ("|", old) or "", zone, x, y)
		end
		all[key] = { Title = title, Game = point, DB = old, Yards = best and floor (best), Fixed = fixed or nil }
	else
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
