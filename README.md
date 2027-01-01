# QoL

Quality-of-life features for WoW Forever, under one slash command: `/qol`.

## Features

### To-Do (`/qol todo`)

An on-screen to-do list.

- Drag the title bar to move the window anywhere. It remembers where you put it.
- Collapse it to a small title bar by clicking anywhere on the title bar (or the triangle). Click it again to expand. Dragging the title bar still moves the window.
- Resize it from the bottom-right corner.
- Use as many tabs as you like. Click `+` to add one, double-click a tab to rename it, and right-click a tab to rename or delete it.
- Click a task to edit it, tick it when it's done, or click `x` to delete it.
- `/qol todo clear` deletes every ticked task on the current tab.
- A built-in **Campfires** tab lists every WoW Forever camp object by profession, with the skill 20, 140 and 300 tiers and what each one does, plus how campfires work. It can't be renamed, deleted or given tasks.
- Lists are shared by all your characters. Each character remembers its own window position.

| Command | What it does |
| --- | --- |
| `/qol` | Show the window if it was closed, otherwise list commands |
| `/qol todo` | Show or hide the window |
| `/qol todo add <text>` | Add a task to the current tab |
| `/qol todo clear` | Delete ticked tasks on the current tab |
| `/qol todo tab <name or number>` | Switch tab |
| `/qol todo newtab <name>` | Create a tab |
| `/qol todo rename <name>` | Rename the current tab |
| `/qol todo collapse` / `expand` | Collapse or expand the window |
| `/qol todo lock` / `unlock` | Stop or allow moving and resizing |
| `/qol todo reset` | Move the window back to the centre |

### Fishing (`/qol fish`)

A built-in **Fishing** tab in the QoL window, next to Campfires.

- Shows the fishing pole you have equipped or in your bags.
- One button swaps your weapons for the pole. Press it again to put your main hand and off-hand back.
- Shows how long the lure on your pole has left.
- Lists the lures you carry (Shiny Bauble, Nightcrawlers, Aquadynamic Fish Lens, Bright Baubles, Flesh Eating Worm, Aquadynamic Fish Attractor) with how many you have. Click one to put it on your pole.
- **One-key fishing:** click **Set Key** on the tab (or `/qol fish key F`). With your pole on, press the key to cast and press it again when the bobber splashes to reel in. If your pole has no lure, the key puts your best one on first.
- While the pole is on, QoL turns on the game's interact key, sets master and effects volume to full, turns music, ambience and NPC chatter off, and keeps sound on while the game is in the background. Your own settings come back when you swap to your weapons.
- Swapping and lures don't work in combat. The lure buttons come back when the fight ends.

| Command | What it does |
| --- | --- |
| `/qol fish` | Swap to your fishing pole, or back to your weapons. Works in a macro too |
| `/qol fish tab` | Open the Fishing tab |
| `/qol fish key <key>` / `off` | Set or clear the one-key fishing key |
| `/qol fish autolure on` / `off` | Let the key put on your best lure first |
| `/qol fish settings on` / `off` | Interact key and fishing sound while the pole is on |
| `/qol fish debug` | Print what QoL sees (pole, weapons, bags) to help fix swap problems |

### Misc tab

A built-in tab in the QoL window with on/off switches and settings, in sections: **Pet health** (the warning, its parts and both levels; the parts dim when the warning is off), **Flights** (flight times and the countdown bar), **Window** (how see-through the background is; the text and border stay solid), **Action bar** (hide the gryphons on either end of the main action bar), **Cooking** (the some-materials helper) and **Trinkets** (the trinket window, its lock, and which way its menu flies out).

### Pet Health (`/qol pet`)

Makes it obvious when your pet (hunter pet or warlock demon) is close to dying.

- **Warning** (35% health by default): a slow orange glow around the pet portrait.
- **Danger** (20% by default): the glow turns into a fast red pulse, the raid warning sound plays once, and `PET 18%` shows in big text above your character for a few seconds. Hunters also see **Mend Pet** under it when it's ready to cast.
- An optional red glow at the screen edges joins in at the danger level. It's off by default because it looks like your own low health warning.
- Each alert only clears once your pet's health is 5% above its line, so it doesn't flicker on and off.
- On clients that hide unit health from addons (WoW Forever 1.60 and later), the game itself fades the glows and a "PET IN DANGER" text in by your pet's health. That mode has no sound, because the addon never sees the number.
- Every part has its own checkbox on the **Misc** tab, with sliders for both levels.

| Command | What it does |
| --- | --- |
| `/qol pet` / `on` / `off` | Turn the whole warning on or off |
| `/qol pet test` | Preview the warning, then the danger alert |
| `/qol pet warn <%>` | Set the warning level |
| `/qol pet danger <%>` | Set the danger level |
| `/qol pet glow` / `sound` / `text` / `screen` `on` / `off` | Turn one part on or off |
| `/qol pet debug` | Print your pet's health and what the warning sees |

### Action bar gryphons (`/qol gryphons`)

