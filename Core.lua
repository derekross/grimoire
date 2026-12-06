local addonName, ns = ...

local C_Container, C_Item, C_Spell, C_SpellBook = C_Container, C_Item, C_Spell, C_SpellBook
local InCombatLockdown, GetTime = InCombatLockdown, GetTime

local Grimoire = CreateFrame("Frame", "GrimoireCore")
ns.Grimoire = Grimoire
_G.Grimoire = ns

ns.defaults = {
	showBar = true,
	locked = false,
	point = { "CENTER", "UIParent", "CENTER", 0, -220 },
	scale = 1,
	buttonSize = 36,
	spacing = 4,
	vertical = false,
	ring = false, -- book in the center, buttons in a circle around it
	ringStyle = "grimoire", -- ring look: grimoire (Grimoire's art) | round (flat) | square
	ringAngle = 90, -- degrees; 90 = first button at the top
	ringRadius = 1,
	ringClockwise = true,
	menuAutoHide = 2, -- seconds after the mouse leaves an open menu
	bookMode = "shards", -- shards | soulstone | mana
	tomeColor = "Void", -- Void | Shadow | Fel | Blood (Grimoire ring style)

	-- Visibility
	visibility = "always", -- always | combat
	hideResting = false, -- hide in cities and inns (out of combat)
	fadeOut = false, -- fade when the mouse isn't over the bar
	fadeAlpha = 0.25,

	rangeTint = true, -- red icons when the target is out of range
	lifeTapReminder = true,
	lifeTapMana = 50, -- glow Life Tap out of combat below this mana %...
	lifeTapHealth = 70, -- ...when health is above this %

	-- Other addons
	broker = true, -- LibDataBroker feed (Titan Panel, Bazooka, ...)
	masque = true, -- let Masque skin square buttons

	-- Group coordination (Grimoire users share these over an addon channel)
	acceptCurseAssignments = true,
	shareSoulstones = true,
	hsRequests = true,
	hsKeywords = "hs, healthstone, hs pls, need hs",
	hsAutoReply = true,
	hidden = {}, -- bar button key -> true to hide it
	shardLow = 3,
	shardCap = 0, -- 0 = off
	sortShards = true,
	shardBag = "soul", -- soul = soul bags only; "0".."4" = that bag as well
	tradeOnRightClick = true,
	weaponWarnMinutes = 5,
	defaults = { Control = 2 }, -- menu key -> entry index picked as that menu's default (Control: Fear)
	armorReminder = true,
	armorWarnSeconds = 60, -- warn this long before armor runs out (0 = off)
	armorWarnSound = true,
	armorMissingAlert = true, -- sound and message when no armor is on (out of combat)
	armorNagSeconds = 60, -- repeat that alert this often until you recast (0 = once)

	-- Timers and alerts
	timers = true,
	soulstoneTimer = true,
	creatureAlert = true,
	fearAlert = true,
	shadowTranceAlert = true,
	shadowTranceSound = true,

	-- Summoning
	summonAnnounce = true,
	summonMessage = "Summoning %t, please click the portal!",
	summonQueue = true,
	summonKeywords = "123, summon, summ, sum pls, port pls",
	summonSync = true,

	-- Chat messages ("speech"): sent to party/raid only; open-world /say is blocked for addons.
	speech = {
		soulstone = true,
		soulstoneWhisper = true,
		demon = false,
		mount = false,
	},
}

-- Secret values (Midnight/Forever addon restrictions) can't be compared or stored.
local issecretvalue = issecretvalue or function() return false end
function ns.Safe(value)
	if issecretvalue(value) then return nil end
	return value
end

local function CopyDefaults(src, dst)
	for k, v in pairs(src) do
		if type(v) == "table" then
			if type(dst[k]) ~= "table" then dst[k] = {} end
			CopyDefaults(v, dst[k])
		elseif dst[k] == nil then
			dst[k] = v
		end
	end
	return dst
end

function ns.Print(...)
	print("|cff9482c9Grimoire:|r", ...)
end

-- Event dispatch: modules call ns:On(event, handler) -------------------------------

local handlers = {}
local unitEvents = {
	UNIT_INVENTORY_CHANGED = true, UNIT_PET = true, UNIT_AURA = true,
	UNIT_SPELLCAST_SENT = true, UNIT_SPELLCAST_START = true, UNIT_SPELLCAST_SUCCEEDED = true,
	UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_CHANNEL_START = true,
	UNIT_POWER_FREQUENT = true, UNIT_MAXPOWER = true, UNIT_HEALTH = true,
}

function ns:On(event, handler)
	if not handlers[event] then
		handlers[event] = {}
		if ns.ready then
			if unitEvents[event] then
				Grimoire:RegisterUnitEvent(event, "player")
			else
				Grimoire:RegisterEvent(event)
			end
		end
	end
	table.insert(handlers[event], handler)
end

local function Dispatch(event, ...)
	for _, handler in ipairs(handlers[event] or {}) do
		handler(event, ...)
	end
end
ns.Dispatch = Dispatch

-- Spell knowledge -------------------------------------------------------------

-- Several checks, because Forever's client doesn't always report a newly learned rank
-- through C_SpellBook.IsSpellKnown alone.
local function IsKnown(spellID)
	if not spellID then return false end
	if C_SpellBook.IsSpellKnown(spellID) then return true end
	if IsPlayerSpell and IsPlayerSpell(spellID) then return true end
	if IsSpellKnownOrOverridesKnown and IsSpellKnownOrOverridesKnown(spellID) then return true end
	return IsSpellKnown and IsSpellKnown(spellID) or false
end
ns.IsKnown = IsKnown

-- Highest known rank of a spell entry ({ ranks = { id, ... } } or { spell = id }).
function ns.BestSpell(entry)
	if entry.spell then return IsKnown(entry.spell) and entry.spell or nil end
	local best
	for _, id in ipairs(entry.ranks) do
		if IsKnown(id) then best = id end
	end
	if not best and entry.fallback then
		return ns.BestSpell({ ranks = entry.fallback })
	end
	return best
end

-- Rank index (1-based) of a spell ID within an entry, for per-rank data like durations.
function ns.RankOf(entry, spellID)
	for i, id in ipairs(entry.ranks or {}) do
		if id == spellID then return i end
	end
end

ns.known = {}  -- stone family -> { rank = n, spellID = id }
ns.demons = {} -- ordered list of known demon entries from ns.Data.demons

-- Every learned spell in the spellbook: spellID -> name. Unlearned (future) spells are left out.
function ns.SpellBookSpells()
	local spells = {}
	local bank = Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
	local futureType = Enum.SpellBookItemType and Enum.SpellBookItemType.FutureSpell
	for line = 1, (C_SpellBook.GetNumSpellBookSkillLines and C_SpellBook.GetNumSpellBookSkillLines() or 0) do
		local info = C_SpellBook.GetSpellBookSkillLineInfo(line)
		if info and info.itemIndexOffset and info.numSpellBookItems then
			for index = info.itemIndexOffset + 1, info.itemIndexOffset + info.numSpellBookItems do
				local item = C_SpellBook.GetSpellBookItemInfo(index, bank)
				if item and item.spellID and item.name and (not futureType or item.itemType ~= futureType) then
					spells[item.spellID] = item.name
				end
			end
		end
	end
	return spells
end

-- Mount journal ID for a mount spell the player has collected, or nil.
function ns.JournalMount(spellID)
	local journal = C_MountJournal
	if not (journal and journal.GetMountFromSpell and journal.GetMountInfoByID) then return nil end
	local mountID = journal.GetMountFromSpell(spellID)
	if not mountID then return nil end
	local isCollected = select(11, journal.GetMountInfoByID(mountID))
	return isCollected and mountID or nil
end

-- The best warlock mount the player has: spellID, plus a mount journal ID when the mount
-- lives in Collections rather than the spellbook. Forever's client keeps Felsteed in the
-- mount journal; casting it as a spell from a secure button does nothing.
function ns.FindMount()
	local book = ns.SpellBookSpells()
	for _, id in ipairs(ns.Data.mounts) do
		local mountID = ns.JournalMount(id)
		if mountID then return id, mountID end
		if book[id] or C_SpellBook.IsSpellKnown(id) then return id end
	end
end

function ns:ScanSpells()
	for family, ranks in pairs(ns.Data.stones) do
		local best
		for i, rank in ipairs(ranks) do
			if IsKnown(rank.spell) then best = i end
		end
		ns.known[family] = best and { rank = best, spellID = ranks[best].spell } or nil
	end

	wipe(ns.demons)
	for _, demon in ipairs(ns.Data.demons) do
		if IsKnown(demon.spell) then
			table.insert(ns.demons, demon)
		end
	end

	ns.mount, ns.mountJournalID = ns.FindMount()

	ns.hasFelDomination = IsKnown(ns.Data.felDomination)
	ns.hasRitual = IsKnown(ns.Data.ritualOfSummoning)
	ns.hasPortal = ns.Data.portalOfSummoning and IsKnown(ns.Data.portalOfSummoning) or false
end

-- Bag scan ----------------------------------------------------------------------

-- itemID -> family, rank. Unknown IDs fall back to an exact English name match so
-- a Forever re-ID doesn't silently break detection.
local itemIndex, nameIndex = {}, {}
local function BuildIndex()
	for family, ranks in pairs(ns.Data.stones) do
		for i, rank in ipairs(ranks) do
			if rank.item then itemIndex[rank.item] = { family = family, rank = i } end
			for _, alt in ipairs(rank.alt or {}) do itemIndex[alt] = { family = family, rank = i } end
			if rank.itemName then nameIndex[rank.itemName] = { family = family, rank = i } end
		end
	end
end

local function Classify(itemID)
	local entry = itemIndex[itemID]
	if entry ~= nil then
		if entry then return entry.family, entry.rank end
		return
	end
	local name = C_Item.GetItemNameByID(itemID)
	if not name then return end -- not cached yet; try again on the next scan
	entry = nameIndex[name] or false
	itemIndex[itemID] = entry
	if entry then return entry.family, entry.rank end
end

local SOUL_BAG = 0x0004 -- bag family flag for soul bags

local function IsSoulBag(bag)
	if bag == 0 then return false end
	local _, family = C_Container.GetContainerNumFreeSlots(bag)
	family = ns.Safe(family)
	return family and bit.band(family, SOUL_BAG) ~= 0 or false
end

ns.shards = 0
ns.stones = {} -- family -> { itemID, rank, count, bag, slot }

function ns:ScanBags()
	local shards, stones = 0, {}
	local shardID = ns.Data.soulShard
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			local itemID = info and ns.Safe(info.itemID)
			if itemID == shardID then
				shards = shards + (ns.Safe(info.stackCount) or 1)
			elseif itemID then
				local family, rank = Classify(itemID)
				if family then
					local current = stones[family]
					if not current or rank > current.rank then
						stones[family] = { itemID = itemID, rank = rank, bag = bag, slot = slot }
					end
				end
			end
		end
	end
	for _, stone in pairs(stones) do
		stone.count = C_Item.GetItemCount(stone.itemID)
	end
	if ns.shards and shards > ns.shards and ns.sessionShards and GetTime() > (ns.sessionStart or 0) then
		ns.sessionShards = ns.sessionShards + (shards - ns.shards)
	end
	ns.shards, ns.stones = shards, stones
end

-- Every bag slot holding a soul shard, last bag/slot first so deletions take
-- shards from the end of the bags.
function ns:ShardSlots()
	local slots = {}
	for bag = NUM_BAG_SLOTS, 0, -1 do
		for slot = C_Container.GetContainerNumSlots(bag), 1, -1 do
			local info = C_Container.GetContainerItemInfo(bag, slot)
			if info and ns.Safe(info.itemID) == ns.Data.soulShard then
				table.insert(slots, { bag = bag, slot = slot })
			end
		end
	end
	return slots
end

-- Where shards belong: soul bags always, plus the bag picked in the options.
local function IsShardHome(bag)
	return IsSoulBag(bag) or tostring(bag) == ns.db.shardBag
end

-- Moves one stray shard home per bag update; the next BAG_UPDATE_DELAYED moves the
-- next one, which keeps us clear of item locks. Runs while the option is on, or
-- once through after a manual sort (ns:SortShardsNow).
function ns:SortShards()
	if not (ns.db.sortShards or ns.sortingNow) or InCombatLockdown() or CursorHasItem() then return end
	local stray
	for _, pos in ipairs(ns:ShardSlots()) do
		if not IsShardHome(pos.bag) then
			stray = pos
			break
		end
	end
	local target
	if stray then
		for bag = 0, NUM_BAG_SLOTS do
			if IsShardHome(bag) then
				for slot = 1, C_Container.GetContainerNumSlots(bag) do
					if not C_Container.GetContainerItemInfo(bag, slot) then
						target = { bag = bag, slot = slot }
						break
					end
				end
			end
			if target then break end
		end
	end
	if stray and target then
		local info = C_Container.GetContainerItemInfo(stray.bag, stray.slot)
		if info and not ns.Safe(info.isLocked) then
			C_Container.PickupContainerItem(stray.bag, stray.slot)
			C_Container.PickupContainerItem(target.bag, target.slot)
			ClearCursor()
		end
		return
	end
	if ns.sortingNow then
		ns.sortingNow = nil
		ns.Print(stray and "No free slot left in your shard bags." or "Shards sorted.")
	end
end

function ns:SortShardsNow()
	if InCombatLockdown() then return ns.Print("Can't move shards in combat.") end
	ns.sortingNow = true
	ns:SortShards()
end

-- Mouse-wheel step for the shard cap; updates the book without popping the delete
-- prompt mid-scroll (it comes up on the next bag update instead).
function ns:StepShardCap(delta)
	local cap = math.max(0, math.min(32, (ns.db.shardCap or 0) + delta))
	if cap == ns.db.shardCap then return end
	ns.db.shardCap = cap
	ns.lastCapPrompt = nil
	StaticPopup_Hide("GRIMOIRE_DELETE_SHARDS")
	if ns.UpdateVisuals then ns:UpdateVisuals() end
end

-- Main hand temporary enchant (Firestone/Spellstone in Forever).
function ns:WeaponEnchantState()
	local enchants = C_Item.GetWeaponEnchantInfo(Enum.WeaponSlot.MainHand)
	local best
	for _, enchant in pairs(enchants or {}) do
		local has, left = ns.Safe(enchant.hasEnchant), ns.Safe(enchant.timeLeft)
		if has and left and (not best or left > best) then best = left end
	end
	return best and best / 1000 or nil -- seconds left, or nil when none
end

-- Reads one aura by spell ID. The aura API can raise an error itself when the data is
-- secret (seen on Retail), so the call is protected. Returns aura, readable: when
-- readable is false the aura may or may not be there.
function ns.ReadAura(unit, spellID)
	local ok, aura
	if unit == "player" then
		ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
	else
		ok, aura = pcall(C_UnitAuras.GetUnitAuraBySpellID, unit, spellID)
	end
	if not ok or issecretvalue(aura) then return nil, false end
	return aura, true
end

-- True when the player has none of the given spell IDs as an aura. Only meaningful
-- out of combat, where aura data isn't secret; returns nil when it can't tell.
function ns:MissingAura(spellIDs)
	if InCombatLockdown() then return nil end
	for _, id in ipairs(spellIDs) do
		local aura, readable = ns.ReadAura("player", id)
		if not readable then return nil end
		if aura then return false end
	end
	return true
end

-- Combat-safe update scheduling -----------------------------------------------

function ns:Refresh()
	ns:ScanBags()
	if InCombatLockdown() then
		ns.secureDirty = true
	elseif ns.UpdateSecure then
		ns:UpdateSecure()
	end
	if ns.UpdateVisuals then ns:UpdateVisuals() end
	if ns.UpdateDataText then ns:UpdateDataText() end
	if ns.UpdateBroker then ns:UpdateBroker() end
	ns:CheckShardCap()
	ns:SortShards()
end

-- Marks secure state stale; it's rebuilt now, or when combat ends.
function ns:RequestSecureUpdate()
	if InCombatLockdown() then
		ns.secureDirty = true
	elseif ns.UpdateSecure then
		ns:UpdateSecure()
	end
end

-- Shard cap ---------------------------------------------------------------------

StaticPopupDialogs.GRIMOIRE_DELETE_SHARDS = {
	text = "%s", -- StaticPopup only formats two arguments, so the message is built beforehand
	button1 = DELETE,
	button2 = CANCEL,
	OnAccept = function(_, data)
		-- The count may have changed since the prompt; never go below the cap.
		ns:ScanBags()
		local extra = ns.shards - (ns.db.shardCap or 0)
		if ns.db.shardCap > 0 and extra > 0 then ns:DeleteShards(math.min(data or 0, extra)) end
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

function ns:CheckShardCap()
	local cap = ns.db and ns.db.shardCap or 0
	if cap <= 0 or InCombatLockdown() then
		StaticPopup_Hide("GRIMOIRE_DELETE_SHARDS")
		return
	end
	local extra = ns.shards - cap
	if extra <= 0 then
		ns.lastCapPrompt = nil
		StaticPopup_Hide("GRIMOIRE_DELETE_SHARDS")
		return
	end
	-- Prompt once per new shard count so a dismissed prompt doesn't nag.
	if ns.lastCapPrompt == ns.shards then return end
	ns.lastCapPrompt = ns.shards
	local text = ("Grimoire: you have %d Soul Shards. Delete %d to get back to %d?"):format(ns.shards, extra, cap)
	StaticPopup_Show("GRIMOIRE_DELETE_SHARDS", text, nil, extra)
end

local capCheckTimer
function ns:RequestShardCapCheck()
	if capCheckTimer then capCheckTimer:Cancel() end
	capCheckTimer = C_Timer.NewTimer(1, function()
		capCheckTimer = nil
		ns:CheckShardCap()
	end)
end

-- True when the cursor holds the given item. Checked before every delete, so a slot
-- that changed since it was scanned (a shard being sorted, say) never loses its item.
local function CursorHolds(itemID)
	local kind, id = GetCursorInfo()
	return kind == "item" and id == itemID
end

-- Deletes up to count shards, loose ones before those in soul bags. The game only
-- allows DeleteCursorItem from a player click, so this runs from the popup's button.
function ns:DeleteShards(count)
	if InCombatLockdown() or not count or count <= 0 then return end
	local slots = ns:ShardSlots()
	table.sort(slots, function(a, b)
		local sa, sb = IsSoulBag(a.bag), IsSoulBag(b.bag)
		if sa ~= sb then return sb end
		if a.bag ~= b.bag then return a.bag > b.bag end
		return a.slot > b.slot
	end)
	ClearCursor()
	local deleted = 0
	for _, pos in ipairs(slots) do
		if deleted >= count then break end
		local info = C_Container.GetContainerItemInfo(pos.bag, pos.slot)
		local stack = info and ns.Safe(info.stackCount) or 1
		local take = math.min(stack, count - deleted)
		if take < stack then
			C_Container.SplitContainerItem(pos.bag, pos.slot, take)
		else
			C_Container.PickupContainerItem(pos.bag, pos.slot)
		end
		if CursorHolds(ns.Data.soulShard) then
			DeleteCursorItem()
			deleted = deleted + take
		end
		ClearCursor()
	end
	if deleted < count then
		ns.Print(("Deleted %d of %d shards; some were locked. Try again in a moment."):format(deleted, count))
	end
end

-- Stone upgrade (delete the outdated stone) ------------------------------------

StaticPopupDialogs.GRIMOIRE_DELETE_STONE = {
	text = "Grimoire: delete your outdated %s so you can make a new one?",
	button1 = DELETE,
	button2 = CANCEL,
	OnAccept = function(_, data)
		if InCombatLockdown() then return end
		local stone = ns.stones[data]
		if not stone then return end
		ClearCursor()
		C_Container.PickupContainerItem(stone.bag, stone.slot)
		if CursorHolds(stone.itemID) then DeleteCursorItem() end
		ClearCursor()
	end,
	timeout = 0,
	whileDead = true,
	hideOnEscape = true,
	preferredIndex = 3,
}

function ns:IsOutdated(family)
	local stone, known = ns.stones[family], ns.known[family]
	return stone and known and stone.rank < known.rank or false
end

function ns:PromptUpgrade(family)
	if InCombatLockdown() or not ns:IsOutdated(family) then return end
	local name = C_Item.GetItemNameByID(ns.stones[family].itemID) or family
	StaticPopup_Show("GRIMOIRE_DELETE_STONE", name, nil, family)
end

-- Healthstone trade --------------------------------------------------------------

function ns:TradeHealthstone()
	if InCombatLockdown() or not ns.stones.healthstone then return end
	if not (UnitIsPlayer("target") and UnitIsFriend("player", "target") and not UnitIsUnit("target", "player")) then
		ns.Print("Target a friendly player to trade them a healthstone.")
		return
	end
	if TradeFrame and TradeFrame:IsShown() then
		ns:PlaceHealthstoneInTrade()
	else
		ns.pendingTrade = GetTime()
		InitiateTrade("target")
	end
	return true
end

function ns:PlaceHealthstoneInTrade()
	ns:ScanBags() -- the slot may have changed since the last scan
	local stone = ns.stones.healthstone
	if not stone then return end
	ClearCursor()
	C_Container.PickupContainerItem(stone.bag, stone.slot)
	if CursorHolds(stone.itemID) then
		ClickTradeButton(1)
	end
	ClearCursor()
end

-- Units ------------------------------------------------------------------------

function ns.SafeUnitName(unit)
	if not UnitExists(unit) then return end
	return ns.Safe(UnitName(unit))
end

function ns:SoulstoneTargetName()
	if UnitExists("mouseover") and UnitCanAssist("player", "mouseover") and not UnitIsDead("mouseover") then
		return ns.SafeUnitName("mouseover")
	elseif UnitExists("target") and UnitCanAssist("player", "target") and not UnitIsDead("target") then
		return ns.SafeUnitName("target")
	end
	return ns.SafeUnitName("player")
end

function ns.GroupChannel()
	if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) and not IsInGroup(LE_PARTY_CATEGORY_HOME) then return "INSTANCE_CHAT" end
	if IsInRaid() then return "RAID" end
	if IsInGroup() then return "PARTY" end
end

-- Events --------------------------------------------------------------------------

local function OnLogin()
	local _, class = UnitClass("player")
	if class ~= "WARLOCK" then
		Grimoire:UnregisterAllEvents()
		return
	end
	GrimoireDB = GrimoireDB or {}
	if GrimoireDB.roundButtons == false then GrimoireDB.ringStyle = GrimoireDB.ringStyle or "square" end
	GrimoireDB.roundButtons = nil -- replaced by ringStyle
	GrimoireDB = CopyDefaults(ns.defaults, GrimoireDB)
	-- 0.2.6: Subjugate Demon (Control entry 4) moved to the Demons menu and the Summoning
	-- button into Buffs. Menu defaults are saved by position, so Death Coil shifts 5 -> 4.
	if not GrimoireDB.menuLayout026 then
		local control = GrimoireDB.defaults.Control
		if control == 4 then GrimoireDB.defaults.Control = nil
		elseif control == 5 then GrimoireDB.defaults.Control = 4 end
		GrimoireDB.hidden.Ritual = nil
		GrimoireDB.menuLayout026 = true
	end
	GrimoireCharDB = GrimoireCharDB or {}
	ns.db = GrimoireDB
	ns.char = GrimoireCharDB
	BuildIndex()
	ns:ScanSpells()
	ns:ScanBags()
	ns.sessionShards = 0
	ns.sessionStart = GetTime() + 5
	ns:CreateBar()
	if ns.SetupOptions then ns:SetupOptions() end
	-- ElvUI styles the bar once it has initialized; otherwise style it now.
	if ns.SetupElvUI then ns:SetupElvUI() else ns:ApplyStyle() end

	ns.ready = true
	for event in pairs(handlers) do
		if unitEvents[event] then
			Grimoire:RegisterUnitEvent(event, "player")
		else
			pcall(Grimoire.RegisterEvent, Grimoire, event) -- some events don't exist on every client
		end
	end
	ns:Refresh()
end

-- Modules add an init function that runs once the bar exists and is styled
-- (so their frames pick up the theme, e.g. ElvUI's fonts).
function ns:Module(init)
	ns.modules = ns.modules or {}
	table.insert(ns.modules, init)
end

function ns:StartModules()
	if ns.modulesStarted then return end
	ns.modulesStarted = true
	for _, init in ipairs(ns.modules or {}) do init() end
end

ns:On("SPELLS_CHANGED", function()
	ns:ScanSpells()
	ns:Refresh()
end)
-- A new rank can land after SPELLS_CHANGED has fired; rescan once the spellbook has settled.
for _, event in ipairs({ "LEARNED_SPELL_IN_TAB", "LEARNED_SPELL_IN_SKILL_LINE", "PLAYER_LEVEL_UP", "NEW_MOUNT_ADDED" }) do
	ns:On(event, function()
		C_Timer.After(1, function() ns:ScanSpells(); ns:Refresh() end)
	end)
end
ns:On("PLAYER_ENTERING_WORLD", function() ns:Refresh() end)
ns:On("BAG_UPDATE_DELAYED", function() ns:Refresh() end)
ns:On("PLAYER_REGEN_ENABLED", function()
	ns.secureDirty = nil -- Refresh rebuilds the secure state out of combat
	if ns.dragStopPending and ns.FinishDrag then ns.FinishDrag() end
	ns:Refresh()
end)
ns:On("PLAYER_REGEN_DISABLED", function()
	if ns.CloseMenus then ns:CloseMenus() end
	StaticPopup_Hide("GRIMOIRE_DELETE_SHARDS")
end)
ns:On("TRADE_SHOW", function()
	if ns.pendingTrade and GetTime() - ns.pendingTrade < 10 then
		ns.pendingTrade = nil
		ns:PlaceHealthstoneInTrade()
	end
end)
local function Visuals() if ns.UpdateVisuals then ns:UpdateVisuals() end end
ns:On("BAG_UPDATE_COOLDOWN", Visuals)
ns:On("UNIT_INVENTORY_CHANGED", Visuals)
ns:On("UNIT_PET", Visuals)
ns:On("UPDATE_BINDINGS", Visuals)

Grimoire:SetScript("OnEvent", function(_, event, ...)
	if event == "PLAYER_LOGIN" then
		OnLogin()
	else
		Dispatch(event, ...)
	end
end)
Grimoire:RegisterEvent("PLAYER_LOGIN")

-- Weapon enchants and the armor reminder have no reliable event, so poll cheaply.
C_Timer.NewTicker(5, function()
	if ns.UpdateWeaponGlow then ns:UpdateWeaponGlow() end
	if ns.UpdateArmorGlow then ns:UpdateArmorGlow() end
end)
