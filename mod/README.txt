DRAGON QUEST IX ACCESS MOD - PC VERSION - READ ME
=================================================

WHAT THIS IS
------------
The Dragon Quest IX Access mod, built into the PC version of the game (DQIX Enhanced). It reads
the game out loud through your screen reader, so you can play the whole game without seeing
the screen. It is the same mod as version 0.2 for BizHawk, running inside the PC game instead
of the emulator, so everything it did there it does here.

INSTALLING
----------
You need your own copy of the Dragon Quest IX PC version (DQIX Enhanced), set up from your own
ROM with its BUILD.bat or its installer (github.com/sackchief/dqix-enhanced). Then:
1. Download the mod from its GitHub page (the green Code button, then Download ZIP) and unzip it.
2. Double-click "Install DQ9 Access.bat". It finds your copy of the PC version (or asks where
   it is), adds the mod to it, builds the game again (a few minutes) and puts the mod in its
   own folder, "DQ9 access" in your Documents. Your save and settings are not touched.
3. Run Dragon Quest IX as usual (your shortcut, or dqix.exe in the game folder). After a moment
   you hear "Dragon Quest 9 access 0.63 for the PC version is running. Press K for keys."

You can run "Install DQ9 Access.bat" again at any time (there is a copy in the DQ9 access
folder): for example after updating the PC version itself, which builds the game again
without the mod.


SPEECH
------
The mod talks through your screen reader, whichever one it is, using Prism (prism.dll in the
DQ9 access folder): NVDA, JAWS, Narrator, ZDSR, System Access, PC-Talker, ZoomText and others.
With no screen reader running it uses a Windows voice. It notices when you start or close your
screen reader while playing. (Without prism.dll it uses NVDA, JAWS or the Windows voice.)


WHERE THE FILES ARE
-------------------
The mod has its own folder, "DQ9 access" in your Documents (Documents\DQ9 access):
dq9-access.lua           The mod's script (the same as the BizHawk one).
dq9-access-maps.bin      The walls and floors of every map, for routes and auto walk.
prism.dll                Lets the mod talk to any screen reader (Prism, MPL 2.0 licence: its
                         licences are in the prism-licences folder).
nvdaControllerClient64.dll  Lets the mod talk to NVDA when prism.dll is not there.
phonon.dll               Places the mod's sounds for headphones and muffles them behind walls
                         (Steam Audio by Valve, Apache 2.0: licences in steam-audio-licence).
openal_soft.dll          Sends the mod's sounds to your headphones or speakers (OpenAL Soft,
                         LGPL: licence in openal-licence). Steam Audio does the 3D placing.
README.txt               This file.
Install DQ9 Access.bat   The installer (run it again after updating the PC version).
installer\               The installer's files, and the mod's part of the game's code.
version.txt              The version of the mod in this folder (for the automatic updates).
pc-port-path.txt         Where your copy of the PC version is (written by the installer).

The mod makes these in its folder as you play:
dq9-access-places.txt  Your marks, the names of people you have talked to, places it has learned
                       and the chests you have opened.
dq9-access-log.txt     Snapshots saved with the C key, for reporting problems.
dq9-access-speech.txt  Only if you make an empty file called dq9-access-debug.txt in the mod's
                       folder: everything the mod says.
dq9-access-walls.txt   Walls of the map files that you have walked straight through, which the
                       mod no longer counts.
dq9-access-ship.txt    Where you left the ship.

The game is in the game folder of your copy of the PC version (for example
Documents\DQIX-Enhanced\game): dqix.exe and dqixcore.dll are the game with the Access mod's
part built in, and dqix.sav is your save. When the game starts it looks
for the mod in Documents\DQ9 access; if that folder is not there, it uses the access folder
inside the game folder, as older versions of the mod did.

To turn the mod off, rename the DQ9 access folder (for example to DQ9 access off), and the
access folder in the game folder if there is one. The game then plays as usual.


PLAYING ON THE KEYBOARD
-----------------------
The game's buttons are on the same keys you used with BizHawk:
Z = A, X = B, A = X, S = Y, Q = L, E = R, Enter = Start, Right Shift = Select,
arrow keys = D-pad.
They can be changed in the game's menu bar: Game, then Controls. (If you change them, the
mod's keys stay as they are.)

A controller works as well: the buttons are by position, like on a DS (right face button = A,
bottom = B, top = X, left = Y), the shoulders are L and R, the left stick walks.


THE MOD'S KEYS
--------------
The nearby list:
Page Down          Next thing in the category, nearest first, with directions.
Page Up            Previous thing in the category.
Ctrl + Page Down   Next category of the nearby list.
Ctrl + Page Up     Previous category.
Ctrl + Home        The route to the thing you picked, step by step, for you to walk yourself.
Ctrl + End         Walk there for you. Press it again, or any game button, to stop.
Shift + J          On another player in the Players list (playing together): follow them about.
N and B also go through the things in a category, V goes to the next category, D gives the
directions again, P gives the route and J walks there.

Information:
H   Everyone's HP (works in battles too).
M   Everyone's MP (works in battles too).
G   Gold.
W   Where am I: the place and your position.
L   Attributes, one at a time: who it is (name, vocation, level), then experience, strength,
    agility and so on, each with "3 of 13". After the last one it goes on to the next person
    in the party. Shift + L goes back one.
U   What everyone has equipped.
I   Repeat the last information window, such as experience earned. On someone's Attributes, on
    Whole Party, on an item in your bag, on equipment, on something in a shop, or on a recipe:
    go through it line by line (up and down; I again to stop).
O   Read every option in the menu that is open.

Speech and other keys:
R          Repeat the last thing said.
Ctrl       Press and let go of Ctrl on its own to stop speaking.
Shift + M  Mark this spot so you can find it again later (category Marks).
Y          Story guide: where to go next. In a dungeon that has a walkthrough (Brigadoom), each
           press reads the next step for the part of the dungeon you are in; after the last
           step, the story's next step. It also says what opens the locked doors where you are.
T          Turn the "blocked" alert on or off.
F          The 3D beacon to the thing you picked, to walk there yourself. F again stops it.
C          Save a snapshot of what the game is showing to dq9-access-log.txt.
K          The list of keys, a line at a time: up and down, left and right for the first and
           last, K or I closes it.

Controller (Xbox-style):
Press in the left stick (L3)    Everyone's HP and MP (in a battle too).
Press in the right stick (R3)   Your gold (in a shop too).
Hold the left trigger (LT), then:
  D-pad right / left   Next / previous category of the nearby list.
  D-pad down / up      Next / previous thing in that category.
  Press in the left stick (L3)   Walk to the thing you picked. Press it again to stop.
  Press in the right stick (R3)  The 3D beacon to the thing you picked. Press it again to stop
                                 the beacon.
  Top face button (Y)            The route to the thing you picked, step by step (while the
                                 beacon is on: how far there is to go and the next turns).
  Right trigger (RT)             The story guide, as Y on the keyboard (Back does it too).
  Right bumper (RB)              On another player in the Players list (playing together):
                                 follow them about, as Shift+J on the keyboard.


THE GAME'S OWN KEYS
-------------------
These belong to the PC version and still work:
Tab            Fast forward on and off.
Pause          Pause and continue.
Minus / Equals Volume down and up (the mod says the new volume).
Ctrl + R       Reset the game (back to the title screen; save first).
F10            Save a bug report for the PC version.
F11            Fullscreen on and off. Escape leaves fullscreen, or asks to quit.
Alt            Opens the menu bar (Game, Graphics, Screen, View, Wireless, Modern, Mods, Help).
               Your screen reader reads it like any Windows menu.
Escape         Opens the PC version's own menu over the game (also the controller's Guide
               button, or Select and Start together). The mod reads it: up and down, A or Enter
               to choose, B or Escape to go back. Its messages (Check for updates, Quit), lists
               and typing are read too.
The PC version's keys that were on letters (P for pause, U, K, I and O for the widescreen's
small screen) and its left trigger and stick clicks were taken off, because the mod uses them.

Saving: the game saves in its own way, at a church (or with the Save option the game gives
you). Your save is dqix.sav in the game folder.


UPDATES
-------
The mod keeps itself up to date. Each time the game starts it checks the mod's GitHub page in
the background; when there is a newer version it downloads it into the DQ9 access folder and
says "The access mod has been updated to version ...". If a new version also changes the game,
it says so: close the game and run "Install DQ9 Access.bat" in the DQ9 access folder.
To stop the automatic updates, make an empty file called no-auto-update.txt in the DQ9 access
folder.

The PC version itself normally offers to update itself too. That would build the game again
without the mod, so its automatic check is switched off while the mod is here. If you update
the PC version by hand (Help, Check for updates), run "Install DQ9 Access.bat" afterwards. The
update's own build stops with an error ("The new version did not build"), because the mod's part
of the code is still in the folder: that is expected, and your game keeps working as before. The
installer then puts the mod into the new version and builds it. Everything the installer shows
is also kept in install-log.txt in the DQ9 access folder.


IF SOMETHING IS SILENT
----------------------
Press C while it is on screen. That saves a snapshot to dq9-access-log.txt in the mod's folder. Say what was
on screen, so it can be fixed. If the mod itself stops with an error it says so, and the
details are in last-run.log in the game folder.


CHANGES IN THE PC VERSION (since 0.2 for BizHawk)
--------------------------------------------------
- Runs inside the PC game and talks through NVDA, JAWS or the Windows voice.
- Character creation: every choice is read again as you move through it (body type, hairstyle and
  so on, with the description).
- Battles: when there is more than one monster of a kind, the target list names them with their
  letters, the way the battle messages do: "Slime A, 1 of 3", "Cruelcumber, 2 of 3",
  "Slime B, 3 of 3". A group of several says them all, such as "Slime A and B". A monster that is
  the only one of its kind is just its name, without "times 1".
- The nearby list no longer has an Events category.
- Yes or no questions opened from the menu (such as Quick Save) are read, with the answer the
  cursor is on, and the question is said only once.
- People and monsters coming close are no longer announced by themselves: use the nearby list.
- Doors and exits use the names from the game's own map list (data/map/maplist9.bin) where the
  mod had none, in every town: such as "Church door", "Item Shop door" and "Well" in Angel Falls.
- People the game has a name for (Ivor, Erinn, Hugo, Mayor Litlun and so on, in every town) are
  in the nearby list by that name from the start, before you talk to them. The names come from
  the game's own talk files (data/scenario).
- The nearby list always has a Monsters category (after People), even where there are none, so
  you know it is there: in the open fields it lists the monsters walking about, nearest first.
- L goes through the attributes one at a time (Shift + L back) instead of reading them all at once.
  Picking someone in the game's Attributes menu still reads all of theirs, and L then carries on
  from that person.
- The vocation and level are read correctly (they said "level 1" with no vocation before).
- Options, yes or no questions and windows that come up after a message wait for the message to be
  read to the end, instead of cutting it off. Once you press a button or key, speech is cut off as
  before so moving through a menu stays quick.