Hides the two gryphon pictures on the left and right ends of the main action bar. Turn it on with the checkbox in the **Action bar** section of the Misc tab, or type `/qol gryphons` (also `on` / `off`). It takes effect straight away, works in combat, and doesn't touch your buttons or keybinds. Untick it to bring them back. `/qol gryphons debug` prints how many end caps QoL found, if they ever don't disappear.

### Trinkets (`/qol trinkets`)

A small window with your two trinket slots, off until you tick it in the **Trinkets** section of the Misc tab (or type `/qol trinkets`).

- Click a slot to use that trinket. Its cooldown shows as a sweep on the icon.
- Hover a slot to open a menu of the trinkets in your bags, then click one to put it in that slot. Hover one in the menu to see its tooltip.
- Pick which way the menu flies out (**Up**, **Down**, **Left** or **Right**) next to **Trinket menu flies out** in the Trinkets section, or with `/qol trinkets up` and so on. Up and down line the trinkets up in a column, left and right in a row, nearest first; past 8 trinkets a second line starts beside the first. Each character remembers its own choice.
- The game doesn't allow changing trinkets in combat. A trinket you pick in combat is queued: it shows in the corner of the slot with a gold border, and goes in as soon as combat ends. Pick it again to cancel.
- Drag the window to move it. Tick **Lock the trinket window in place** to stop that and hide its background; the buttons still work. Showing, hiding or moving the window waits until combat ends.

| Command | What it does |
| --- | --- |
| `/qol trinkets` / `on` / `off` | Show or hide the window |
| `/qol trinkets lock` / `unlock` | Lock or unlock the window |
| `/qol trinkets up` / `down` / `left` / `right` | Choose which way the bag menu flies out |
| `/qol trinkets reset` | Move the window back below the centre of the screen |

### Flight times (`/qol flighttimes`)

Tells you how long a flight takes, like the InFlight and FlightMap addons.

- Comes with about 970 routes' times already loaded (about 40% of Forever's routes). They're the WoW Forever times from the [InFlight](https://github.com/LudiusMaximus/InFlight) addon (MIT licence), and they account for the Frequent Flier perk.
- A route with no time of its own is added up from the stops it makes, using the built-in and your own times for each stretch. The tooltip then says **Flight time: about 2:40**, and the bar counts down from that.
- QoL also times every flight you take and saves it for that route (start, destination and faction). A time you've flown always wins over the built-in one, and it accounts for the Frequent Flier perk too, so getting the perk later doesn't leave it too long. Your times are shared by all your characters.
- Open a flight master's map and hover a destination: the tooltip shows **Flight time: 1:31**, or **not timed yet** when QoL has no time for the route or for some stretch of it.
- While you fly, a small bar counts down to landing. On a route QoL has no time for it counts up instead, and QoL prints the time when you land. Drag the bar to move it.
- The latest flight on a route replaces its old time. A `/reload` in the air keeps the timer going; a flight cut short by logging out isn't saved.
- On by default. Turn it off with the checkbox in the **Flights** section of the Misc tab, or with `/qol flighttimes`. While it's off, flights aren't timed.

| Command | What it does |
| --- | --- |
| `/qol flighttimes` / `on` / `off` | Turn flight times on or off |
| `/qol flighttimes list` | Print every flight time QoL knows |
| `/qol flighttimes test` | Show the countdown bar for 15 seconds, to place it |
| `/qol flighttimes reset` | Move the bar back to the top of the screen |
| `/qol flighttimes clear` | Forget the flight times you timed (the built-in times stay) |
| `/qol flighttimes debug` | Print what QoL sees, to help fix a missing time |

### Zone Levels (`/qol zones`)

A **Zone Levels** button in the top-right corner of the world map opens a list of questing zones and their suggested levels, grouped by continent.

- Zone names are coloured by faction: red for Horde, blue for Alliance, yellow for contested.
- Click Horde, Alliance or Contested at the top of the list to hide or show those zones. Each character remembers its choice.
- Level ranges are green when you're in range, red when the zone is above you and grey once you've outlevelled it.
- Click a zone to show it on the map. Hover for details.
- Zones new in WoW Forever have a blue `*`. Shen'dralas and Mount Hyjal levels aren't confirmed yet.
- `/qol zones` opens the map with the list showing.

### Cooking (`/qol cooking`)

Shows which Cooking recipes you have some of the materials for, beyond the ones you can already make.

- In the Cooking window's recipe list, at the right end of its row, a recipe you can't make yet gets an amber tag like `2/3` when you have some of 2 of its 3 materials. Vendor goods (spices, water, milk, flour and the like) aren't counted, since you can always buy them.
- A blue `buy` tag means you have every other material and only need vendor goods.
- Hover a tagged recipe to see each material with how many you have and need. Vendor goods are marked `(vendor)`.
- Which items are vendor goods: a built-in list of the usual cooking ones, plus anything sold without a stock limit by a cooking supplier you open (a vendor that also sells something on that list, like spices). If it guesses wrong, `/qol cooking vendor` flips an item.
- Only your bags are counted, the same as the game's own count.

