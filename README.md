# Robbery Creator (RedM / RSGCore)

Admin tool for creating and managing store robberies (registers, safes, crates) on your RedM server. Players interact with robbery spots via **rsg-target**; law jobs can receive dispatch when a robbery starts.

---

## Requirements

- **RedM** (RDR2 multiplayer)
- **RSGCore**
- **ox_lib**
- **oxmysql**
- **rsg-target**

---

## Installation

1. Place the `robbery_creator` resource in your `resources` folder (e.g. `[ss-scripts]/robbery_creator`).
2. Import the database table (run once):

   ```sql
   CREATE TABLE IF NOT EXISTS `fis_robberycreator` (
     `id` int NOT NULL AUTO_INCREMENT,
     `label` varchar(100) NOT NULL,
     `robberyType` varchar(50) NOT NULL,
     `coords` longtext NOT NULL,
     `pedData` longtext DEFAULT NULL,
     `blipData` longtext DEFAULT NULL,
     `rewardData` longtext NOT NULL,
     `settings` longtext NOT NULL,
     PRIMARY KEY (`id`)
   ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_general_ci;
   ```

3. Add to `server.cfg`:

   ```cfg
   ensure robbery_creator
   ```

4. Configure access and options in `config.lua` (see below).

---

## Configuration (`config.lua`)

| Option | Description |
|--------|-------------|
| `Config.AdminCommand` | Command to open the creator UI (default: `robberycreator`). |
| `Config.AllowAccess` | List of identifiers/citizenids allowed to use the command (e.g. `discord:...`, `license:...`). |
| `Config.CurrencyType` | Money type for payouts (default: `cash`). |
| `Config.InteractDistance` | Max distance to interact with a robbery spot. |
| `Config.CancelDistance` | Max distance the player can move during a robbery before it fails. |
| `Config.DispatchToLawOnly` | If `true`, only jobs in `Config.LawJobs` get dispatch. |
| `Config.LawJobs` | Job names that receive robbery dispatch. |
| `Config.RobberyTypes` | Defines register, safe, crate (labels, rewards, duration, cooldown, required item, etc.). |
| `Config.DynamicRewards` | Optional: scale payouts by law count and “heat” per spot. |
| `Config.ItemLoot` | Optional: bonus items per robbery type (item, min/max, chance %). |

---

## Usage

### Opening the creator

- Only players listed in `Config.AllowAccess` can use the command.
- In-game, run: **`/robberycreator`**
- The **Robbery Creator** NUI opens (Create / Manage tabs).

### Create a robbery

1. Go to the **Create** tab.
2. Fill in **Label** (e.g. “Valentine General Store Register”), **Robbery type**, rewards, duration, cooldown, required law, optional required item.
3. **Pick location** (optional):
   - Click **Pick location** → UI closes and you enter placement mode.
   - Aim at the ground/object; a **line and marker** show where the spot will be placed.
   - Press **E** to set the location, or **Backspace** to cancel.
   - If you don’t pick a location, the spot uses your **current player position** when you click Create.
4. Click **Create robbery**. The new spot is saved and appears for players to use.

### Manage existing robberies

1. Go to the **Manage** tab.
2. Use the search box to filter by label or type.
3. Click an entry to open the **Edit** panel on the right.
4. Change any fields; use **Move to my current position** or **Pick location** to set new coordinates.
5. Click **Save changes** to update, or **Delete** (click twice to confirm).

### Playing a robbery (players)

- Approach a robbery spot (rsg-target interaction).
- Optionally have the **required item** (e.g. lockpick) if the spot is configured for it.
- Start the robbery; a progress bar runs. Stay within `Config.CancelDistance` or it fails.
- On success, cash (and optional loot from `Config.ItemLoot`) is given. Law jobs in `Config.LawJobs` get a dispatch notification with the robbery name and location.

---

## Placement mode (line / marker)

When you click **Pick location** (Create or Edit):

- The UI closes and you enter placement mode.
- A **line from your camera** to the **aim point** and a **marker** show exactly where the robbery will be placed.
- **E** = confirm location.  
- **Backspace** = cancel.

---

## File structure

```
robbery_creator/
├── fxmanifest.lua
├── config.lua
├── database.sql
├── README.md
├── client/
│   └── main.lua
├── server/
│   └── main.lua
└── html/
    ├── index.html
    ├── style.css
    └── app.js
```

---

## Credits

- **iiNSANE Gaming** — Creator of this resource.
- RedM store robbery creator for RSGCore.
- Uses ox_lib, oxmysql, and rsg-target.
"# robbery_creator" 
