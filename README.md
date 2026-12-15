![Upgrade Aura: tiered upgrade glows](media/banner.png)

# RainbowUpgrade (Upgrade Aura)

A World of Warcraft add-on, built for **WoW: Forever** (and Classic/Retail clients), that makes gear upgrades glow so you never miss one.

Every piece of gear you can use is scored against what you're wearing. If it's better, its icon lights up, and the glow tells you **how much** better it is:

| Glow | Upgrade size | Look |
|---|---|---|
| 🟫 **Bronze** | 0 – 10% better | Slow copper pulse |
| ⬜ **Silver** | 10 – 30% better | Silver fill with a periodic diagonal shine |
| 🟨 **Gold** | 30 – 60% better | Strong gold bloom, shine, sparkles, pop-in burst |
| ⭐ **Top** | 60%+ better, or fills an empty slot | Your **class colour** (or full **rainbow**), maximum bloom, sparkles and burst |

---

## Where it works

| Place | What you see |
|---|---|
| **Bags** | Default Blizzard bags *and* [Baganator](https://www.curseforge.com/wow/addons/baganator) |
| **Quest rewards** | Quest reward and choice items (quest giver and quest log) |
| **Vendors** | Merchant items on every page (not the buyback tab) |
| **Loot window** | World drops, mobs, chests |
| **Need/Greed rolls** | Dungeon and raid group loot |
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
| Left Click | Toggle on/off |
| Right Click | Toggle test mode |
| Shift + Left Click | Open options |
| Middle Click | Open options |

### Slash commands

| Command | What it does |
|---|---|
| `/rgu` | Toggle the add-on on/off |
| `/rgu on` / `/rgu off` | Turn the whole add-on on or off |
| `/rgu <area>` | Toggle one area: `bags`, `quests`, `auction`, `merchant`, `loot`, `tooltip` |
| `/rgu on <area>` / `/rgu off <area>` | Turn one area on or off |
| `/rgu config` (or `/rgu options`) | Open the options panel |
| `/rgu test` | Test mode: every bag/loot item cycles through all four glows |
| `/rgu status` | Show which areas are enabled |
| `/rgu diag` | Diagnostics: bag frames found, items scanned, tier counts, Baganator status |
| `/rgu debug` | Print hidden errors to chat (for bug reports) |

### Options panel

**Esc → Options → AddOns → RainbowUpgrade** (or `/rgu config`):

- Enable/disable the add-on and each area
- **Top tier style:** Class colour or Rainbow
- **Intensity**, **animation speed** and **bloom size** sliders
- Toggle **icon fill**, **outer bloom** and **sparkles**
- **Live preview** of all four tiers
- Reset to defaults

---

## How upgrades are decided

1. **Is it gear you can use?** The item must be equippable, meet your level requirement, be an armor type and weapon type your class can use, and must not carry the wrong primary stat (e.g. Intellect for a Rogue).
2. **Which slot?** The item is matched to its slot(s). Rings, trinkets and one-handers (when you can dual-wield) are compared against your **weaker** equipped item. Two-handers are compared against main hand + off hand.
3. **Score:** `item level + weighted stats`. Weights are chosen from your class and spec: your primary stat counts most, then secondary stats, with extra weight on Stamina/defensive stats for tanks.
4. **Tier:** `% better = (new − equipped) / equipped × 100`, mapped to bronze/silver/gold/top. An empty slot is always top tier.

Results are cached and refreshed when your gear, level or spec changes.

---

## Baganator support

If [Baganator](https://www.curseforge.com/wow/addons/baganator) is installed, RainbowUpgrade hooks in through Baganator's public plugin API:

- **Glow:** an invisible corner widget named **"RainbowUpgrade glow"** (added to the top-left corner automatically). It never takes up corner space; it only puts the glow on the icon. If you remove it in Baganator's **Icons** settings, glows stop in Baganator bags.
- **Upgrade plugin:** RainbowUpgrade is also registered as a Baganator upgrade plugin, so Baganator's own upgrade arrow and `upgrade` search can use the same scoring. Pick it (or another plugin) in Baganator's settings.

`/rgu diag` shows whether the Baganator integration is active.

---

## Customising

| What | Where |
|---|---|
| Tier cut-offs (10 / 30 / 60%) | `ns.TIER_THRESHOLDS` in `Scoring.lua` |
| Stat weights | `ns.GetStatWeights()` in `Scoring.lua` |
| Per-tier colours and animation | `TIERS` table at the top of `Glow.lua` |
| Intensity, speed, bloom, sparkles, class/rainbow | In-game options panel |

---

## File overview

| File | Purpose |
|---|---|
| `RainbowUpgrade.toc` | Add-on metadata, supported interface versions, load order |
| `Glow.lua` | The glow: fill, bloom, shine, sparkles and burst, driven by one shared animation loop |
| `Core.lua` | Saved settings, events, throttled refresh, slash commands, minimap menu |
| `Scoring.lua` | Usability checks, slot matching, stat weights, scoring and tiers |
| `Bags.lua` | Blizzard bag scanner |
| `Baganator.lua` | Baganator corner-widget and upgrade-plugin integration |
| `Quests.lua` | Quest reward buttons |
| `Merchant.lua` | Vendor items |
| `Loot.lua` | Loot window, Need/Greed roll frames, tooltip line |
| `AuctionHouse.lua` | Auction House browse results |
| `Options.lua` | In-game options panel with live preview |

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