- The attributes are no longer read out by themselves (pressing A in a shop or while talking read
  them, because the Attributes menu stays in the game's memory after it closes).
- Auto walk takes you down (and up) stairs: it goes round to the open end of the stairway and walks
  down it. It also keeps to its route more closely, so it no longer slips down a stairway by
  accident on the way somewhere else (as it did upstairs in Erinn's house).
- A list of choices that comes with a message (such as Erinn's "Stay at the inn, Canvass for
  guests, View the guestbook, Leave") is read every time it comes up, not only the first time.
- Profile Settings (Misc., or canvassing for guests at the inn) is read in full:
  - each line with what it is set to, such as "Location: Europe" and "Birthday: 1 January 2000",
    and "not set" for one not chosen yet;
  - the birthday's Day, Month and Year as you change them;
  - the long lists of titles and countries say "Next page" and "Previous page" when left and right
    turn the page;
  - a speech style's sample greeting is read after its name;
  - the greeting keyboard says the key you are on and each letter you type.
- Smoother: the mod's searches through the game's memory (for a yes or no box, a list of choices,
  the battle, the equipment screen and so on) are done by the game itself and no longer hold up a
  frame, and auto walk plans its route in smaller steps.
- A list of choices that was not ready when its question came up (Erinn's "Stay at the inn ...")
  is looked for again, so it is read.
- Menus gone through and fixed:
  - Items: every item is followed by what it does, from the game's own descriptions (also in shops
    and on the equipment screen); the bag says how many you have ("Horse manure, 5").
  - Misc.: no longer read as the skill points screen; the status window (Tactics, Allocate Skill
    Points) is read with its numbers; Tactics says each party member's tactics.
  - Yes or no questions on the skill points screen ("End skill point allocation?") are read.
  - Organise Items' question is no longer followed by a wrong "Yes or no? No".
  - Battle Records: the Wardrobe's two columns are read with their row and column, monsters not
    met yet are "not found yet", and the button you are on is said again when you come back.
  - Title screen: "Load quick save data / Cancel" is read, and "Title screen" is no longer said
    while the game is loading the quick save.
- No more "Yes or no?" after a message that has no choices (such as "...okay?").
- Auto walk to someone you talk to over a counter (the bank clerk Ginny, shopkeepers, the inn)
  takes you to the spot in front of the counter that the game lets you talk to them from, and
  turns you to face them, even when their counter is a solid block or you start behind it.
- A list whose last choice is Cancel (Patty's "Call Up a Friend, Recruit a Friend, Part With a
  Friend, Cancel") reads Cancel, instead of saying the first choice again or saying nothing.
- Choices from another person's menu (Pavo's "Invite friends from other worlds.") are no longer
  read out when you start talking to someone else.
- The name keyboard when making a companion at Patty's is read again (it had stopped working
  when the game had a different set of words loaded).
- On the name keyboard (and the greeting keyboard) the down arrow key is said as "Caps lock" and
  the up arrow key as "Shift, a capital for the next letter"; pressing them says "Caps lock on"
  or "off", "Shift on" or "off", and the letters are said as capitals while they are capitals.
- The "blocked" alert no longer goes off while you move around a keyboard.
- The mod has its own folder, Documents\DQ9 access, apart from the game. (The game still uses
  the access folder in the game folder if there is no DQ9 access folder.)

CHANGES IN 0.3
--------------
- An installer: it finds your own copy of the PC version, adds the mod to it and builds the game.
- The mod keeps itself up to date from its GitHub page when the game starts.
- 0.3.1 and 0.3.2: the first automatic updates (tests that updates reach everyone).

CHANGES IN 0.51
---------------
- Every screen reader: the mod talks through Prism, so NVDA, JAWS, Narrator, ZDSR, System Access,
  PC-Talker, ZoomText and others all work, and a Windows voice when none is running.
  This version changes the game's part of the mod: run Install DQ9 Access.bat once.
- The Observatory's first floor: the doors round the main hall are named after where they go
  (prayer room, study, storeroom, and which ones are locked); from the rooms, the doors are
  "door back to the main hall".
- Auto walk to a locked door says it is locked, and walking into a locked door again reads
  "The door is locked." again.
- Auto walk to a person turns you to face them, so A talks to them.
- Auto walk to a door on the far side of a wall tries the door's other side, and if there is no
  way to it from where you are, says so instead of walking part of the way.
- Doors everywhere in the game are named after where they lead, from the game's own map files:
  a door into a place with a name says it ("Inn door", "Church door"); a door into rooms that
  have no name of their own says what is in the room on the other side ("door to a room with
  stairs up and a bookshelf", "door to a house with a treasure chest", "cell door", "lift").
  A door between two rooms of the same place names the room on the other side from you.
  Two doors with the same name get a side ("left", "right").
- Locked doors say so: "locked door to a room with a bookshelf". This comes from the game's own
  rules for each door, checked against how far you are in the story and the game's event flags,
  so a door that opens later in the story, or one you have unlocked, is no longer called locked.
  A door with a keyhole also says which key opens it ("opens with the Magic Key").
  Auto walk to a door that will not open yet tells you so instead of walking there.
- Mod settings: a new item at the end of the game's Misc. menu, after Quick Save (down from Quick
  Save, or up from Heal All, as the menu wraps round). A opens it; up and down choose, left and
  right or A change, B goes back. Auto walk beep on or off and its volume, the beacon's volume,
  the beacon's chime at each turn, a test of the beacon on headphones (a knock in front, to the
  right, behind and to the left), the blocked alert, saying the position in menus, and saying
  people and monsters coming close. Kept in dq9-access-settings.txt.
- 3D beacon, to walk somewhere yourself (left trigger and press in the right stick, or F; the
  same again stops it): pick something on the list and follow a knock placed all round you on
  headphones. The knock comes from where the next turn of the way is: faster the nearer it is,
  lower when it is behind you, with a second higher knock when you are heading straight for it.
  "Ahead" is up on the screen, the way up on the D-pad walks you. A chime at each turn of the way
  and when you arrive. If you wander off the way, it is worked out again from where you are.
  Steam Audio (phonon.dll) places the knock for headphones, and when a wall is in the way of
  it the knock is muffled (quieter, and duller: a wall lets the low notes through), partly so
  round a corner. A muffled knock tells you the way to it is blocked from where you stand.
  If Steam Audio cannot start (phonon.dll missing), the mod says so with the first beacon, and
  the knocks are only panned left and right.
- The auto walk beep is like a parking sensor: slow when you are far from where you are going
  (about one a second from 25 steps away or more), faster and faster as you get closer (about
  eight a second for the last step), and higher in pitch too. The distance is along the way,
  not as the crow flies. A soft low knock once a second while you are standing still, and a
  chime when you arrive.
  The beacon and the beep need the new game part of the mod: run Install DQ9 Access.bat once.
- The object list names every thing from the game's own words for it, all through the game:
  signs and what they say ("sign: East of here lies Stornway"), statues, gravestones, books,
  mirrors, beds, things to pick up ("horse manure, to pick up"), lifts and so on, even before you
  have looked at them. Spots that only say a door is locked are left out (the door list says
  so), and so are unnamed spots right where a person stands behind a counter.
- A person the game names (Apus Major, Aquila ...) speaking no longer gives their name to whoever
  stands nearest you; a name wrongly learned that way before is dropped.
- Things in other rooms: one area of the game can hold several rooms joined only through another
  area (the prayer room, study and storeroom off the Observatory hall). People, items and doors you
  cannot walk to from where you stand now come after the rest of the list and end with "no way
  there from here"; the category says how many are in other rooms ("People, 6, 5 of them in
  other rooms"), and auto walk tells you to go through a door instead of walking into a wall.

CHANGES IN 0.52
---------------
This version changes only the mod's own files: it updates itself when the game starts, with no
need to run the installer again.
- The beacon is quiet while someone talks, a menu is open, a scene plays or a battle is on, and
  carries on afterwards. It follows people and monsters who walk about. The route key (P, or LT and
  Y) while it is on says how far there is to go and the next turns ("12
  steps to go. Next: 3 steps up, then 5 steps left."). On arriving it says which way to face
  ("Face up and press A to talk"). "Beacon says each turn of the way" in Mod settings speaks each
  turn as you reach it.
- In battle, moving between monsters with left and right no longer says "Next page".
- Bump sound: a thud from the side you pushed when you walk into something, a moment after you
  stop (quicker than the spoken "blocked"). On or off in Mod settings.
- Exits named after the game's part names now say the place: "exit to Mountain Pass" instead of
  "exit to Exterior". Also Brigadoom, Tywll Cave, Gerzuun, the Oubliette, the Old School of
  Swinedimples, the Starflight Express and grottoes.
- At the start of a battle, the last battle's command list ("Retro's turn. Attack") is no longer
  read before "Fight"; the turn is said once, when it really comes.
- Shops: moving through the list no longer reads the last item's description before the new one.
  On Mod settings in the Misc. menu, Quick Save's description is no longer read.
- A person behind a counter that auto walk or the beacon cannot get round to: you are turned to
  face them and told "most likely across a counter. Press A to talk." The route key says the same.
- Route directions read better: "Sign: it is 1 step up; face it and press A to read it" instead of
  repeating the name, and "you are as close as the way goes. It is 2 steps right."
- The beacon arriving at a monster says "walk into it to fight" instead of "press A to talk".
- Starting the beacon stops an auto walk, and starting an auto walk stops the beacon (both used to
  run at once).
- Stray letters after finding something ("KRetro acquires", "benevolessence.<", "joins retro!;")
  are gone, and "Erinn:,Guardian" reads "Erinn: Guardian".
- A yes or no answer reads only the answer you picked, not both.
- Waking up in bed: doors are no longer called "no way there from here" for a moment.
- "1 point left" when allocating skill points.
- New controller keys: pressing in the left stick (L3) gives everyone's HP and MP, anywhere (in
  a battle too); pressing in the right stick (R3) gives your gold, anywhere (in a shop too). The
  route to the thing you picked moved to the left trigger and the top face button (LT + Y).
  Walking (LT + L3) and the beacon (LT + R3) are as before.
- The auto walk beep is louder: volume 10 is now a little over twice as loud as before.
- People behind a counter you cannot walk up to, such as Ivor at the Angel Falls inn: auto walk,
  the beacon and the route now take you round to the front of the counter and face you to them,
  instead of stopping on the far side of a wall. This uses the game's own marking of furniture
  you can talk across.
- The battle start still sometimes read the last battle's "Retro's turn. Attack" before "Fight";
  it should not any more.
- Heal All no longer says "Yes or no? Yes" after each spell (it was a question from earlier).
- Experience after a battle is read once per person ("retro +9 Exp." then "lebon +4 Exp."),
  instead of the whole growing line again for each new name.
- Auto walk over a long way in a big field keeps going instead of stopping part way with "As close
  as you can get".
- Doors out of the Starflight Express say where they go ("door to Mountain Pass") instead of
  "Exterior door", and the carriage is no longer named twice when you go in.
- HP and MP in a battle (L3, H, M) are the battle's own, so they go down and up as the fight goes;
  before, a party of more than one could be given the numbers from before the battle.
- The party is read hero first, then the companions in the order they joined, as on screen.
- The auto walk beep is quicker from the start: half a second apart when far, down to a tenth
  of a second when close.
- People behind a counter: the mod now goes by the way they face (a shopkeeper faces the side
  you talk to them from), so the old woman at Zere's inn is reached from the right side, and you
  are lined up straight across from them before "Press A to talk".
- Treasure chests and other things a step away: you are turned square on to them, so A opens
  the chest instead of talking to someone standing beside it.
- Heal All no longer says "Yes or no? Yes" after each spell (the first fix missed one case).
- A spell's description is read once, after the spell, instead of before it and again after.
- Coming into a town, things are no longer called "all in other rooms" for the first moment.
- People behind a counter, again: the mod now looks all round them for the nearest spot with only
  the counter between (some counters run on a slant, like Stornway's weapon shop) and turns you
  to face them, slant and all.
- Doors with no way through marked in the map (some shop doors in Stornway, the doors inside
  the Quester's Rest): auto walk now walks on through them instead of stopping in front.
- A chest or other thing right in front of you that you cannot stand nearer to: "In front of
  treasure chest, 1 step down. Press A." instead of "As close as you can get".
- Inns, shops and the church: the question ("Will you be staying?") is read on its own, not run
  together with the next thing said.
- A spell's description no longer comes after the next spell's name when you move quickly.
- Exits you cannot walk to from where you are (across a river, up a cliff) now end with "no way
  there from here" and come last, like doors and people in other rooms. Out in the open the
  category says "out of reach from here", and auto walk explains that the way there is round
  through another part of the area, or another area, instead of walking a few steps and stopping.
- Battle Records: every screen reads now. The first screen says the time played and how complete
  the Defeated Monster List, Wardrobe and Item List are, then the button you are on (Defeated
  Monster List, Wardrobe, Item List, Accolades Earnt) and again when you come back to it.
  - Defeated Monster List: how complete it is and how many kinds you have defeated; View All
    Monsters reads the list across the two columns with the page ("Cruelcumber, 2 of 16, page 1
    of 3"), then the monster's page: family, experience, gold, how many defeated, the item it
    drops, where it lives and its description. View By Family reads the families across, each
    with how many you have defeated.
  - Wardrobe and Item List: how complete they are and how many collected, the kinds (Weapons,
    Swords ...), then each thing with its description.
  - Accolades Earnt: each accolade with what it was awarded for.
  Coming back out of one list and going into another (Wardrobe, then Item List) works; before,
  the second list could stay silent. No "blocked" alert while you move the cursor in these screens.
- Castle doors are named after the room behind them: Princess's room door, throne room door,
  barracks door, treasure room door, and so on. Doors and stairs between a castle's floors say
  which floor: "castle door to the ground floor", "castle door to the 3rd floor", "stairs to
  the ground floor". "Stairs up to exit outside" is now "stairs up to the outside".
- Places with several levels (a castle's wall walk above its courtyard): a thing you cannot get
  to says "lower down" or "higher up" when it is on another level from you, for example "Well,
  7 steps right, 4 steps down, lower down, no way there from here", and auto walk tells you to go
  through a door or find stairs.
- Two questions in a row with the Yes / No box staying up (the church asks whether to record
  your adventure, then whether to carry on): the second question now says "Yes or no?" too.
- Story guide: hold the left trigger and press Back (or press Y on the keyboard) to hear where to
  go next in the story, from the start of the game to after the ending. It knows where you are
  in the story from the game itself, and from the places you reach and the bosses you beat
  (kept in dq9-access-guide.txt). It also says what each locked door where you are needs: which
  key opens it and where you get that key (the Thief's Key, the Magic Key, the Ultimate Key), or
  that the story opens it later (Stornway's treasure room: the King opens it as your reward).
- Doors and exits to rooms that only had a floor number now say the room: "exit to basement",
  "exit to northern tower throne room" (in Brigadoom it used to say "exit to door").
- Dungeon walkthroughs: in a dungeon that has one (Brigadoom so far), LT + Back (or Y) reads a
  step by step walkthrough for the part of the dungeon you are in, one step per press ("step 2
  of 3"): where to go, the optional chests, and how its locked doors open (Brigadoom's west
  double door is unlocked from inside the western tower and is then a short cut; the basement's
  door needs the Ultimate Key). After the last step, one more press gives the story's next
  step. Going into another part of the dungeon starts again from its first step.
- A door you unlock from its other side is now called that in the guide, instead of "kept shut
  by the story".
- Things on a higher or lower level that stand over floor you can walk on (a chest on top of a
  tower, with ground under it) are now marked "higher up, no way there from here", instead of
  looking close by. Chests, pots and the like now say "higher up" or "lower down" too.
- Auto walk, the route and the beacon now manage very narrow winding stairs (the stairs up inside
  Brigadoom's eastern tower), where they used to stop at the bottom.
- The Brigadoom walkthrough knew the wrong part of the dungeon in the eastern tower (it read the
  north western tower's step); it now goes by the map's own number. The eastern tower step now
  says the bandana chest is outside on the tower top: take the exit outside at the top of the
  stairs inside.
- Fixed: after the last change, stairs in a basement (Brigadoom's) were all called "higher up,
  no way there from here", even the ones you came down. Exits are no longer judged by height.
- Brigadoom walkthrough: once the west double door is unlocked, the ruins' steps change to the
  way on: through the double door, along the walkway north and up onto the roof, to the exit to
  northern tower throne room. The western tower's steps now match the dungeon (its stairs to the
  outside bring you out behind the double door), and the north western tower is called a side
  room with a chest.
- Auto walk and "no way there from here" no longer treat the space just outside a real door as
  off limits, or a roof walk right over a door as being in it. In Brigadoom this made the way to
  the northern tower look blocked.
- A door you unlock from its other side is now called "locked from this side", and walking to
  it says it opens from its other side, instead of "It will not open yet".
- Auto walk carries on after a battle: a long walk that a monster cuts short (out in Doomingale
  Forest, say) starts again by itself once the battle is over and you can move. Any button stops
  it, as always.
- Auto walk from Brigadoom's roof (beside the northern tower's door) back down to the forest no
  longer gives up straight away with "As close as you can get".
- Story guide: after beating Morag it moves on to going back to the King (with the way back on
  foot, or by chimaera wing), instead of still saying to go to Brigadoom.
- Battles: picking which monster of a group to attack, left and right now say each one as the
  arrow moves ("Bodkin fletcher A", "Bodkin fletcher B"); before, only the group was read.
- Auto walk across a big field (Doomingale Forest to the open field) works again. It was picking
  a spot just past the exit, off the edge of the map, so working out the route took ten seconds
  or more, standing still while monsters caught up. Routes to a spot right against a wall or the
  edge now finish quickly, a step short.
- After a battle, the walk starts again only once the battle's last messages are gone and you
  have stopped pressing buttons, so the press that clears them no longer stops it again.
- Big fields: exits you cannot walk to from where you are (the Zere region has two exits to
  Western Stornway, one of them across a cliff) are now marked "out of reach from here" and come
  last, a moment after you arrive, instead of auto walk trying and getting stuck. Before, fields
  were too big to check.
- Just after a battle the exits list no longer says "No exits nearby" for a moment.
- Item lists: when you move quickly through the bag, the last item's description no longer
  comes again after the next item's name.
- The Krak Pot, hidden away at the Quester's Rest before Erinn gives it to you, is no longer
  listed as a person "107 steps up, 100 steps left, no way there from here".

CHANGES IN 0.53
---------------
This version changes only the mod's own files: it updates itself when the game starts, with no
need to run the installer again.
- Big fields: exits were wrongly called "no way there from here" (in Western Stornway: the stairs
  to Stornway, the Mountain Pass and the Eastern Stornway exits), and auto walk refused to carry
  on to them after a battle. An exit's box out in a field is big, and its middle is far from
  where you can stand; now walking up to any side of it counts. Exits really across a cliff (one
  of the Zere region's exits to Western Stornway) are still marked out of reach.
- The auto walk beep now tells you that you are really moving: it beeps once for every step you
  actually cover, so it keeps pace with your walking and goes quiet the moment you stop. It gets
  higher the nearer you are (an octave up over the last 20 steps) and closer together for the
  last few steps. While auto walk is on but you are standing still (working out the way, turning,
  or held up by something), you hear a soft low knock about once a second instead. A walk starts
  with a beep straight away.
- The Krak Pot. The Alchenomicon (Use A Recipe) is read across its two columns: "Strong medicine,
  2 of 16", with the page when there is more than one, and recipes you have not found yet as "not
  found yet". Each recipe says what it needs and how many you have: "Needs 2 medicinal herb, you
  have 7. You can make it."
- Try Your Luck: each ingredient says how many you have and where it is in the list ("Slimedrop,
  you have 3, 3 of 8, page 1 of 3"). Before, the position was counted wrongly (out of 24, mixed in
  with the Alchenomicon's hidden list), the count was not read, and short lists counted rows not
  on screen. "How many?" is read, and changes as you press up and down, without listing every
  category and item as "Held". After you add something, the mod says what is in the pot ("In the
  pot: slimedrop 2, coagulant 3."), and "The pot is empty." when it is emptied. The right stick
  press (R3, or the gold key) says what is in the pot too while you are choosing.
- A question that comes up together with a list (the Krak Pot's "So, how will you be conducting
  your alchemy, hm?" with Use A Recipe under it, "How many of those would you like to throw into
  the mix?") is said once, then the list, instead of the question, the list and the question
  again. A question that is also written in the message box is no longer read twice.
- When an item's description lags behind the cursor, the last item's description is no longer
  read after the new item.
- Innkeepers and shopkeepers who have to be talked to from in front of their counter, such as the
  old woman who runs Coffinwell's inn: auto walk, the beacon and the route now take you to the
  front of the counter and face you to them. Before, auto walk took you round behind her, and
  from there she only talks about the disease instead of offering a room. The mod now carries
  the game's own list of where each of these people is talked to from, for every map.
- Auto walk to a monster walks right into it and keeps after it if it runs away, until the
  battle starts. Before, a monster standing near a table or wall was walked to "across the
  counter" and the walk stopped a step short, so you never touched it; metal slimes, which run
  from you, could not be caught at all. If one still gets away after a few seconds of chasing,
  the mod says so: come at it from behind, or between it and a wall.
- Battles: picking a target no longer says "3 of 2" or "Lost soul times 1" when one group of
  monsters has gone. The place in a list is counted among the lines that are there.
- The Quarantomb's two sage statues are called "statue of the sage, with a button on its wand"
  instead of something that says "There appears to be a button on the wand".
- Auto walk starts moving at once. When nothing is in the way it walks straight there without
  waiting for a route to be worked out; before, it could stand still for a second or more first,
  long enough for a metal slime to get away. A monster or person on the move is chased straight
  at, and if they go round a corner the old route is kept while the new one is worked out,
  instead of stopping to think every time they move.
- After a battle with a monster you walked into, the walk no longer starts again towards it.
- Things you work, such as the Quarantomb's sage statues with a button on the wand, and levers
  and switches, are in the Items list instead of Objects.
- The way from the Quarantomb's shrine into the tomb is called "exit inside, to Quarantomb"
  instead of "exit to Interior -".
- A boss waiting for you to talk to it (the Ragin' Contagion in the Quarantomb) is in the People
  list, with its name: "Ragin' Contagion, boss. Talk to it to fight". Before, it was not on any
  list.
- Going through a door that does not lead to another map (the Quarantomb's gate) now tells you
  what is on the other side: "Through door. In here: jar, stairs to basement."
- Story guide: after the Ragin' Contagion it tells you what to do back in Coffinwell (the Mayor,
  Catarrhina, the night, the graveyard, Dr Phlegming's sick people) instead of jumping ahead to
  the Observatory.
- Things you press A on from a spot the game marks (the Starflight Express's control panel, the
  Quarantomb's statues and mirrors) are walked to that spot, facing them, so A works. Before,
  auto walk stopped a step too far back from the control panel and A did nothing, so the train
  could not be made to leave the Mountain Pass.
- The Starflight Express's control panel and carriage door have names ("control panel",
  "carriage door"), and the control panel is in the Items list.
- Auto walk to someone across a counter (the royal guard in Alltrades Abbey) no longer walks on
  the spot for ever when a follower or a bit of furniture keeps you just short: a second without
  getting closer, within a step, counts as there, and you are turned to face them. A box the game
  draws round a person themselves is no longer mistaken for the far side of a counter.
- After a battle, the walk waits for the experience and gold messages to finish before it starts
  again, so the button you press to clear them no longer stops it straight away. A walk that gave
  up with "As close as you can get" just as a battle started carries on after the battle.
- The spot where the Starflight Express lands you on a field is called "Starflight Express
  landing spot" instead of something that says "s companions come into view".
- After a battle where someone levels up, an auto walk no longer starts again over the skill
  points screen (its presses could have moved your points about). Start it again yourself when
  you are done.
- The same words are no longer read twice in a row when nothing was pressed in between (the
  priest's question at Porth Llaffan's church).
- Shopkeepers whose place in the game's files is written a different way (Porth Llaffan's
  weapon and armour shop and item shop, and about 90 other people in all) are now walked to from
  the front of their counter too. From behind, Porth Llaffan's weapon seller only says he is
  shutting up shop and never opens it.
- Items menu: moving between people in Everyday Items no longer reads the last thing in their
  list as if you were on it ("Angel bell, 8 of 8") and then the person again. Choosing who to
  transfer something to says how much they carry ("bish, 4 of 5, carrying 2 of 8", or "hands
  full"). The bag says which page you are on when it changes ("page 2 of 3").
- An exit far below or above where you stand, more than a flight of steps, is marked out of reach
  and "lower down" or "higher up" (outside Tywll Cave's upper floor, the cave mouth under the
  ledge was read as "right next to you" and auto walk went round in circles). The Exits list says
  "out of reach from here" for these instead of "in other rooms".
- A step-by-step walkthrough for Tywll Cave and Cuddiedig Cliff, on the story guide button (left
  trigger and Back, or Y on the keyboard): each part of the cave, where its chests are, which
  exit is the way on, and how to fight Lleviathan.
- Tywll Cave's exits name their floor: "exit to the 1st floor", "exit to the 1st floor, part 2",
  instead of "exit inside, to Tywll Cave" for all of them. An exit you reach down a flight of
  steps ("stairs down to the 1st floor") is not marked out of reach because it is lower down.
- Tywll Cave's exits have names that say which one is which: "west cave mouth on the ledge, to
  the 2nd floor and on to Lleviathan", "east cave mouth on the ledge, to a side part of the 2nd
  floor", "cave mouth under the ledge, into the 1st floor", "opening into a side cave, north",
  "exit outside, to the east end of the ledge", "stairs down to the far side of the cave, the way
  on", and so on, instead of three exits all called "exit outside".
- The Tywll Cave walkthrough uses those names, and knows where you are: on the high ledge or
  down on the shore, and which of the 2nd floor's two parts you are in (the side part that does
  not lead on, or the part that does).
- A boss is called "Lleviathan, the boss", and auto walk to one is no longer sent "across the
  counter" to a spot it cannot reach: it stops a few steps away (bosses are big) so you can talk
  to it.
- After you use an item on someone, the windows closing one after another no longer read the
  menus again ("To who? lebon", "Everyday Items. retro", "To who? lebon"...).

CHANGES IN 0.54
---------------
This version changes only the mod's own files: it updates itself when the game starts, with no
need to run the installer again.
- People with the same name get a number each: "priest 1", "priest 2", "priest 3". The same
  person keeps the same number while you are there, wherever they are in the list.
- Picking a monster to attack reads only the one the arrow is on, with its place among all the
  monsters: "Chimaera A, 1 of 3", then left and right "Chimaera B, 2 of 3", and down "Lost
  soul, 3 of 3". Before, a group was read all at once ("Chimaera A and B, 1 of 2").
- Party tricks. Misc., Assign Party Tricks now says which button each row is for: "B and up:
  Air Punch", "B and right: empty", ... "B and down, 2nd trick" (down can do up to 4 tricks in a
  row; the others do one each). The list of tricks to pick from says "Pick a trick for B and
  right" when it opens, "not learned yet" for the question marks, and "nothing, clears the row"
  for the dashes at the end of page 2.
- Out in the world, hold B and press a direction on the D-pad to do your party tricks: the mod
  says the trick (or tricks, for down) as the game does them, or that nothing is set for that
  direction.
- Tower of Trades walkthrough (the guide key, or LT + Back): outside the door it says which
  button your Bow party trick is on and how to open the door with it (or how to put Bow on a
  button first), then a step by step guide for each of the seven floors and the boss, the Master
  of Nu'un. The tower's stairs are named by floor and direction ("stairs up to the 4th floor,
  north west"), the door is "tower door, it opens with the Bow party trick", and the floors'
  names were one floor off (the 2nd floor was called level 3).
- Auto walk and the beacon now go round other chests, pots and barrels on the way to the one you
  picked. Before, going to a chest in a row of chests walked into the one next to it and got
  stuck there.
- The Tower of Trades' floors all share one map file, so the mod took them for one place: stairs
  on the 3rd and 4th floors got the 1st floor's names, and something picked on one floor could be
  walked to on another. Each floor is now its own place.
- After a battle, auto walk carries on only once the gold and experience box has closed, so the
  press that closes it no longer stops the walk again.
- Spells & Abilities: moving through a party member's spells now reads each spell's name, with
  what it costs and how much MP they have ("Heal, 2 MP, you have 0, not enough", "Zoom, no MP
  needed"), then its description. Before, only the descriptions were read after the first spell.
- "Tower of Trades -???" is read as just "Tower of Trades".
- Ladders. What was called "something to search" is a ladder: the list now says "ladder, top end,
  it goes down" or "ladder, bottom end, it goes up". Auto walk to a ladder end walks onto the
  ladder and climbs to it. Auto walk to something at another height that a ladder reaches far
  sooner than the long way round (Dourbridge's doors down on the walkway by the river, from the
  bridge) goes down or up the ladder first, then on to it. Starting a walk while partway up a
  ladder climbs on toward where you are going instead of getting stuck. (On a ladder yourself:
  up on the D-pad climbs, down goes down.)
- Dourbridge: the rooms under the bridge are named "Item shop door, under the bridge on the
  right" and "Bar door, under the bridge on the left", not "Item shop on Right Under Bridge door".
- Coming out of the Tower of Trades says "Tower of Trades, outside", not "Newid Isle, tower door,
  it opens with the Bow party trick".
- Shopkeepers, innkeepers, priests and bank clerks say what they are in the people list:
  "weapon and armour shop, big man in a horned helmet", "item shop, old man with a walking stick",
  "church services, hooded man", "inn, ...". (Worked out from the game's own scripts: whoever's
  words open a shop, an inn, a church or the bank, where they stand.)
- Dourbridge's item shop: the door and the stairs at the back are in a shut-off back room. They
  now say so: the room is reached by the shop's upper door outside, which opens with the
  Ultimate Key, and the stairs lead down to the secret shop.
- Auto walk keeps clear of house doors on the way to someone, so it no longer walks in through a
  door that is beside them (the sailor by Dourbridge's bar).
- Auto walk steers much better (worked out by driving it round Dourbridge). The D-pad goes by
  the map, up being north, but the mod was working out "up" from where the camera hung, which
  swings after you; under Dourbridge's bridge it was a quarter of the way off, so walks zigzagged,
  turned back and gave up. Directions you hear ("5 steps up") are steadier for the same reason.
- A walk that had to work its route out again while you kept walking (someone moving, a bend)
  started the new route from where you had been, behind you, and walked back. It now carries on
  from where you are. A new route that gets less far than the one you are on is not taken.
- Setting off, and sliding along a slanting wall, no longer count as "something in the way": the
  marks those left made narrow lanes look shut, and walks went the long way round or stopped.
- A walk stuck over and over now stops and says so. Before, it felt its way along the walls,
  which in Dourbridge went round in circles and in through someone's door.
- The ladder leg of a walk heads for the ladder's end at your own height.
- Auto walk could not leave a room whose door leads to another room of the same building
  (Alltrades Abbey's abbot's room): the new keep-clear-of-house-doors rule shut that door too. It
  now only keeps clear of doors that lead out to somewhere else.
- Yes or no questions were not read in some places (the church's "shall I write it in the
  adventure log?"). The game keeps two yes / no boxes; once the mod had found the one Quick Save
  uses, it never looked at the other one again. It now looks for the one that is showing.
- Heights of Loneliness walkthrough (the guide key, or LT + Back): the outside, every floor, the
  caves off floor 3, the way out at the top, Zere Rocks and the boss, Garth Goyle, with what to
  do afterwards. The floors are named "Heights of Loneliness, floor 2" (they were one floor off),
  and the exits say where they go ("first hole, into a cave, to the kitty litter chest", "door at
  the end of the long vine, on to floor 6").
- Auto walk climbs a run of ladders or vines. Pick a chest on a ledge two vines up, or the vine
  at the top that leads to the next floor, and it walks to the first vine, climbs it, walks
  along that ledge to the next one and climbs that, and so on to what you picked. Before, it
  only managed one ladder, and on the Heights of Loneliness' second floor it headed for a vine
  it could not get to.
- A ladder or vine that leads to another floor is in the Exits list, named where it goes ("vine
  up to floor 3"; elsewhere "ladder up to the next floor" or "down to the floor below"). Auto
  walk to it climbs any vines on the way, then up it.
- At the top of a vine, auto walk turned round and went back down it instead of on to the chest
  on that ledge (the seed of deftness on the Heights of Loneliness' second floor): from the very
  edge of the ledge it worked out only a scrap of the ledge as where you could walk. It now looks
  from a few spots round where you step off.
- Just off the top of a vine, auto walk could not work out a route ("As close as you can get"
  a step from the vine, on the way to the vine up to the Heights of Loneliness' third floor): the
  ledge's edge right in front of you counted as a wall. A route now starts from the spots round
  you as well.
- Things that no run of ladders reaches no longer say "by ladders", and auto walk no longer sets
  off up a ladder that does not lead there (the kitty litter chest on the Heights of Loneliness'
  third floor sent you to the far east vine). That chest now says it is reached through the first
  hole, into a cave, in the exits list.
- Ladders whose ends hang out over a drop, with no floor right under them (floor 3's vines), are
  now found by auto walk's ladder routes: walking to the first hole from the mini medal ledge goes
  down the vine first.
- Bloomingdale was called "Basement on Right Under Bridge" (a name from Dourbridge's list), so
  its way in from outside was "stairs down to the basement, under the bridge on the right", and
  so was the way out of its inn. It is now "Bloomingdale", and the field round it is "fields
  round Bloomingdale", so arriving in the town is announced.
- A building's floors read better: "Inn door", not "Inn Lv 1 door"; "Bloomingdale, Inn", then
  "stairs to Inn, floor 2" and "Inn, basement".
- Zere Rocks: the slime you talk to before the boss was missing from the people list (the game
  places it like a story character). It is now there as "slime", in the north east house, just
  in front of you as you come in.
- Zere Rocks' places have proper names: "door to the north east house, where the slime is",
  "stairs down to the cellar, beside the north east house" (the ghost, after the boss),
  "doorway by the big stone tree" and "way back down to the Heights of Loneliness". Before, they
  had names from Angel Falls ("Petra's House", "Petra's House B1", "Cave"). The walkthrough says
  the same.
- Places whose own name says where they are no longer say it twice: "Heights of Loneliness,
  outside", not "Heights of Loneliness - L7, Heights of Loneliness, outside".
- The outside of a place (Zere Rocks, the Heights of Loneliness) now uses the mod's own names for
  its exits; they were only used inside.
- A few object names were cut short: "statue of a beautiful large bird with its wings spread
  wide", "peculiar sculpture that sort of looks like a person".
- Auto walk to a chest, pot or barrel now stands you square in front of it, a step away (on
  your side of it), waits for the game to catch up with the pad, steps back if it carried you
  past, and turns you straight at it, then says "In front of treasure chest. Press A." Before,
  it aimed at the middle of the chest and could end on a slant beside it, where A does nothing.
- A chest is only counted as opened once the game says something after you press A by it.
  Pressing A beside one that did not open marked it "opened" anyway.
- Auto walk from a ledge to a chest on another ledge at much the same height (from the blue
  chest to the seed of deftness on the Heights of Loneliness' second floor) said there was no
  way there. It now goes down the vine and up the other one.
- Something up a ladder (or an exit down one) says "higher up, by ladders" instead of "no way
  there from here", and
  the Items list says "9 of them on other levels, up or down ladders or another way" where there
  are ladders, not "in other rooms".
- Auto walk squeezes along narrower ledges further off (the path round the second floor of the
  Heights of Loneliness is barely wider than you).

CHANGES IN 0.55
---------------
- Shops: equipment that changes a percentage (kung fu shoes' Evasion Chance) left out the
  people who can wear it. It now says "Jezza, Evasion Chance up 2.5%, 0.5% to 3%".
- Shops, "How many?": the list of how many each person holds no longer mixes in the equipment
  comparison ("Defence, Retro, Lebon 81"), and someone holding none says "none".
- Auto walk goes through a building when that is the only way. Out of Bloomingdale's workshop
  into its back yard, the weapon shop could not be walked to ("As close as you can get"): the
  only way out of the yard is back through the workshop. Now it says "The way is through the
  workshop: in at its door, out by its other door, and on", walks in, out of the workshop's
  other door, and on to the weapon shop. (A door that takes a moment to swing open no longer
  counts as being stuck.)
- Out of a building by a door named after the place ("Bloomingdale door") says "Bloomingdale",
  not "Bloomingdale, Bloomingdale".
- Someone with people all round them (Marion at her table, between her two guests): auto walk
  kept bumping into the guests and gave up ("Stuck"). It now goes to the spot in front of them,
  the way they face, across whatever is in between (Marion: across her table, from its far
  side), or failing that a free spot straight beside them; turns you to face them and says "In
  front of Marion. Press A to talk." (From beside her, A spoke to a guest.)
- The game window's menu bar (Game, Graphics, Screen, View, Wireless, Modern, Mods, Help) now
  opens from the keyboard, as in any Windows program, so your screen reader reads it: Alt and
  the menu's letter (Alt+W for Wireless, Alt+G for Game), or Alt on its own and then the
  arrow keys (Escape closes it). Not in fullscreen, where the menu bar is hidden. This changes
  the game itself (game patch 4): close the game and run Install DQ9 Access.bat once after
  updating, when the game says so.
- DQVC (Sellma's shop): each item now says its price and how many are left ("Metal slime
  spear, 45000 gold, 1 left, 5 of 6"), then, after its description, what it does for each of
  you ("Attack. Retro, cannot equip. ... Bish, up 43, 173 to 216") or, for other items, how
  many each of you and the bag already hold ("Held: Retro none, ... bag 5").
- Pavo, at the right end of the Quester's Rest counter: auto walk took you round behind the
  counter, where he only says "......". It now takes you to the front of the counter, facing
  him, where he talks to you properly (people behind a counter are talked to from the side
  they face).
- Erinn's menu (Stay at the inn, Canvass for guests, View the guestbook, Leave) was silent
  after you had been in DQVC: the game had put her messages somewhere the mod did not look.
  It now finds them there too.
- The Quester's Rest door's "Visit which room?" list was silent. It now reads each room as you
  move ("Royal Suite, 1 of 24"); up and down move through a page of six, left and right turn
  the page.

CHANGES IN 0.56
---------------
- Auto walk sets off at once: while a long route is still being worked out (a second or so in a
  big town such as Bloomingdale) it makes a start toward the place when the way straight on is
  open, instead of standing still, and routes are worked out about twice as fast.
- Auto walk steers round people standing in the way. In Bloomingdale, with a crowd at the foot
  of the steps up to Marion's gate, it kept walking into the man beside the steps and gave up
  ("Stuck"); it now goes round him.
- Bloomingdale: the gate at the top of those steps was called "door to a small room"; it is now
  "gate to Marion's yard".
- Doors in a slanting row of houses (Bloomingdale's Terrace House): auto walk came at the door
  along the row, ran into the house front beside it and said "it did not open". It now steps
  round to the front of the door and walks straight in.
- Going into a house by its door no longer says "Through ... In here: ..." with the things
  outside; the game takes you in and the mod says where you are.
- Wells: auto walk to a well stands you at its rim, facing it, and says "At the well. Press A to
  climb down." (It used to try to walk into it, then round the far side.)
- Starting or reloading the mod out in the street no longer says "Buy, 1 of 3" (the last shop's
  menu, still in memory).
- The Bad Cave walkthrough, on the story guide button: outside (which of the two entrances is
  the way in), floor 1 (the kidnappers' chair and their ladder; floor 1 is in pieces joined
  only through the caves below, so the steps follow the piece you are in), the caves under it,
  B1, B2 and the boss, Tyrantula, and what to do afterwards. Its exits are named ("cave
  entrance, left, the way in", "hole, east, down into the caves", "way on, west, down to B1")
  and so are its floors ("The Bad Cave - B1").
- The changes to auto walk listed above did not all reach the copy in your DQ9 access folder
  the first time; they are all in it now (the gate to Marion's yard is named in the doors list).
- The story guide and the dungeon walkthroughs are now on the left trigger and the right trigger
  (hold LT, press RT), easier to find than Back. LT and Back still work.
- The Bad Cave: the chair at the kidnappers' table only says "It's a rickety old chair" until you
  have overheard the kidnappers, which happens at the east end of their ledge, above their door.
  That spot is now in the objects list ("end of the ledge, above the kidnappers' door: walk here
  to overhear the kidnappers") until you have been there, and the walkthrough says to go there
  first.
- Signs: auto walk to a sign ended on its back ("standing on the wrong side of it") when the game
  marks the spot where it notices you on that side (the Bad Cave's sign by the bridge), or with
  your back to it when the last step was a correction. It now goes round to the front, settles,
  and keeps turning until you really face it.
- The Bad Cave's overhearing spot dropped out of the objects list if you had walked under it, on
  the floor by the kidnappers' door below the ledge, as if you had been there. It now only counts
  once you have stood on the ledge itself.
- The Bad Cave's kidnappers cannot be overheard, and their chair does nothing, until a step in
  Bloomingdale is done: talk to the ghost on the ground floor of Marion's mansion (it only says
  "......"), then examine the gravestone in the mansion's garden. The ghost is now called "ghost"
  in the people list. The Bad Cave walkthrough (outside and on the ledge) checks this and, if it
  is not done, says what is left; the overhearing spot in the objects list says "not yet" until
  then. Bloomingdale's story guide step says the same.
- The Bad Cave walkthrough also says to read the sign by the kidnappers' table before sitting in
  the chair (the chair needs that too), and leaves out the steps you have already done.
- The overhearing spot now counts as done only when the game says you have overheard the
  kidnappers, not when you have stood there (standing there too early hid it).
- Signs everywhere: auto walk now stands you where the game itself reads each sign from. The
  game marks a box in front of its signs (and gravestones, plaques and inscriptions); stand
  anywhere else and it says you are "standing on the wrong side of it". The mod now has those
  boxes from the game's files (76 of them), and walks you to a clear spot well inside the box, a
  step from the sign, then turns you to face it straight on (slanted if the sign stands at a
  slant, as some of Bloomingdale's shop signs do). Before, it guessed from the camera, which
  went wrong for signs that face sideways and in the open fields, where the camera turns.
  For anything without such a box it still goes by the camera, but never to the wrong side.
- Ladders and vines on the way are climbed for you more often:
  - Picking the end of a ladder you are standing at (the bottom end, from the bottom) now climbs
    it; it used to walk you to the foot of it and stop.
  - Picking something you cannot walk to that the mod had not yet marked out of reach (just after
    coming into a place, or in a big field still being worked out) now goes by the ladders when
    they lead there, instead of setting off on foot and getting stuck.
  - The Bad Cave walkthrough now says to pick the hole once the kidnappers' ladder is down: auto
    walk climbs down it on the way.
- Exits list: exits that all lead to the same place but each have their own name are now all
  listed. In the caves under the Bad Cave's floor 1, all four ways out go up to floor 1, so only
  the nearest was listed ("nearest of 4"), and the two at the west end the walkthrough talks
  about could not be picked. Exits with the same name are still grouped as before.
- Something the mod thinks you cannot walk to, at your own height and not far away: auto walk
  now heads straight for it, feeling its way along walls, instead of saying "There is no way
  to ... from here". The mod's map of the walls is sometimes wrong: at the foot of the
  kidnappers' ladder in the Bad Cave it showed walls all round, though you can walk straight
  east to the hole. It says first that the map shows no way, and gives up after about 40
  seconds if it really cannot get there.
- Chasing monsters that run away (metal medleys, metal slimes): auto walk now heads for where
  the monster is going, from how it has been moving, so it cuts it off instead of trailing
  behind it, and keeps after it in a straight line while nothing is in the way, instead of
  stopping to work out a route every time it gets no closer.
- The Bad Cave walkthrough said to examine Marion's doll after the fight, in the boss's lair.
  The scene there plays by itself; the doll is then back in Bloomingdale, by the grave in
  Marion's garden, and examining it gives the fygg. Once Tyrantula is beaten, the walkthrough
  (anywhere in the Bad Cave) and the story guide now say so, and the doll is called "Marion's
  doll, by the grave" in the people list (it was called Marion).
- The mod's map of the walls is sometimes wrong: it has walls the game lets you walk straight
  through (the Bad Cave's floor 1, round the foot of the kidnappers' ladder). Now, whenever you
  walk through one of those, by yourself or by auto walk, the mod forgets that wall and writes
  it down in dq9-access-walls.txt in the DQ9 access folder, so from then on the lists stop
  saying "no way there from here" and auto walk plans its route through. Walking up or down a
  ladder never counts.
- Walls of a ledge above you that start just over your head no longer count as being in your
  way (in the Bad Cave they made some places down below look shut in).
- The Bad Cave walkthrough on the ledge says to climb down the kidnappers' ladder first and then
  pick the hole, which auto walk heads straight for.

CHANGES IN 0.57
---------------
- Locked doors and gates inside a place: auto walk no longer tries to go through them. In the
  ship's hold, the barred gate to the room with two chests is locked (it opens with the Ultimate
  Key), and walking to the stairs from beside it went straight into it, so the game kept saying
  "The door is locked" and the walk stopped. The mod was missing the game's rules for that gate
  and for one other door in a dungeon; it has them now. A door the game says is locked when you
  walk into it is also counted as locked from then on, even where the mod has no rules for it.
- Something you cannot get to because it is behind a locked door now says so: "There is no way
  to treasure chest from here. It is behind a locked door, right next to you. The door opens with
  the Ultimate Key." Auto walk does not try heading straight for it.
- At sea: the exits list now has the towns and other places of the world (Bloomingdale, Hope
  Springs, Dourbridge, Gleeba and the rest, the ones the world map shows), nearest first, with
  the way to each. Pick one and auto walk sails there: straight for the nearest bit of coast by
  it where the ship can land, feeling its way along any land in between, and stops at that
  coast, saying where the place is from there. Sail on into the land to go ashore. The places
  come from the game's own world map data, the coasts you can land on from the ocean map.
- Sailing keeps clear of the other coasts you can land on: touching one asks "Disembark?" and
  stopped the sailing short (on the way to Gleeba you could end up ashore on the Slurry Coast).
  It now plans a route round the land and round those coasts, to the one by the place you
  picked. It says "Sailing to" at sea instead of "Walking to".
- Sailing goes right up to the coast by the place: it sails to just off it, on the water side,
  then straight into it until the game asks "Disembark?". It used to stop a few steps short and
  leave you to find the coast yourself.
- Vehicles: a new list. When you have gone ashore from the ship, the ship is in it, at the dock
  where you left it: pick it and auto walk takes you to the shore beside it, facing the ship,
  ready to press A to go aboard. The mod remembers where you left the ship, in dq9-access-ship.txt.
- The mod's sounds (the auto walk beep, the beacon, the bump) follow your sound output: when you
  switch to other headphones or speakers, or unplug them, they move to the new default output
  within a couple of seconds. Before, they stayed on the output that was in use when the game
  started, so after a switch you heard nothing from the mod until you restarted the game. This
  is a change to the game's part of the mod: close the game and run Install DQ9 Access.bat again.
- Gleeba: the exit to the Djust Desert, at the bottom of the long slope south of the square, was
  called "no way there from here", so auto walk would not go. Its box sits far below where you
  start, and the mod took that for another level; an exit you can walk right up to now counts
  as reachable however low or high its box is.
- Shops, "How many?": the number and the price were sometimes not read at all, nor when you
  changed them (Gleeba's weapon shop). Once you pick something, the game draws the item's
  details on the top screen last, and the mod looked for the How many? window only there; it
  now looks in the list's layout too.
- The ship, when it is not where you are: the Vehicles list says where it is docked ("ship, not
  here: it is docked in Western Wormwood"), named after the place where you went ashore, and
  picking it says where to go back to.
- The ship after a Zoom or a chimaera wing: it follows you, to the dock nearest where you
  arrive, out in the fields by the town (Zoom to Bloomingdale and it waits on the shore just
  south-west of the town gate, not at the town's jetty). The mod now finds the ship itself on
  the map, so wherever it has moved to, the Vehicles list has it as "ship" with its directions,
  and in a town it says to go out into the fields. Auto walk takes you to the shore beside it,
  up against its side, and says "Press A to go aboard". Before, it said the ship was at
  Bloomingdale's jetty, where it is not.
- At sea, places no ship can reach are listed as "not by ship", and picking one says why
  instead of sailing you to the nearest coast you can land on (Eastern Coffinwell's), where the
  game asked to go ashore somewhere else. The Tower of Nod: only the Starflight Express goes
  there, once the main story is finished. The Gortress and Gittingham Palace: the Gittish
  Empire has no coast to land on; the story takes you there later, and after that the
  Starflight Express flies there.

CHANGES IN 0.58
---------------
- The auto walk beep starts slow and gets faster the closer you get, like a parking sensor:
  about one a second from 25 steps away or more, down to about eight a second for the last
  step, and higher in pitch as you get near. Before, it beeped once for every step you walked,
  so it went at the same speed all the way.
- Shops, "How many?": the number and the price were not read in some shops (Gleeba's armour
  shop), even though they were read in others. Every shop's screen sits in the same place in
  the game's memory, and the mod kept the words and windows of the screen it had seen before,
  so in the next shop it could not find the How many? window. It now checks, every moment,
  that the screen is still the same one before using what it remembered.
- Shops, "How many?": when you have none of the thing, it now says "Held: none" (or how many
  you have), from the shop's Number Held window.
- Steam Audio for the mod's 3D sound: the beacon's knocks, the bump and the other sounds are now
  placed for headphones by Steam Audio (Valve's, free for any game: phonon.dll), which many find
  more natural than before, and a knock with a wall between you and it is muffled: quieter and
  duller, as a wall lets the low notes through, and partly so round a corner. If you have
  wandered off the way, a muffled knock tells you the way to it is blocked from where you stand.
  OpenAL's own 3D sound is no longer used: OpenAL Soft only sends the sound out to your
  headphones or speakers. This is a change to the game's part of the mod: close the game and
  run Install DQ9 Access.bat again. The download is bigger (phonon.dll is about 50 MB).
- Treasure chests that a story scene puts there, such as the red chest with the Magic Key in the
  Mirage Mahal's dome, are in the items list now. They were missing, as they are not in the
  map's own list of things.
- The Mirage Mahal's doors and exits have names that say where they go and which one is which:
  "Mirage Mahal's main door, into floor 1", "stairs up to the roof, east", "north door into the
  dome, to the room with the red chest", "door south, out to the front terrace" and so on,
  instead of the game's builders' names ("Palace Lv 2-1"). Its floors are called "Mirage Mahal,
  floor 1" to "floor 3, the dome".
- Gleeba, Drak the lizard: once Misslei has asked you to help find him, the objects list has
  "shady spot by the north western tree, where Drak the lizard hides" (in the north west of the
  town, behind the Mirage Mahal). Walk there and use the Clap party trick to scare him out.
- A walkthrough for the Plumbed Depths, under Gleeba (hold LT and press RT): each part of B1,
  the ghost king's room, the jail and the graves behind the purple door, B2, B3 and the boss,
  the Grand Lizzier, with the chests on the way. B1's lower part, with its chest, the purple
  door, the ladder and the stairs to B2, is only reached through the ghost king's room (in by
  its roof, out by its south door), which the walkthrough says when you are in the upper part.
- The Plumbed Depths' doors and exits are named for where they go ("stairs up onto the roof of
  the ghost king's room", "purple door to the jail", "stairs down to B2, the way on, at the top
  of the ladder"), and its parts for what they are ("The Plumbed Depths, B1, the jail").
- Exits at the top of stairs no longer say "stairs to exit inside, to the next room".
- Auto walk no longer heads straight for something it cannot find a way to when it is on
  another level (lower down or higher up), which got you stuck against a wall; it says there is
  no way there from here, as before.
- Low archways: auto walk and the lists thought the archway under the Plumbed Depths' stone
  bridge, on B1, was a wall (its top is only a little above your head), so the ladder up to the
  stairs to B2 was "no way there from here" and auto walk stopped short. Walls that start just
  above your head are now left out, so it walks you through.
- The Plumbed Depths: the ladder down the hole on B2 to B3, and the ladder back up from B3, are
  in the exits list ("ladder down the hole to B3, the way on"), not with the items.
- Leaning ladders, such as the one down the hole on the Plumbed Depths' B2: auto walk only
  walked you to it and said "Arrived", without climbing, because its two ends are a step apart
  and the mod did not see them as one ladder. It now climbs it like any other ladder.
- Swinedimples Academy: its parts have proper names ("Swinedimples Academy, main building,
  floor 1", "..., dormitory, floor 1, the cafeteria") instead of the game's builders' names,
  one of which ended in a stray "@" when read out, and its doors and exits say where they go
  ("main building's front door", "chapel door, north", "stairs up to floor 2, west", "way
  out of the Academy, to the fields").
- Swinedimples Academy: once Fred has run off at midnight, the stairs that open at the
  founder's grave, east of the main building, are in the exits list ("stairs down into the Old
  School, at the founder's grave"). The game opens them with a story scene and does not list
  them with its exits, so the mod did not know they were there.
- A walkthrough for the Old School (hold LT and press RT): B1's library, B2, the classroom and
  the boss, the Dreadmaster, with the chests on the way; and its stairs, ladders and parts are
  named for where they go.
- A chest down in a sunken part of a room, below a walkway you are on (the Old School
  library's chest in the bay under the bridges), was said to be reachable, and auto walk
  stopped on the walkway above it: "As close as you can get, 2 steps right". A chest only
  counts as reachable from a spot beside it, not from the far side of a wall, so it is now
  "by ladders", and auto walk takes you down the ladder and round to it.
- Working out where you can walk from the foot of a ladder, right against the wall it hangs
  on, could start on the far side of that wall, so a way on from the ladder was missed.
- Getting onto a ladder: when walking straight at it does not get you on within two seconds
  (the Old School library's ladder down from the bridge, which auto walk pushed at on a slant,
  so you slid along the bridge's edge: "At the ladder, but could not get onto it"), auto walk
  steps to the spot square in front of it and walks straight in.
- When auto walk's way is a long way round and sets off away from where you are going, it says
  so: "The long way round, about 150 steps: it sets off away from it." The Old School
  library's stairs back up to the Academy, from the north part of the library, are north up the
  book stairs, over the shelves all round the west side, down, and east along the bottom.
- Auto walk's route over narrow ways (the Old School library's shelf tops) is now found from
  anywhere in a place that is not a big field. Before, from more than 40 steps away as the crow
  flies (the landing on the stairs down to B2), it gave up and walked you to a dead end in the
  library's east passage instead, so you never got to the stairs back up to the Academy.
  Picking them again from that dead end found the way, but it was lost again further on.
- Old School, B2: auto walk to the open door in the wall, to the classroom, stopped in the
  passage east of the room with the beds: "it did not take you through". The only way round
  is past a pot standing in a narrow passage in the west, and the route kept a pot's width
  clear of it. That pot blocks the passage: the way on is to lift and smash it. When there is
  no other way, auto walk now goes past monsters and people standing in the way (they move),
  and a pot or barrel standing in the only way on is smashed: auto walk faces it, presses A,
  says "Smashing the pot in the way. Auto walk goes on after.", and walks on once the
  messages are gone.
- Coffinwell's well: the man locked in the cell, who was "sailor in a striped shirt", is now
  "prisoner locked in the cell, who has a side quest; the door opens with the Ultimate Key".
  His quest is The Not-So-Great Escape, and the door to his cell opens only with the Ultimate
  Key, which comes late in the story.
- Pots and barrels in the way are smashed: when auto walk's way round them would be much
  longer than straight through them, it goes straight through and smashes them on the way (as
  well as when there is no other way at all). Next to a chest, pressing A for a pot can open
  the chest instead.
- Porth Llaffan's inn: auto walk to Glitzy, sitting in a booth, went "across the counter" to
  the far side of the room and out of the inn door. The innkeeper's place to talk from, by the
  inn counter, was taken for his. A talk spot by a shop or inn counter now only counts for the
  shopkeeper or innkeeper there, so auto walk takes you straight to Glitzy.
- Battle Records: opening an empty Guest List said nothing. It now says "The Guest List is
  empty: no one has come to stay at the Quester's Rest yet."
- Battle Records' Wardrobe: each item's numbers are read after its description, as the game
  shows them: "Defence 11, Agility 20, Magical Mending 8".
- Test 3D sound, in the mod's settings, now says first whether Steam Audio is working, and
  ends with the knock in front again from behind a wall, muffled, so you can hear the
  difference. Steam Audio places the knocks round you much as before (both use the same kind
  of 3D headphone sound); the change you hear is the muffling, and only when what the beacon
  leads to is behind a wall from where you stand: while it leads you along a route, round
  corners, each knock is a step you can walk straight to, with nothing in between.
- Sailing to Batsureg from the east sailed south round the land and stopped far short. The
  way is north and round, then south down the channel west of Swinedimples, past a little
  island, but the room kept clear of the coasts you could land on closed the channel. The
  coasts are now kept clear of piece by piece (a box round a long slanting coast covered a
  wide stretch of sea besides), with a little less room than before. Working out the way
  there took most of a minute before the ship moved, which seemed like nothing happening; it
  now takes a second or two, and any walk or sail that takes longer to work out says "Working
  out the way."
- The game stuttered with Steam Audio: every sound, each beep of auto walk too, was worked
  out afresh for your two ears as it played. The game part of the mod now keeps each sound
  once worked out (the same sound from the same way and as muffled is the same sound) and
  plays it again. This is a change to the game's part of the mod (patch 7): run Install DQ9
  Access.bat again, with the game closed.
- Batsureg: auto walk to the exit to the cave (the church and item shop) never took you in.
  It went up onto the rise over the cave mouth and said you had arrived; then, from below, it
  came at the cave mouth from the side, where a low wall is, and from just inside its end did
  not go on in. A route ending well above or below where you are going no longer counts as
  getting there; which side of an exit is closed off is worked out at the exit's own height,
  not yours; and an exit closed off on both long sides, like this sunken way into the cliff, is
  walked into from its open end and on along it, which takes you into the cave.
- Out of Batsureg's cave, the exit back to Batsureg was "no way there from here", and walking
  straight for it went the wrong way. The floor the map gives stops a few steps short of the
  way out, with nothing at all in between. An exit whose box is a few steps past the end of
  the floor, with nothing between, now counts as in reach, and auto walk walks you out.
- Gerzuun: auto walk to a chest up on a ledge stopped on the path right under it and said "In
  front of treasure chest. Press A." Auto walk now goes to a chest at its own height, up the
  slope and along the ledge to it, and does not count you as there while you are under it or
  over it.
- "Working out the way." was said again once a walk had set off; it is now only said before
  the first route is found.
- Wardrobe: clothes said "cannot equip" after the description; that is left out.
- Doors that did not open to auto walk (Stornway's Quester's Rest door, and the door out of
  Stornway Castle's well), which open at once walking straight into them yourself: when
  pushing at a door does not open it, auto walk now walks straight up, down, left or right on
  the screen into it, the way you would, before trying its other side.
- Gerzuun: the game's list of things on the first floor has a treasure chest against the
  slanting rock that the game never puts out, so auto walk took you to it and A did nothing.
  When you stand on the spot of a chest that is not really there (walking right through it),
  the mod now says "There is no treasure chest here after all" and leaves it out of the items
  list for the rest of the session. Auto walk to a chest also leans on it a moment longer
  when it gets there, so a chest like that is found out at once.
- A step-by-step walkthrough for Gerzuun, on the story guide button (Y, or LT + Back): the
  village (which huts and the cellar are worth a visit, and what is in them), each hut, the
  cellar and the well, the Hidden Passage and the Depths, where the Bodura grass is, and how
  to get it back to Batzorig. It stays there after the story moves on, for the chests.
- Some unopened chests were missing from the items list: the ones the game opens from a spot
  in front of them, such as the chests up on Gerzuun's walkways at the ends of the bridges.
  They are listed now, and auto walk takes you to that spot and faces the chest.
- After Barbarus's attack, on the way to Wormwood Creek, auto walk stopped at once and the
  manual walk beacon was silent: the game leaves its battle phase set after that story battle,
  so the mod thought a battle was still going on. It now also checks that the battle's own code
  is loaded, so a left-over phase no longer counts as a battle.
- In the Wormwood Creek armour shop one chest was listed twice: once where it stands and once
  at the spot the game opens it from, two steps off. Opening it marked the copy as opened, and
  going to the chest again then had the mod say it was not there and drop it from the list.
  The copy is gone now; whether a chest has been opened is read from the game itself (so
  chests opened before are said to be opened too); and the "not there" check now needs you
  right in the middle of the chest's spot, and never fires for a chest the game knows about.
- Wormwood Creek: auto walk said there was no way to the Inn and the Item Shop. The lane north
  from the top of the slope in the middle of the village, to those two doors, has walls but no
  floor in the game's map data, so the mod did not know you can walk it. It now does, and every
  door in the village can be walked to (Inn, Item Shop, House, Church, both armour shop doors
  and the well).
- A step-by-step walkthrough for the Bowhole, on the story guide button (Y, or LT + Back):
  outside, the first cave and its holes, each basement floor (chests, the short cuts, the way
  down), and the boss, Gadrongo, with what to do with the Wyrmlight Bow after.
- The Bowhole's first cave: the three holes you drop through to the floor below were marked
  "no way there from here", because the way out they lead to is far below you. A hole in the
  floor is now counted as reachable, and auto walk walks you into it.
- Alltrades Abbey: the nun who runs the inn was "no way there from here". Her counter is a
  wall in the game's map data, deeper than talking reach, so she seemed out of reach. Someone
  behind a counter is now reachable when the spot to talk from in front of it is, and auto walk
  takes you there and faces her.
- The Misc. menu said "Mod settings" in the middle of the list (after Tactics, or after Volume
  Settings) and moved the cursor on: the game writes the menu afresh each time the cursor
  moves, and for a frame the list looked shorter; and a press onto Quick Save was taken as a
  press past it. Mod settings now comes only after Quick Save (or up from Heal All).
- After sleeping at the Alltrades Abbey inn, the dream scene was announced as "None, inside".
  A scene with no place name is no longer announced.
- Battle Records: the sixth button was called "Guest List", and opening it said the guest
  list was empty. It is the Quest List. Its first screen now reads its two choices (Normal
  Quest List, Extra Quest List), and in the list each quest is read as "Quest 13, All Fired
  Up", or "not found yet", then whether it is underway or complete, then the quest's words
  from the box below. The list comes sorted with the quests you have accepted and not finished
  first; left and right turn the page.
- Spells & Abilities: each spell or ability in the list now says what it does after its MP
  cost ("Evac, 3 MP, you have 158. Exit instantly from dungeons, caves, and towers."), read
  from the game's own help text. And the menu's name is no longer said again each time you
  move to the next person or back out to the list of people.
- Upover inn: auto walk took you up among the beds behind the innkeeper, at his back, so A
  did nothing. Where no counter is found the usual way (his counter is a wall, not a raised
  floor), auto walk now goes out the way the person faces, past the counter, to the first
  clear spot, and faces them from there.
- A step-by-step walkthrough for the Magmaroo, on the story guide button (Y, or LT + Back):
  each floor, L1 to L6, with its chests and the way up (L4's tangle of stairs too), the
  summit, and Greygnarl.
- The Magmaroo, L2: the seed of defence chest is listed by the map two steps from where it
  stands, so standing on that spot said "There is no treasure chest here after all". It now
  says the chest is a step or two off and the other treasure chest in the list is it.
- The Magmaroo, L4: auto walk to the stairs up to L5 went down under the walkways into the
  lava lake, where the game stops you. The map file has the lava as floor all the way under
  the walkways, a step below them; floor with another floor just above it, too low to stand
  under, is now left out, so the route follows the real dirt paths at the level of the lava
  (between walls) and the stairs. Auto walk now also stops and works the route out again if
  you end up at a different height from the next point of the route.
- The Magmaroo walkthrough: L1's text now comes up on L1 (it was filed under a map the
  floor does not use), the two other parts of L3 have text of their own, and L4's way on
  is told step by step: the dirt path by the lava, the empty area, the second dirt path and
  the stairs up at its end.
- Shops now say what kind of weapon or gear each item is, after its name, when the name
  does not already say it: "oak staff, wand, 120 gold", "giant wrench, hammer", "partisan,
  spear", "Trodeface, head gear", "plain clothes, body armour". The kinds are the game's own:
  sword, knife, spear, axe, hammer, staff, wand, whip, claws, fan, bow, boomerang, shield,
  and head, body, arm, leg and foot gear and accessories.
- The Magmaroo's summit: the lists said "no way there" for the chest and the stairs down even
  though the way was open. Where you can walk from where you are was worked out once, as you
  arrived, and kept; it is now worked out afresh every 15 seconds or so, and after auto walk
  gets stuck. When auto walk is stuck with someone close by (Greygnarl lying across his
  lair's doorway), it now says who, as they may be in the way.
- Audio description of story scenes. While a scene is going on (a message up in the last ten
  seconds, or the game walking you about), the mod says who appears, who leaves and who
  moves where, once they stop: "Greygnarl comes up to you", "the old woman walks away, now
  5 steps left", "the guard appears, 4 steps up", "you walk 3 steps down". It is worked out
  from where the game puts its characters, so it tells movement, not faces or spell effects.
  Ordinary townsfolk are only told for longer walks close to you. Turn it off or on in Mod
  settings (end of the game's Misc. menu): "Describe story scenes".
- Audio description of the game's drawn movies. The game has four: the opening, the battle of
  Greygnarl and a dark dragon long ago (shown later in the story), the demo that plays at the
  title screen, and the "to be continued" card. When one starts, the mod tells what is on
  screen, shot by shot, timed to the movie, in between the music. The descriptions are the
  mod's own words.
- A walkthrough for the Gortress (the guide key, in any part of it): the first days in the
  prison and Sterling's tour, the morning at the gallows and fetching your companions from
  Stornway, then the break out: the watchtower's machine, Goreham-Hogg, the Ultimate Key and
  the four cells below. The steps follow how far the story has gone.
- Just after coming into a place (up the stairs from the Gortress' cells), the lists said
  "no way there" for everyone for a while, and auto walk would not go. What can be reached
  is no longer worked out once and kept in your first three seconds in a place.
- Scene description no longer tells who moves where ("Greygnarl comes up to you", "you walk 3
  steps down"); it only says who appears and who leaves during a scene.
- Auto walk to someone who keeps walking about on the other side of a wall or counter (the
  Gortress' slaves, going round inside their pen in the east corner): by the time you got
  there they had moved off, and A talked to no one. Now, if they have moved off, the mod says
  so and waits with you; when they come back by, it turns you to them and says "in front of
  you now, press A". Walking off, or half a minute going by, stops the wait.
- The movie descriptions did not start (the title screen's demo played with none). The mod
  now tells a movie is playing from where the game is reading the cartridge, which it reads
  the movie from as it plays; if it catches one a little way in, it starts from that point.
- Scene description (who appears and who leaves) is taken out: it told the wrong things.
  The movies are still described.
- The Gortress' throne room: "story character 1" and "story character 2" in the people list
  were the fire bowls each side of the throne, which cannot be talked to. They are left out.
- The Gortress: the way down to the cells, at the top of the small tower in the middle, was
  put at the cells' door at the bottom of the tower, right under it, so auto walk could not
  get to it. An exit is now only matched with a door at its own height: the way down is
  "exit to Cells - Stairs" in the exits list, right by the top of the tower.
- The Gortress' Slurry Quay: auto walk from the bottom of the stairs you come down by went
  straight back up them (the first step brushed the end of the stair rail and slid along it
  up the stairs). Auto walk now first steps straight out from the stairs or door you are
  standing by, then follows the route.
- The Observatory's 1st floor: the hall's ten doors are now named by where they are, counted
  from the way in at the south, then what is behind them: "1st door on the left, a small room
  with bookshelves and a second door out", "3rd door on the right, a room with pots and
  barrels", "door straight ahead, ...". In the rooms (which the game keeps all on one map),
  the door of the room you are in is "door back to the main hall" (and "door to the next
  room" where a room has a second door); the other rooms' doors and stairs, which you cannot
  get to from in there, are left out of the lists.
- The Observatory's hall: its three ways in on the upper floor, up the stairs just inside the
  door outside, were all called "passage". They are now "way into the big room behind the
  hall, up the hall's stairs, where Apus Major is" and "way into a room on the left / right,
  up the hall's stairs". The story guide says the way to Apus Major.
- The Starflight Express: Sterling was listed as "Stella, story character" (a name learned
  from what Stella once said where he now stands); a story character now always gets the
  game's own name for them. The front carriage's back door was called "door to Mountain
  Pass" and is now "door to the back carriage"; its way out is "door out of the train, onto
  the Observatory's top floor".
- The story guide, back at the Observatory after the Realm of the Almighty: board the
  Starflight Express, talk to Sterling twice and choose Gittingham Palace, then north from
  the blue tree into the palace.
- The Starflight Express' cab: auto walk to Sterling went "across the counter" to a spot
  behind a pillar two steps off him, and wandered back into the other carriage. Only
  something right in front of someone counts as a counter now; Sterling is walked straight
  up to.
- A walkthrough for the Realm of the Almighty (the guide key, in any part of it): up the
  glowing stairs, the Temple of the Almighty and the others inside it, the two small temples
  off the sides (a white knight's shield in the west one, inscriptions in the east one), the
  stairs beside the temple door up past the rainbows and a mighty armlet, and the light at
  the top where the fyggs are offered.
- The story guide after the fyggs came back to the Observatory said to go to Gittingham
  Palace; the Realm of the Almighty comes first, and the guide now says so.
- The Realm of the Almighty: the two "stairs up to Temple of the Almighty" beside the temple
  door are side steps into the same hall as the door (the game counts them as stairs up into
  it), not a way to its upper floor; they are now called "side steps into the Temple of the
  Almighty, the same hall as its door". The walkthrough is corrected: in by the temple door,
  then north through the hall to the stairs up in its far corner, to the light.
- The Temple of the Almighty: its exits are named for what they are: "stairs up to the
  temple's top floor, the way on" (one on each raised side of the hall) and "way back out to
  the square in front of the temple". The walkthrough says to take the stairs up on the
  side you are on.
- The Temple of the Almighty's top floor: the light where the fyggs are offered was in no
  list (the game keeps it as part of the story scene, not as a thing to examine). It is now
  in the objects list, "the light, up on the raised platform", and auto walk takes you up onto
  the platform to it.
- Bloomingdale's armour stall: auto walk took you to the side of the stall, where the keeper
  only chats; she sells from the other side, where the game's talk box for her is. A talk box
  that a shopkeeper stands at the edge of is now used (only one round the person themselves,
  well inside it, means they can be talked to from anywhere).
- Upover's weapon shop: the keeper stands two steps back from his counter, so the mod took
  the floor in front of him for his own and said "lower down, no way there". A counter
  further off from someone now still counts when the floor in front of them is on their
  side of it, and auto walk takes you down the shop's steps to the counter.
- Smoother: switching lists and moving through them no longer makes the game stutter. Where
  you can walk from where you are (used to tell what is out of reach) was worked out again,
  all in one go, on almost every list key press in some places (a tenth of a second or more
  each time in Upover). It is now worked out a little each frame a few seconds after you
  arrive, kept while you stay in that part of the map, and refreshed in the background
  rather than all at once; the out of reach checks for each thing on the list are
  remembered too. Background work (routes, planning a walk) takes a smaller slice of each
  frame, and the check for the game's movies looks through memory once a second instead of
  three times, and not at all in battle.
- The speech log (only written when dq9-access-debug.txt is in the folder) is kept open
  instead of being opened and closed for every line, and is started afresh (the old one kept
  as dq9-access-speech.txt.old) once it passes about 1.5 MB.
- A walkthrough for Gittingham Palace (the guide key, in any part of it, until King Godwyn is
  beaten): in by the South door, the right hand corridor to the East part, the North part's six
  chests and the Secrets of the Supreme Sage bookshelf, the West part's roof chest, out into the
  palace grounds, the rooms off them with the seed of deftness, the dark shield and the
  healing light, up through levels 2 and 3 (recipes, the seed of skill on the ramparts, the
  red and blue chests), Goresby-Purrvis at the top and King Godwyn beyond.
- Gittingham Palace's grounds: the four "passage" exits are named for where they are and
  where they lead (on the ground into the west or east room off the grounds, up on the west or
  east rampart into level 2), and the throne room door is "door to the throne room, guarded by
  Goresby-Purrvis"; the guide says it opens once he is beaten.
- After a battle, where you can walk is no longer worked out again from scratch (the battle
  counted as arriving somewhere new).
- Gittingham Palace's North part: its six chests stand in a walled square open only on the
  east side, which the west half (where the West part's door brings you) does not reach. The
  items list and the "no way there" message now say so and give the way in (from the East
  part, through its North door), auto walk no longer heads straight at them into the wall, and
  the walkthrough is corrected: the West part leads to the North part's west half and the
  stairs up to North level 2 (bookshelf, and the way out to the roof chest), not straight to
  the roof.
- Gittingham Palace's North level 2: the bookshelf with Secrets of the Supreme Sage is on the
  east side, across a hole in the floor from the west side the West part's stairs bring you
  to, and no way leads round. Its exits are named ("hole in the floor in the middle: drop
  through it ...", "stairs down to the North part's west half" or "east half", "door out onto
  the palace grounds' west rampart"), the hole can be walked to (auto walk heads straight off
  the edge into it), the book and the chests seen down in the hole say how to get to them,
  and the walkthrough gives the quick way: drop through the hole, open the six chests you land
  among, walk out of their square on its east side and take the east stairs up to the book.
  The North part's two stairs say which side of North level 2 they lead to.
- Treasure chests close together (Gittingham Palace's six, two steps apart): one you had not
  opened could be listed as opened. The mod's own note of where you pressed A could land on
  the chest next to the one you opened, and a chest could take its neighbour's record in the
  game's list of things to check. Each record now goes to one chest only, nearest first, and
  what the game says about a chest goes before the mod's note.
- Gittingham Palace, the rooms off the grounds (where you come to after the west room's door):
  the blue healing light is in the objects list, "blue healing light, on a low platform", and
  stays there after you use it; auto walk takes you up onto its platform. The two "passage"
  exits there are "stairs up to level 2", and the way down beside the light is "way down to
  the Oubliette, sealed by a shining barrier until King Godwyn is beaten".
- The names put in by hand for a few story spots were lost (the list of them was written
  twice and the second one replaced the first): the end of the Bad Cave's ledge, where you
  overhear the kidnappers, and Gleeba's shady spot where Drak the lizard hides are named
  again.
- Gittingham Palace: better exit names on level 2 ("stairs up to level 3, east" or "in the
  middle", "stairs down to level 1, by the healing light" or "the north corridor", "way out
  east, onto the east rampart, towards the seed of skill chest", "way out west, onto the west
  rampart", "door out south, onto the walkway in the middle of the palace grounds"), in the
  rooms off the grounds ("way out to the palace grounds' west yard" or "east yard", "stairs up
  to level 2, in the north corridor" or "by the healing light"), the entrance hall's "front
  door, out to the palace entrance", and the North part's doors back to the West and East
  parts.
- Battles: with two party members alike in max HP and max MP (Retro and Bish, both 202 and
  13), the target list for a healing spell read the same fighter's HP for both: Bish said "HP
  202 of 202" while he was down to 68. Each member's numbers now come from their own fighter
  (the battle keeps them in the party's order), so the target list, H and M, and the status
  read the right HP and MP for each, and "whose turn" is said for those two as well.
- Gittingham Palace after King Godwyn: the walkthrough in every part of the palace now gives
  the way to the Oubliette (out of the throne room, down through level 3 to level 2's middle
  door, whose shining barrier is gone, across the floor that hurts, down past the priest),
  and "Next in the story" says the same instead of still telling you to travel to the palace.
  Level 2's middle door is named "middle door, behind a shining barrier until King Godwyn is
  beaten: the way down to the Oubliette".
- A walkthrough for the Oubliette, floor by floor: the one path on the first floor, the hidden
  tunnel to two chests on the second, the cells to open and the Celestrians to talk to, the
  winding paths, the boxes to cross on the last floor, the blue chest, and the prisoner at the
  end (the battle there cannot be won).
- The throne room's way out was called "front door, out to the palace entrance" (a name for
  the entrance hall, borrowed because all the palace's floors share one file): it is "way back
  down to the top of the palace grounds, where Goresby-Purrvis stood".
- For working on the mod: a file called dq9-access-snap.txt in the access folder takes the
  same snapshot as the capture key, without a word, and is removed.
- Gittingham Palace, level 2's middle door: it is reached from level 2's north side, and the
  walkway in the middle (where level 3's middle stairs and the door from the palace grounds'
  walkway bring you) does not lead there. The door now says so and gives the way (up the
  middle stairs to level 3, then level 3's other stairs down), auto walk no longer heads
  straight for it up the wrong stairs, level 3's two stairs are named ("stairs down to level
  2's north side, the way to the middle door and the Oubliette", "stairs down to level 2's
  middle walkway, which does not reach the middle door"), and the walkthrough says which.
- Gittingham Palace: corrected the way to level 2's middle door. Level 3's second stairs down
  are in a walled off part of level 3 with the bookshelves, which its main part does not
  reach, so the way onto level 2's north side (where the middle door is) is up from the
  ramparts: out of level 3 to the palace grounds, down onto a rampart, and the passage up on
  that rampart, into level 2. The door, level 3's stairs and ways out, level 2's stairs up to
  the bookshelf room, and the walkthrough all say so now, and auto walk no longer heads
  straight for an exit whose name says it cannot be reached from where you are.
- Gittingham Palace: the way to level 2's middle door corrected again. The raised middle of
  the palace grounds, where level 3's ways out lead, does not reach the ramparts; the way is
  down level 3's middle stairs to level 2's walled in walkway, out by its south door onto the
  palace grounds' walkway, and up a rampart passage into level 2's north side. The names
  say so ("stairs down to level 2's middle walkway, the way round to the ramparts and level
  2's middle door", "door out south, onto the palace grounds' walkway, the way round to the
  ramparts", "way out onto the raised middle of the palace grounds"), and so do the door and
  the walkthrough.
- An exit whose box lies wholly below your feet, on the level beneath, is now out of reach
  ("lower down") instead of a step away: the rampart passages seen from the raised middle
  above them.
- Gittingham Palace: the stairs in the room behind level 2's middle door are named for where
  they go, "stairs down to level 1's middle, by the priest and the way down to the
  Oubliette" (they were "the north corridor"), and the stairs back up from there "stairs up
  to level 2, to the room behind its middle door". The walkthrough says the same.
- The nearby (E) list: things with the same name now get a number each, as people already
  did: "treasure chest 1", "treasure chest 2, opened", "pot or barrel 3", "exit to Underground
  Passage & Cave 2", "bookshelf 1". Each keeps its number while you are in that place
  (monsters by their place in the game's list, everything else by where it is), and a chest
  keeps its number once it is opened. Doors with the same name still get side words instead
  ("left", "right", "middle").
- Gittingham Palace's grounds: the outer west rampart (where North level 2's west door comes
  out) leads only to the roof chest; it does not reach the rampart passages up into level 2,
  which are on the inner rampart by the palace's raised middle. That door is now "door out
  onto the outer west rampart, which leads only to the roof chest", the two rampart passages
  say where they are reached from (the palace grounds' walkway in the middle) and give
  another way onto level 2's north side, and auto walk no longer heads straight for them
  from places that do not reach them. The walkthrough adds the way from the ground: out of
  the East part into the east yard, round to the passage into the west room off the grounds,
  and up the stairs by the healing light.
- The Starflight Express: the list of stops Sterling offers after "Just let me know which stop
  you need droppin' off at, then." is read ("The Observatory, 1 of 5", "Alltrades Abbey", ...
  "Cancel"), with the cursor as you move it. It was silent: his line asks no question, and the
  stops are a list of their own among the game's messages.
- The Starflight Express's stops: the cursor is now read from the list's own cursor (the game
  keeps it lower down in memory than other lists'). Before, the mod could not find it and read
  a cursor from somewhere else, so moving through the stops said the wrong one, or jumped back
  to "The Observatory".
- A walkthrough for the Realm of the Mighty (chapter 17), on the guide key in every part of
  it: the outside and the blue panels, L1 and the floors below it, L2 to L6 with their chests,
  Goreham-Hogg and Hootingham-Gore, the long vine and the walled garden, the shortcut door,
  and the floors above: Goresby-Purrvis, Corvus and Barbarus.
- A chest just across a wall from where you can walk is no longer counted as within reach
  because it is close as the crow flies: some spot you can walk to near it must have no wall
  in between. The Realm of the Mighty's chest in the walled garden by the long vine, which
  auto walk could not get to, now says it is out of reach and how it is reached (down the long
  vine from high up, after L5), and auto walk no longer sets off for the vine instead.
- Auto walk keeps out of a doorway that takes you to another area (a door with no box of its
  own, standing in an open gap in the walls), unless that door is where you are going: on the
  way to the Realm of the Mighty's chest behind the left door, it walked into the door and
  took you into L1.
- That chest, treasure chest 3 by the two doors, is out of reach from the front: it is on the
  far side of the building's back wall (the left door only has a small alcove behind it), and
  the way round the east side did not reach it when tried. The list says so and why.


Realm of the Mighty, outside: easier to find your way
- The ways into the Realm's inside parts now say which part they lead to and how high up they are: "way into Interior 2, up on the ledge above the doors", Interior 3 and 4 each have a lower or upper (or east and west) one, then Interior 5 near the top and Interior 7 at the top by the long vine.
- The three doors at the bottom are named: the left door into Interior 1 (the way in), the locked right door (a shortcut you open from inside later), and the door back into the Starflight Express.
- High-up ways in are no longer said to be a walk away when you're on the ground. The garden at the foot of the long vine, and the things in it, count as out of reach unless you're in the garden.
- Fixed: an exit whose box sits a little below the floor it's on (like the lower way into Interior 3) was treated as an unknown height, so the list said you could walk there.

Realm of the Mighty, L1 (Interior 1): chest 3 and easier navigation
- Fixed: the mod thought you could step off the side of a ramp, or off a ledge, onto a floor that runs underneath it. In L1 that made the walk to treasure chest 3 go down the east ramp and try to get under it, so it went back and forth on the ramp. Now the list and auto walk don't count those steps. This applies everywhere, so a few things elsewhere that were only "reachable" that way now say there's no way there from here.
- Treasure chest 3 (east, on the walkway behind the railing) now says how to get to it: from L1's upper part, which you come down to by the stairs from L2. Go down the ramp to the east, south to the ladder, up it, and south along the walkway.
- The exits have names: the way back outside, the ways down to Interior 1-A (lower and upper) and 1-B, and the stairs up to L2. The four doors into Interior 1-C are listed separately (far west, on top of the raised block, north west, north high up) instead of only "nearest of 4", so you can see that the far west one is the one you can walk to.
- The L1 walkthrough is corrected, and has a new step for the upper part. It starts with that step when you're up there.

Realm of the Mighty, L4 (Interior 4)
- The exits have names: the two ways down to L3 (the nearer one by the south entrance, and the north east corner one) and the two ways out to the ledge outside (south east and south west).
- The L4 walkthrough now starts with the main way on: L4 is a side trip, and the way on is back down to L3, through the door to Goreham-Hogg's room in the middle, and up its stairs to L5.

Realm of the Mighty, L5 (Interior 5)
- Fixed: the blue chest at the tip of the walled path (treasure chest 1) said there was no way to it while you stood right in front of it. It sits right up against the wall, and the check stopped too close to its middle, which is on the wall's line. A chest is now checked to about a step short of its middle.
- The exits have names: the way out at the far south, to the outside high up by the top of the long vine (the way on), and the way down to L3, into Goreham-Hogg's big room.
- The L5 walkthrough now starts by saying the way out at the far south is the way on.

Realm of the Mighty, outside: the seed of life
- Fixed: from the top, after L5, the seed of life chest in the walled garden still said there was no way to it, so auto walk wouldn't go. It now counts as reachable from the top, "by ladders": auto walk takes you to the top of the long vine and climbs down it first. From the ground it's still out of reach.
- Also, a chest the mod has a note about now says "by ladders" and lets auto walk use the ladders when a run of ladders does lead there from where you are.
- The garden notes now say how to get there (climb down the long vine from the top, after L5) instead of "you only reach much later".

Smoother lists, and ladders with a monster in the way
- Lists respond faster. Reading down a list, each thing out of reach checked again whether a run of ladders leads to it, and each check worked out the floors round you and round each ladder's ends from scratch. That caused a short pause on every line (up to about 40 ms in places with ladders). Those results are now remembered for the map you're on, so only the first line after you move costs anything.
- Climbing a ladder: auto walk now gives up only when the climb stops getting anywhere, not after 10 seconds. The Realm of the Mighty's long vine takes most of that to climb.
- If you stop short of a ladder's end because a monster is at its foot or top (a cumulus vex sits at the foot of the long vine), it says so: "Stopped on the ladder: cumulus vex is in the way at its foot. Waiting for it to move." It keeps pressing for up to 30 seconds, until the monster moves off or comes for you.

Realm of the Mighty: from the walled garden to the doors at the front
- From the walled garden, auto walk to the doors and things down at the front (the left door into L1, the right door, the door back into the Starflight Express) now goes the way that works. It goes into the room off the garden, round to its door at the far end (the shortcut, which opens from inside), out, and on to what you picked. It says so as it starts. Before, it said there was no way there, or headed straight at it.
- A battle on the way no longer cancels the rest of a walk through a building or room; it carries on afterwards.
- When a walk goes through a building and out by its other door, it walks round to that door instead of heading straight for it if the map called it out of reach.
- In the room off the garden: its door is called "door out to the front, by the Starflight: the shortcut, it opens from this side", and its exit is "way back out to the walled garden".
- From the garden, the doors at the front now say "through the room off the walled garden" instead of "no way there from here".
- The right door's name now changes once it's open: "right door, the shortcut, open now: into the room off the walled garden, and through it to the garden".
- In the room off the garden, its far door is called "door out to the front, the right door of the two: the shortcut back towards the Starflight, it opens from this side".
- The outside walkthrough's garden step now says how the room and the right door connect.
- Fixed: from the garden, treasure chest 2 (behind the building with the two doors) was said to be "through the room off the walled garden". It isn't reachable that way either, and its note is back.

Getting onto a ladder from its foot
- Fixed: auto walk couldn't get onto the long vine from the walled garden. Standing right at the vine's foot, it pushed sideways along the slanting wall the vine hangs on, and then lined up from beside it. Now it works out which way that wall lies and walks into it. If that doesn't take, it lines up a step out from the wall, never beside the ladder, and walks straight in.

Realm of the Mighty: the walkthrough uses the list's names
- Each step of the Realm of the Mighty walkthrough now says which list to open (Exits, Doors, Items, or the people list for bosses) and the name of the exit or door as the list reads it. For example: "in Exits, way into L6, Interior 7, at the top, by the long vine".
- Exits and doors between the Realm's own floors now say which floor they lead to, as the game's place names do: "exit to L5", "exit to B2, Interior 1-B", "exit outside". Before, they all said "exit to Realm of the Mighty".
- The ways in outside, and L1's ways down, now carry the floor too: "way into L2, Interior 2, up on the ledge above the doors", "way into L6, Interior 7, at the top, by the long vine", "way down to B2, Interior 1-B".
- In the walled garden the walkthrough starts with the garden's own step.
- Fixed: the name for the room off the garden's far door wasn't being used ("door out to the front, the right door of the two ...").
- The walkthrough now gives each exit, door or item it names its number in that list from where you stand, for example "way into L6, Interior 7, at the top, by the long vine (Exits, 4 of 8)". The lists go nearest first, so the numbers are worked out fresh each time you hear a step. Where it says "the one to L5", every exit that goes there gets its number.

Realm of the Mighty, L6 (Interior 7)
- The exits have names instead of "exit outside 1, 2 and 3": "exit outside, south, to the red vine and its blue chest", "exit outside, north east, upstairs: the way on, to the blue stairs and Hootingham-Gore", and "exit back out to the top of the long vine, east".
- The L6 walkthrough names those exits with their numbers in the list, like the other floors.
- Getting onto a ladder: auto walk now walks round to the spot square in front of the ladder, on the side away from the wall or frame it's fixed to, and then walks straight into it. Before, it pushed at the ladder from whatever side you came up on. In the Realm of the Mighty's Exterior 2, the ladder up to the chest stands in a frame open on one side only, so it never got on.

Realm of the Mighty, Exterior 2 (the outside off L6)
- The ways back into L6 have names: "way back into L6, at the foot of the ladder: the way on, back in at the bottom" and "way back into L6, upstairs, north east". Before, they wrongly used the names of the ways in from the main outside.
- Fixed: from the top of a ladder, an exit at its foot said "no way there from here" instead of "by ladders", so auto walk wouldn't go down the ladder to it. The check took the floor at an exit's door to be at the bottom of its box, which sits a step and a half lower.

Realm of the Mighty: Disc 1, and numbers for exits that share a name
- Disc 1 (L8, where Hootingham-Gore was) has its own walkthrough step: the side trip through "exit to Disc 5" for a chest with a rusty sword, and the way on, "exit to Disc 2", each with its number in the Exits list.
- Where several exits share a name and the list numbers them ("exit to Disc 2 1", "exit to Disc 2 2"), the walkthrough now gives every one of them its place in the list.

Steep slopes, and doors at the end of a narrow way
- Fixed: a slope steeper than a step every half pace (the Realm of the Mighty's Exterior 3, the sloping roof down to a chest) counted as a drop, so the chest at its foot said "no way there from here" and auto walk stopped on the ridge. A slope that runs on smoothly between two spots now counts as walkable; a ledge still doesn't.
- Fixed: a door at the end of a narrow way (Exterior 3's door back into Disc 5) came out as unreachable. Keeping out of doorways is now only done on the Realm of the Mighty's main outside, where it's needed. Exterior 3's door is now called "door back into Disc 5, at the top of the roof".
- Fixed: walking to a ladder, auto walk could say "Arrived at the ladder" from a step and a half away and stop (Disc 3's short ladder up to a chest). It now walks the last bit straight onto the spot in front of the ladder, then into it and up.

Realm of the Mighty: the summit
- The outside of the palace at the summit has names: "middle door, into the palace at the summit: the way on"; "door high up, to the palace's top floor, where Corvus is (you get there from inside)"; "way into the palace, up on the west side" and "up on the east side", which you reach from inside; and "exit back down to Disc 7".
- The walkthrough for the summit outside and the palace says which door to take, with its number. The floors between the discs and the palace are named by where they lead ("exit to Disc 7", "door to the palace at the summit").
- After the first battle with Corvus, the walkthrough on the palace's top floor says what's next: leave by "door to the outside of the palace at the summit" (with its number), watch the short scene, then go north to the sphere and examine it, to Barbarus and Corvus again.

Realm of the Mighty: after Corvus at the top of the palace
- The way on, tried in the game: from the palace's top floor, out by its door onto the ledge by the top door; back in by "way into the palace, up on the west side" (or east), which comes in on the ground floor; out by the middle door. A short scene then takes you to the stairs of light, with the dark sphere at the top.
- At the stairs of light, "Corvus, the boss" in People is the dark sphere. The stairs aren't in the map, so auto walk walks straight up them to it. Heal, then press A at the sphere.
- The walkthrough for the palace's top floor and the stairs of light says all this with the names and numbers. The two ways in up on the palace's sides now say they're "on the ledge by the top door", where you come out from the top floor.

Auto walk starting halfway up a ladder
- Fixed: starting auto walk while you were partway up a ladder, to something level with its top or bottom, made it walk instead of climb. Halfway up the Realm of the Mighty's long vine, the walk to "way into L6, Interior 7" swung you up and down the vine and then said it was stuck. Now it finishes the climb to that end first, then walks on.
- The floor at an exit's door is now found from the map. An exit's box can start below that floor or a little above it (the way into L6 at the top of the long vine), and guessing it threw out the ladder checks.
- "A monster is in the way on the ladder" now only counts a monster at the height of the end you're climbing to. The genies fly past the long vine at all heights.

Realm of the Mighty: getting back to the dark sphere
- The room up the ladder from Disc 5 is a dead end under the stairs of light. The walkthrough there now says so and gives the way round: back down to Disc 5, then Disc 1, Disc 2, Disc 3, and Disc 3's ladder down to the stairs of light.
- Exits to the stairs of light are now called "exit to the stairs of light" instead of "exit to Realm of the Mighty -".
- After Corvus at the top of the palace, the walkthrough on Disc 1, 2, 3 and 5 starts with the way back to the dark sphere.
- Fixed: at the summit, "exit back down to Disc 7" said there was no way there. Its floor is sunk below the steps in front of it, but you walk straight down into it, as tried in the game. It's now counted as reachable, and auto walk takes you there.
- Leaving the palace by its middle door a second time doesn't take you to the stairs of light again; that scene only happens once. The way back to them is down through the discs (Disc 7, Disc 6, Disc 4, then Disc 4's way to the stairs of light), or Disc 1, 2, 3 from below.
- Fixed: from the walled garden, "way into L6, Interior 7, at the top, by the long vine" said "no way there from here" again. A ledge over that door, inside its box, was taken for the floor you stand on. Now the floor at or just under the bottom of an exit's box comes first. It says "by ladders" again, and auto walk climbs the long vine to it.
- At the stairs of light, coming in by the door from Disc 3 or Disc 4: auto walk to "Corvus, the boss" now walks you to the foot of the stairs of light in the middle first, then straight up them to the dark sphere. Before, heading straight for the sphere from the side walked you back into the door to Disc 3, round and round.
- In the Realm of the Mighty, auto walk no longer sends you "through" a disc to get across a floor that's open.

Healing
- "But nothing happens." after Heal All (or a healing spell or herb outside battle) now says why: "Lebon is dead. Heal All does not bring anyone back." when someone is dead (and if the one who heals is dead, no one is left to cast), or "Everyone's HP is full." when there is nothing to heal. Before, the two sounded the same.


CHANGES IN 0.59
---------------

The PC version
- The mod works with the PC version's v36.5 (6 December), the newest. Before, updating the PC version past v32 stopped with "The new version did not build" and you stayed on the old one: the mod's part of the game's code no longer fitted. The installer now has the mod's part for v36.5, keeps the one for older versions, and uses whichever fits your copy, saying which. If you updated the PC version and it did not build, close the game once the mod has updated to 0.59 and run Install DQ9 Access.bat: it builds the new version with the mod.
- The installer keeps what it shows in install-log.txt in the DQ9 access folder.


CHANGES IN 0.60
---------------

Once the mod has updated itself to 0.60, close the game and run Install DQ9 Access.bat once (the
mod reminds you): part of this is in the game's own code. The menu and boxes below need the PC
version's v36.5, the newest; the rest works with any.

The PC version's own menu and boxes
- The PC version's menu over the game (Escape, the Guide button, or Select and Start together)
  is read: where you are ("Menu", "Graphics"), the chosen row, its value or "ticked", "submenu",
  and "3 of 12". Moving, going into a submenu and back, and changing a value are read out, and
  closing it says "Back to the game."
- Its message boxes are read when they appear: the title, the words and the chosen button ("Close,
  button, 2 of 2"), then each button as you move left and right, and a check box with up. Boxes
  whose words change (downloading, waiting for friends) read the new words every few seconds.
  This includes Help, Check for updates, whose box said nothing before.
- Its lists (files, controls) read the title and the chosen row, with its value and "1 of 10".
- Typing (a name, a code, a chat message) reads what it is for and what is there already, each
  letter as you type or delete it, and the keys of the on-screen keyboard as you move over them.
- What the game's part of the mod says is written down in dq9-access-game-speech.txt, in the DQ9
  access folder, to look at if something is not read.

Playing together
- Joining a friend is read all the way through: your name, the code, connecting, and waiting.
- New chat messages from your friends are read ("Name says: ..."), and so are the chat box's
  notes.
- Visiting a friend's world (as their guest): the mod followed their hero, not yours, so
  everything was "a long way off" and auto walk did not move you. It now follows yours.
- A new list, Players, first among the lists, with the others playing with you (their heroes, by
  name): where they are when they are here, and which place they are in when they are not. It is
  only there when someone is playing with you; their companions stay in People.
- Following another player: pick them in the Players list, then the left trigger and the right
  bumper together (Shift+J on the keyboard). Auto walk keeps after them, a few steps behind,
  and through the doors and exits they take ("After Gordan, through the exit to Stornway").
  Battles, talking and menus pause it, and it carries on after them by itself (the buttons you
  press in them do not stop it). Walking off yourself with the D-pad or the stick, or the same
  buttons again, stops it.
- Auto walk: every press reaches the game late when playing together (up to a third of a second,
  more the further apart you are), so auto walk turned and stopped late, overshot, and missed
  doors. It now measures the wait on its first steps, steers by where you will be when its
  presses arrive, and waits that much longer at doors. Playing on your own is as before.
- The game's menus move late too, so the mod says where the cursor is going as you press up,
  down, left or right, instead of waiting for the game. It learns each menu's moves from your
  first press in it (that one is read when the game catches up), and only guesses when there is
  a delay; if the game ends up somewhere else, that is read instead.

Attributes and Whole Party, line by line (thank you, bladestorm360)
- Opening someone's Attributes, or Whole Party, says its heading. Press I to go through it a line
  at a time: up and down move one line, left and right jump to the first and last, and I again
  closes it. Y still changes to the next person, and the review starts again from their first
  line. (It used to read the whole page out at once.)

Fixes from others (thank you, Lethal-Lawnmower)
- Misc., Quick Save: moving between Yes and No is read (it said only the first answer).
- The title screen: after "Quick save log found", the Load quick save data / Cancel choice is read.
- Lethal-Lawnmower also found Misc. jumping on to Mod settings with one press (fixed the same way
  in 0.58), and were first to make the PC version's own menu talk.


CHANGES IN 0.61
---------------

Once the mod has updated itself to 0.61, close the game and run Install DQ9 Access.bat once (the
mod reminds you): part of the Krak Pot reading is in the game's own code.

All of these are from bladestorm360. Thank you!

Finding your way (the new navigation)
- Directions (D), the route (P), the beacon and auto walk (J) all share one new route finder. It
  knows more of every place: the floors and walls, doors, ladders and vines, and what the story
  has opened, and it plans from where you are each time. It carries on to what you picked through
  a door or a change of map, and after a battle.
- Treasure map grottos: their floors, stairs and chests are found and walked to.
- At sea, the coasts are named, and the different landings on the same land are told apart.
- The Realm of the Mighty: its separate landings, the timed lights, the treasure outside and the
  way to the final arena.
- Playing together: the Players list and following another player (LT + RB, or Shift+J) now use
  the new route finder. The buttons you press in battles, talks and menus still do not stop it.

Line by line, with I
- Items: I on an item in your bag, on equipment, or on something in a shop goes through its
  details a line at a time: the description, the price, how many you hold, its base stats, and
  how it compares for each person.
- The Krak Pot: its questions are read in order, before the first choice, and I on a recipe (at
  the pot, or in Battle Records, Alchenomicon) goes through it: the name, whether you have made it,
  the description, and each ingredient with how many it needs and how many you have.
- K: the list of keys is now read a line at a time, and includes the newest keys.



CHANGES IN 0.62
---------------

Once the mod has updated itself to 0.62, close the game and run Install DQ9 Access.bat once (the
mod reminds you): the Battle Records and quest request reading is in the game's own code.

All of these are from bladestorm360. Thank you!

Battle Records
- The buttons on Stella's main Records page are read as you move, with where you are in the list.
- I on that page goes through the statistics shown, a line at a time: Up and Down move by line.
- Newly earned accolades are read when they pop up, and the artwork button is read.

Quests
- At a quest request, I goes through the quest's title and objective while Accept and Decline are
  on screen.

Getting around
- The Starflight Express: auto walk (J) takes you to a landing it knows is safe.
- Stornway's Academy: the chapel priest can now be reached.

Menus
- Misc., Quick Save: Yes and No are read as you move between them.


CHANGES IN 0.63
---------------

The mod updates itself; there is no need to run Install DQ9 Access this time.

Treasure maps
- The Treasure Maps list (Ctrl+Page Up / Page Down) now works. Once you have picked "Go
  treasure-hunting!" for a map (menu, Items, Treasure Maps), it has the map's spot: when you are
  out in the area the spot is in, it is "Treasure map spot" with the map's name, and auto walk (J)
  takes you there; then press A to uncover the grotto. Anywhere else it says which area to go to,
  such as "in Western Stornway Region".
- The Treasure Maps screen reads its choices properly: "Go treasure-hunting!" and "Discard" (it
  read parts of other messages before, such as the one asking whether to discard the map).

Getting around
- Grottos: auto walk follows each floor's real walls, and no longer gets stuck on them (from
  bladestorm360, thank you).
- After a battle that stopped auto walk, the first list key (Page Up or Page Down, or LT with the
  D-pad) goes back to what you were walking to, so J carries on there. In a grotto J now carries
  on after a battle too.
- The Starflight Express landings work: the list of landing sites is now part of the mod.
- In a grotto, each floor is named as you arrive ("Grotto, floor 2"), and the ship is no longer
  in the list.
- More field areas have their names, such as Angel Falls Region and Zere Region (they said only
  a number before).