| Command | What it does |
| --- | --- |
| `/qol cooking` / `on` / `off` | Turn the helper on or off |
| `/qol cooking vendor <item>` | Count an item as vendor goods, or stop counting it. Shift-click the item to link it, or give its item ID |
| `/qol cooking vendors` | List the items you marked by hand, and how many were learned from vendors |
| `/qol cooking vendors reset` | Forget the items learned from vendors |
| `/qol cooking debug` | Print which trade skill API the client has and what QoL sees in the open window |

### Mail address book (`/qol mail`)

A **Contacts** panel beside the mail window, shown on the Send Mail tab.

- Click a contact to put their name in the To field. The cursor moves to Subject.
- Click **+ Add** to save someone. It starts with the name in the To field, or your target.
- Right-click a contact to edit or remove it. Each contact has a name, class and a note. Pick the class with one click from the coloured class buttons. Names can have two words, like Forever characters ("Adther Forever").
- Search filters by name or note. Hover a contact for the full note.
- Only people you add are ever in the book. Once someone is in it, their class and level update by themselves when the game sees them: your own characters when you log in on them, guildmates from the guild roster, online friends, and anyone you target or mouse over.
- The same book is a built-in **Contacts** tab in the QoL window, so you can read and edit names and notes anywhere. Its search box is at the top and the **Add contact** button is at the bottom. Click a contact there to edit it, or to fill the To field when the Send Mail tab is open.
- The book is shared by all your characters. Each character can turn the mailbox panel on or off.

| Command | What it does |
| --- | --- |
| `/qol mail` | List your contacts |
| `/qol mail add <name>` | Add a contact |
| `/qol mail remove <name>` | Remove a contact |
| `/qol mail note <name> <text>` | Set a contact's note |
| `/qol mail show` / `hide` | Turn the mailbox panel on or off |

### Flyouts (`/qol flyouts`)

One action bar button opens a small popup bar of spells and items (food, cooking gear, a sleeping bag), like the mage portal flyout. Built on the ideas and code of [Flyout Bars](https://github.com/saestad/Forever-Flyout-Bars) by saestad (MIT License, see `QoL/Modules/Flyouts/LICENSE-FlyoutBars.txt`), cut down to the basics.

- Open the **Flyouts** tab in the QoL window, type a name and click **Create**. Flyouts belong to the character that made them: other characters don't see them. Each one uses one of that character's own macro slots, named like the flyout.
- Updating from 0.35 or earlier: the first character you log in with keeps your existing flyouts, and their macros move into that character's macros, back on the same action buttons. Your other characters start with none.
- Click **Open Spellbook** or **Open Bags** and drag spells or items onto the flyout's grid. Drag a button to move it, shift-click to make it first, right-click to remove it. Up to 24 buttons.
- Drag **Drag From Here** (or the flyout's icon in the list) onto an action bar. Clicking that action button opens the flyout next to it, and the first button's icon and cooldown show on it.
- Choose whether it opens up, down, left or right, how many columns or rows it uses, and whether it closes after you use a button.
- Buttons show cooldowns and item counts, and dim when you're out of mana, out of an item, or can't use them.
- Opening it and using it works in combat. Click the action button again, press Escape or click elsewhere to close it. Flyouts can only be changed out of combat. QoL never changes Blizzard's action bars; it only looks for the button holding the macro.
- If you also run the Flyout Bars addon, the two don't share anything: QoL's flyouts are separate, and a name already used by one of its macros can't be reused.

| Command | What it does |
| --- | --- |
| `/qol flyouts` | Open the Flyouts tab |
| `/qol flyouts new <name>` | Create a flyout |
| `/qol flyouts list` | List your flyouts |
| `/qol flyouts scan` | Find the action buttons holding your flyouts again |

## Install

1. With WowUp: Get Addons, Install from URL, `https://github.com/patrickpoulin/qol`. Or by hand: copy the `QoL` folder into `World of Warcraft/_forever_/Interface/AddOns/`.
2. Restart the game, or type `/reload` if it is already running.
3. Type `/qol` in chat.

The TOC targets interface `16001`. If the game lists QoL as out of date after a patch, check the current number with `/dump select(4, GetBuildInfo())` and update `## Interface` in `QoL/QoL.toc`.

## Development

- Each feature is a module in `QoL/Modules/<Name>/` that calls `QoL:RegisterModule(key, module)` (see `QoL/Core.lua`). Add its files to `QoL/QoL.toc`.
- Saved data: `QoLDB.modules.<key>` (account-wide) and `QoLCharDB.<key>` (per character).
- Lint with `luacheck QoL`. CI runs this on every push.

## Releasing

Bump `## Version` in `QoL/QoL.toc` and merge the PR to `main`. Pushes to other branches don't release. The Release workflow builds `QoL-v<version>-forever.zip` and publishes it as a GitHub release, which WowUp installs from. It skips versions that already have a release.
