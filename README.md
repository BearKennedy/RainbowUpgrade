![Upgrade Aura: tiered upgrade glows](media/banner.png)

# RainbowUpgrade (Upgrade Aura)

A World of Warcraft add-on, built for **WoW: Forever** (and Classic/Retail clients), that makes gear upgrades glow so you never miss one.

Every piece of gear you can use is scored against what you're wearing. If it's better, its icon lights up, and the glow tells you **how much** better it is:

| Glow | Upgrade size | Look |
|---|---|---|
| 🟫 **Bronze** | 0 – 10% better | An ember: copper rim with a low warmth from beneath |
| ⬜ **Silver** | 10 – 30% better | Moonlight: a still, cool rim with one light gliding around it |
| 🟨 **Gold** | 30 – 60% better | Warm amber that slowly swells, with a rare sweep of polished light |
| ⭐ **Top** | 60%+ better, or fills an empty slot | A gift from above: a shaft of light lands on the item, then it rests under a halo in soft rays (**Divine**, or lit in your **class colour**) |

![The four glows over time](media/glow_preview.png)

---

## Where it works

| Place | What you see |
|---|---|
| **Bags** | Default Blizzard bags *and* [Baganator](https://www.curseforge.com/wow/addons/baganator) |
| **Quest rewards** | Quest reward and choice items (quest giver and quest log), including DialogueUI |
| **Vendors** | Merchant items on every page (not the buyback tab) |
| **Loot window** | World drops, mobs, chests |
| **Need/Greed rolls** | Dungeon and raid group loot |
| **Drop sound** | A sound when an upgrade drops (loot window or Need/Greed roll); better tiers get a bigger sound |
| **Auction House** | Browse results |
| **Item tooltips** | A line like `RainbowUpgrade: Gold upgrade (+42%)` on any item tooltip: chat links, raid loot lists, other players' items |

Every area can be switched on or off individually.

---

## Installation

1. Download or clone this repository.
2. Put the `RainbowUpgrade` folder in your AddOns folder, e.g.
   `D:\World of Warcraft\_forever_\Interface\AddOns\RainbowUpgrade\`
   (use `_retail_`, `_classic_` or `_classic_era_` for other clients).
3. Make sure the folder contains `RainbowUpgrade.toc` directly (not a nested `RainbowUpgrade\RainbowUpgrade\`).
4. Restart the game, or type `/reload`.

```powershell
git clone https://github.com/BearKennedy/RainbowUpgrade.git "D:\World of Warcraft\_forever_\Interface\AddOns\RainbowUpgrade"
```

If the AddOns list says **Incompatible** or **Out of date**, run `/dump select(4, GetBuildInfo())` in game and add that number to the `## Interface:` line in `RainbowUpgrade.toc`.

---

## Usage

### Minimap AddOn menu

RainbowUpgrade appears in the minimap AddOn menu (top right):

| Click | Action |
|---|---|
| Left Click | Open options |
| Right Click | Toggle test mode |

### Slash commands

| Command | What it does |
|---|---|
| `/rgu` | Toggle the add-on on/off |
| `/rgu on` / `/rgu off` | Turn the whole add-on on or off |
| `/rgu <area>` | Toggle one area: `bags`, `quests`, `auction`, `merchant`, `loot`, `tooltip`, `sound` |
| `/rgu on <area>` / `/rgu off <area>` | Turn one area on or off |
| `/rgu config` (or `/rgu options`) | Open the options panel |
| `/rgu test` | Test mode: every bag/loot item (and DialogueUI quest reward) cycles through all four glows |
| `/rgu status` | Show which areas are enabled |
| `/rgu diag` | Diagnostics: bag frames found, items scanned, tier counts, Baganator and DialogueUI status |
| `/rgu debug` | Print hidden errors to chat (for bug reports) |

### Options panel

**Esc → Options → AddOns → RainbowUpgrade** (or `/rgu config`):

- Enable/disable the add-on and each area
- **Top tier style:** Divine (holy light) or Class colour
- **Intensity**, **animation speed** and **bloom size** sliders
- Toggle **icon fill**, **outer bloom** and **sparkles**
- **Sound when an upgrade drops** on/off, with a choice of sounds and a **Test** button for each tier
- **Live preview** of all four tiers (click one to replay it with its drop sound)
- Reset to defaults

---

## How upgrades are decided

1. **Is it gear you can use?** The item must be equippable, meet your level requirement, be an armor type and weapon type your class can use (lighter armor counts too, except on Retail and MoP+), and must not carry only primary stats your spec has no use for (e.g. Intellect for a Rogue).
2. **What would it replace?** The item must beat everything you'd have to take off:
   - Two-handers must beat main hand + off hand together.
   - A one-hander is compared with your two-hander on its own.
   - Shields, held items and off-hand weapons are **never** an upgrade while you have a two-hander equipped.
   - Rings, trinkets and dual-wielded weapons use the slot where you'd gain the most. A ring or trinket you're already wearing is skipped.
3. **Score:** the sum of `stat x weight`. On WoW: Forever each class and talent tree has its own weights; your spec is the tree with the most points (a default is used until you've spent some). Item level is not counted. Weapon DPS is worth about 14 Attack Power per point while leveling, half that in the off-hand, and next to nothing for casters (except wands). Other clients use one generic weight set plus item level.
4. **Tier:** `% better = (new - replaced) / replaced x 100`, mapped to bronze/silver/gold/top. Filling an empty slot is always top tier.

Weights are derived from [pawn-forever](https://github.com/turlockmike/pawn-forever) and [wowsims/forever](https://github.com/wowsims/forever) (both MIT). They are fixed numbers, so they can't account for hit caps, set bonuses, procs or weapon speed.

Results are cached and refreshed when your gear, level, talents or spec changes.

---

## Baganator support

If [Baganator](https://www.curseforge.com/wow/addons/baganator) is installed, RainbowUpgrade hooks in through Baganator's public plugin API:

- **Glow:** an invisible corner widget named **"RainbowUpgrade glow"** (added to the top-left corner automatically). It never takes up corner space; it only puts the glow on the icon. If you remove it in Baganator's **Icons** settings, glows stop in Baganator bags.
- **Upgrade plugin:** RainbowUpgrade is also registered as a Baganator upgrade plugin, so Baganator's own upgrade arrow and `upgrade` search can use the same scoring. Pick it (or another plugin) in Baganator's settings.

`/rgu diag` shows whether the Baganator integration is active.

## DialogueUI support

If DialogueUI is installed, its quest rewards glow too. RainbowUpgrade also registers as its item evaluator, so DialogueUI's upgrade arrow and reward tooltip use the same scoring instead of item level. If Pawn is installed, Pawn keeps the arrow and tooltip; the glow still works.

Turning the `quests` area off removes both the glow and the arrow.

---

## Customising

| What | Where |
|---|---|
| Tier cut-offs (10 / 30 / 60%) | `ns.TIER_THRESHOLDS` in `Scoring.lua` |
| Stat weights (WoW: Forever) | `TREES` table in `Weights.lua` |
| Stat weights (other clients) | `ns.GetStatWeights()` in `Scoring.lua` |
| Smallest gain that glows | `ns.IsWorthShowing()` in `Scoring.lua` |
| Drop sounds | In-game options panel, or add more to `ns.SOUNDS` in `Loot.lua` |
| Per-tier colours and animation | `TIERS` table at the top of `Glow.lua`; textures come from `tools/make_glow_textures.py` |
| Intensity, speed, bloom, sparkles, divine/class | In-game options panel |

---

## File overview

| File | Purpose |
|---|---|
| `RainbowUpgrade.toc` | Add-on metadata, supported interface versions, load order |
| `Glow.lua` | The glows: layered textures moved by the game's own animation system |
| `media/glow/` | Glow textures |
| `tools/` | Draws the textures and builds a preview: `python tools/build_glow_preview.py path/to/lua51.dll`, then open `tools/glow_preview.html` |
| `Core.lua` | Saved settings, events, throttled refresh, slash commands, minimap menu |
| `Weights.lua` | WoW: Forever stat weights per class and talent tree |
| `Scoring.lua` | Usability checks, spec detection, slot comparison, scoring and tiers |
| `Bags.lua` | Blizzard bag scanner |
| `Baganator.lua` | Baganator corner-widget and upgrade-plugin integration |
| `DialogueUI.lua` | DialogueUI reward glow, upgrade arrow and tooltip |
| `Quests.lua` | Quest reward buttons |
| `Merchant.lua` | Vendor items |
| `Loot.lua` | Loot window, Need/Greed roll frames, drop sounds, tooltip line |
| `AuctionHouse.lua` | Auction House browse results |
| `Options.lua` | In-game options panel with live preview |
| `tests/` | Offline scoring, sound and glow tests: `python tests/run.py path/to/lua51.dll` |

---

## Troubleshooting

| Problem | Try |
|---|---|
| Add-on shows as **Incompatible** | Add your client's interface number to `## Interface:` in the `.toc` (see Installation) |
| Nothing glows | `/rgu status`: is the add-on and that area on? You may simply have no upgrades. Try `/rgu test` with your bags open |
| Bags don't glow | `/rgu diag` with bags open. "0 frames" means a bag add-on other than Baganator is replacing the bags |
| Baganator bags don't glow | Check **"RainbowUpgrade glow"** is still in a corner list under Baganator → Icons |
| Lua errors / odd behaviour | `/rgu debug`, reproduce, and include the chat output in an issue |

---

## Compatibility

- **WoW: Forever** (interface 16001): primary target
- Classic Era, Cataclysm Classic and Retail: listed in the `.toc`; all version-specific APIs are guarded with fallbacks
- No external libraries; no Blizzard functions are replaced (only secure post-hooks), so it shouldn't cause taint
