<div align="center">

# 🌿 Forever Druid Toolkit

**Small, focused addons and macros for Druids (and healers) in WoW Forever.**
Resto, Balance or Feral: tools that show you what matters, without the clutter.

[**⬇ Download the latest release**](https://github.com/solus-wow/forever-druid-addons/releases/latest/download/ForeverDruidToolkit.zip)

</div>

---

## What's inside

### 🍃 HoTTarget (Restoration)
Keep one NPC alive with HoTs: made for **Ala'ro**.
- Big **Rejuvenation / Regrowth** countdowns you can read mid-fight (white → yellow → red)
- When a HoT expires, the moment **Bloom** heals, the icon flashes green **BLOOM: recast** with a sound
- Works through the included macros, so your mouseover healing and current target are never touched

### 💧 Innervate Follow (Restoration / any Druid)
Look after your healing partner's mana.
- Their **mana bar** plus a one-click **Innervate** button (works in combat)
- The button **glows** when they drop under 20% and Innervate is ready
- Pop-out list of every mana user in the group: click a name to switch

### 🌪️ Hurricane Staff (Balance / any Druid)
Big Hurricane, normal weapons the rest of the time.
- One macro: your **Hurricane staff** goes on and Hurricane starts
- When the channel ends (finished, moved, interrupted, failed) your **normal weapons go straight back**
- Works in combat; no other addons needed

### 🎛️ GearModes (any class)
One button per role: Tank / DPS / Heal / Farm, you name them.
- Click a mode: equips its **ItemRack set** and picks its **Trinketeer profile**
- The lit button = the set you're actually wearing
- A red bar warns when your **talents don't match** the mode (click it to switch spec)
- Big red **GEAR IS OFF-SPEC** warning when the gear you're wearing belongs to your other talent spec (click it to fix; toggle in `/gm`)
- **Solo/party split** per mode: tick it and the mode gets a Solo row. With the **SOLO** toggle (top of the bar) on and nobody in your group, the Solo set goes on *top* of the normal set - it only needs the slots that differ (e.g. a defensive ring + cloak for solo farming). Joining a group switches back to party gear by itself
- Options window (`/gm`): icon, name, spec, set, profile and a **keybind** per mode
- Druids: tick *Druid tricks* and each mode's key also shifts you into Cat / Bear / Caster, and your weapon + idol follow your form

### 🔷 ManaDock (any mana class)
Your mana where your eyes are while healing.
- Mana bar **under your party/raid frames** + a row of one-click buttons
- Defaults: self-**Innervate** (druids), **ManaPot** (drink out of combat, best potion in combat; made for you), **Demonic/Dark Rune**, **Mindtap Talisman**, 1 free slot
- Buttons **glow gold** when using them now won't waste mana
- Optional party shouts: "Innervating myself" / "OOM for 1:30"

### ✨ PartyBuffs (any class)
Never forget Thorns on the tank again.
- Small sidebar next to your party frames: tick which buff each person should have
- Missing or expiring buff → a **clickable icon**: one click = one cast on that person (out of combat)
- Also a Ley Line / drink reminder when your mana is low

### 🖱️ MouseoverSpec (Druid)
Blizzard's Mouseover Cast, but only where you want it.
- **ON** in Resto and in Bear form, **OFF** in Cat form, switches by itself on every shapeshift

### ⌨️ Macros
Copy-paste macros in the [`Macros`](Macros) folder:
| Macro | Spec | |
|---|---|---|
| **Hurricane staff** | Any | Staff on + Hurricane, weapons back when it ends (needs Hurricane Staff) |
| **Rejuv / Regrowth on Ala'ro** | Resto | Heals Ala'ro and puts your old target back (feeds HoTTarget) |

---

## Install (2 minutes)

1. **Download** the [zip](https://github.com/solus-wow/forever-druid-addons/releases/latest/download/ForeverDruidToolkit.zip) and **unzip** it.
2. Copy the addon folders you want (`GearModes`, `ManaDock`, `PartyBuffs`, `MouseoverSpec`, `HoTTarget`, `InnervateFollow`, `HurricaneStaff`) into your addons folder:
   - **Windows:** `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`
   - **Mac:** `Applications/World of Warcraft/_forever_/Interface/AddOns`
3. **Restart WoW** (or `/reload`). Tick them in the AddOns list on the character screen.

Only want one? Copy only that folder. Macros don't need installing: open the `.txt`, copy, paste into `/macro`.

> **Moving things on screen:** hold **Shift** and **click-drag** any bar, button row or icon to move it. Positions are saved.
> - **GearModes:** the bar must be unlocked first (`/gm lock` toggles)
> - **HoTTarget / Innervate Follow:** type `/hott test` or `/if test` first so the icons show, then shift-drag them
> - **ManaDock / PartyBuffs:** shift-drag the bar or sidebar any time (`/md reset` puts ManaDock back under your group frames)

---

## GearModes: setup

1. Make your gear sets in **ItemRack** (and profiles in **Trinketeer**, optional).
2. Type `/gm`, add a mode, click its icon / set / profile / spec / key boxes to pick.
3. Click the mode button (or press its key).

| Command | Does |
|---|---|
| `/gm` | options window |
| `/gm 1`..`/gm 6` | activate mode N |
| `/gm solo` | toggle SOLO (also a keybind) |
| `/gm lock` | lock / unlock the bar (unlocked: shift-drag) |
| `/gm undo` / `/gm reset` | restore the last deleted mode / bar to the middle |

## ManaDock: setup

Works out of the box in a group. **Shift-drag** the bar to move it.

| Command | Does |
|---|---|
| `/md` | status + slots |
| `/md set <n> macro <Name>` / `/md set <n> items A, B` | change a button |
| `/md clear <n>` / `/md defaults` | empty a slot / default slots |
| `/md always` | also show when solo |
| `/md shout on\|off` | Innervate / OOM party messages |

## PartyBuffs: setup

Join a party: the sidebar shows next to your party frames. Light the buff icon next to a name to get reminders for them.
`/pb` hides/shows it, `/pb col <buff>` adds a buff column, `/pb move` moves the reminder icons, `/pb test` previews.

## MouseoverSpec

Nothing to set up. `/mos` shows status, `/mos bear off` (or `resto`/`feral`) changes a rule.

## HoTTarget: setup

1. Make the two macros from [`Macros/alaro-rejuvenation.txt`](Macros/alaro-rejuvenation.txt) and [`Macros/alaro-regrowth.txt`](Macros/alaro-regrowth.txt).
2. Type `/hott test`, **shift-drag** the icons where you like, then `/hott test` again.
3. In the fight: when an icon glows **BLOOM: recast**, hit that macro again.

| Command | Does |
|---|---|
| `/hott test` | show / move the icons |
| `/hott sound` | sound on / off |
| `/hott name <npc>` | use it for a different NPC |
| `/hott reset` | icons back to the middle |

Only HoTs cast **through the macros** are tracked. Default durations: Rejuv 15s / Regrowth 27s (talented).

## Hurricane Staff: setup

1. **Wield** your Hurricane staff and type `/hstaff set` (or `/hstaff set <shift-click the staff>`).
2. Put your normal weapons back on and make the macro from [`Macros/hurricane-staff.txt`](Macros/hurricane-staff.txt).
3. Press it: staff on, Hurricane channels, weapons back when it stops.

| Command | Does |
|---|---|
| `/hstaff set [item]` | remember the staff (what you're wielding if no item) |
| `/hstaff` | show the staff + the macro |
| `/hstaff spell <name>` | use it for a different channelled spell (e.g. Tranquility) |

## Innervate Follow: setup

1. In a group, **target your healing partner** and type `/if set` (or `/if set Name`).
2. A small bar appears with their mana and an Innervate button. When it glows, click it.

| Command | Does |
|---|---|
| `/if set [Name]` | pick your partner (your target if no name) |
| `/if pct 20` | change the "low mana" % |
| `/if test` | flash it for 5s; **shift-drag** to move |
| `/if on` / `/if off` / `/if reset` | on / off / reset position |

---

<div align="center">

Made by a Druid, for Druids. Bugs or ideas → open an issue on this page.
MIT licensed, free to use and modify.

</div>
