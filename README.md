# Grimoire

A warlock helper for **World of Warcraft: Forever**, in the spirit of Necrosis.

## Features

- **The grimoire:** a tome on the bar showing your soul shard count. It fills with fel light as shards build up. It also tracks shards gained this session, can sort shards into a soul bag or a bag you choose (Ctrl-click to sort now), and has an optional cap that offers to delete extra shards (always asking first; Ctrl-mouse wheel sets it).
- **Healthstone:** creates your highest learned rank, or uses the stone in your bags. Glows when your stone is outdated; shift-right-click deletes it (with a prompt) so you can make the new rank. Right-click trades it to your friendly target; in combat, right-click creates a new one.
- **Soulstone:** creates the stone, or uses it on your mouseover, then your target, then yourself. A 30-minute timer warns you before it expires. Optionally announces the soulstone to your group and whispers the target.
- **Weapon stone:** left-click for Firestone, right-click for Spellstone. Creates the stone or applies it to your main hand, in or out of combat, and glows when the enchant is missing or about to expire.
- **Curse and Bane menus:** left-click casts your default, right-click opens the menu. In the menu, left-click a spell to cast it and make it the new default, or right-click to cast it once without changing the default. Banes are separate in Forever.
- **Buff menu:** Demon Armor/Skin, Soul Link, Demonic Sacrifice, Shadow Ward, Unending Breath, Detect Invisibility, Eye of Kilrogg, Sense Demons, plus Ritual of Summoning (on your target, with a group announcement) and Portal of Summoning. Demonic Sacrifice and the summoning spells cast once and never become the default. Glows when you have no armor on, or when it has a minute left.
- **Crowd control menu:** Banish, Fear, Howl of Terror, Death Coil. Glows when your target can be banished or subjugated.
- **Demon menu:** the demons you know, plus Subjugate Demon, Inferno and Ritual of Doom (cast once, never the default). Inferno and Ritual of Doom are grey when you have no Infernal Stone or Demonic Figurine. Shift-click a demon to cast Fel Domination first.
- **Mount button:** your best warlock mount, Dreadsteed or Felsteed, summoned from the Mount Journal.
- **Requests:** collects summon requests ("123", "summon") and healthstone requests ("hs") from group chat and whispers. Click a name to target and summon them, or to open a trade with a healthstone. It shows offline, dead, and already-summoned players, and syncs with other Grimoire warlocks.
- **Warlocks panel** (shift-click the book, or `/grim raid`): every Grimoire warlock in your group, their curse, and who holds their soulstone. The leader or an assistant can click a curse to assign it, and that warlock's curse button switches to it.
- **Life Tap button:** shows mana per tap and taps to full. Out of combat it glows when your mana is low and your health is high.
- **Range:** curse, bane and crowd-control icons turn red when your target is out of range.
- **Visibility:** always shown or only in combat, optionally hidden in cities and inns, and optional fading until you mouse over it.
- **Tome colors:** Void, Shadow, Fel and Blood.
- **Timers:** estimated Banish, Fear, Howl, Subjugate and Death Coil bars, started from your own casts, with warnings before Banish and Subjugate end.
- **Armor alerts:** a message and sound 60 seconds before Demon Armor or Demon Skin runs out (counted down even in combat), and an alert when you have no armor on, repeated every minute until you recast. The no-armor check runs out of combat only. Times and sounds are adjustable.
- **Shadow Trance alert** when Nightfall procs.
- **Chat lines** for soulstones, demon summons and mounts. These go to party/raid only; Blizzard blocks addons from using /say in the open world.
- **Keybindings** for every button: Key Bindings → AddOns → Grimoire. With ElvUI, `/kb` hover binding works on Grimoire buttons, including individual spells in the menus.
- **Works with other addons:** a LibDataBroker feed (Titan Panel, Bazooka, ...), an entry in Blizzard's AddOns menu by the minimap, and Masque skins for square buttons.
- **Ring layout:** the book in the center with the buttons in a circle around it, like Necrosis. Start angle, size and direction are adjustable. Menus open outward. Three styles:
  - **Grimoire** (default): Grimoire's own art. A leather tome with a fel sigil sits in an iron bezel whose 20 sockets light up with your soul shards, surrounded by iron-rimmed round buttons.
  - **Flat round:** thin-rimmed round buttons in your ElvUI colors.
  - **Square:** ElvUI's action-button style.
- **Menus** close on their own shortly after the mouse leaves, even in combat. Right-click keeps a menu open (shift-right-click for Curses and Banes).
- **At a glance:** icons turn blue when you're out of mana and grey when you can't cast them. Menu icons show their mana cost. Tooltips show soul shard costs.
- **Book display:** soul shards, your soulstone countdown, or mana. Scroll the mouse wheel over the book to switch.

## ElvUI integration

When ElvUI is loaded:

- Buttons use ElvUI's action-button style.
- The bar has a `/moveui` mover.
- Settings appear under `/ec` → Grimoire.
- A **Soul Shards** datatext can be placed on any panel.

Without ElvUI, Grimoire uses a plain look, and its settings are in Blizzard's AddOns options.

## Commands

`/grim [config | show | hide | lock | unlock | cap <n> | stones | msg <text> | keywords <a, b> | queue | reset]`

`/grim stones` shows which stone ranks Grimoire thinks you know, what is in your bags, and every stone spell in your spellbook with its ID.

## Limitations

Forever applies retail's addon restrictions: auras, health and cooldowns are hidden from addons in combat. Crowd control timers are therefore estimates: they can't see early breaks or resists. DoT timers, threat and low-health alerts aren't possible; use the built-in Cooldown Manager for DoTs.

## Bundled libraries

`Libs/` contains LibStub (public domain), CallbackHandler-1.0 (BSD) and LibDataBroker-1.1 (public domain). Their licenses are unchanged.

## Art

All textures in `Media/` are original and drawn in code by `tools/art/draw.py` (needs Python cairo and ImageMagick). Run `python3 tools/art/draw.py Media` to regenerate them.
