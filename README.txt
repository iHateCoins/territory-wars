Territory Wars | M5.1 • Downtown Spokane
Open project.godot in Godot 4 and press F5.

M5.1 • Motion and street HUD
F1 toggles the controls guide. The lower-left north-up minimap zooms
out when driving. White marks your heading, red marks combatants and
the gold ring tracks a contested or threatened block. Health and crew
are upper left, rank and territory upper right. F3 shows diagnostics.

Player, crew and rival rounds travel at 46 m/s initially. They slow
down in flight and expire after 1.55 s. Aim ahead of moving targets.
Moving vehicles and buildings provide cover. Only active opponents
take bullet damage. The firing controls are unchanged.

Vehicles transfer momentum and rotate on offset impacts. Traffic tries
to rejoin its route after a slide. Normal traffic still uses scripted
routes. Impacts above 2.8 m/s knock people down. Civilians and allies
recover. Active rivals can die when struck by a player-driven vehicle.
The player takes damage and returns home on defeat. Six linked body
parts simulate falls. Temporary bodies and vehicle motion are not saved.

M2.1 visual pass on M5
Directional sun and cool ambient light, building cutaways, storefronts,
roof equipment, curbs, lamps, bins and crossing marks are visual details.
The cutaway reveals the player through nearby architecture. Walls still
block shots and movement. F3 shows runtime stats. Check the starting
street, then head east to the first crossing and north along the wall.
Test all zoom levels, including while driving, and check shadow quality.

First steps
At block 17 press F to meet Moe Vale, then F again for a follow-up.
Press E for the nearby red car. W drives forward, S slows and reverses,
A/D steer and Space brakes. Stop and press E to step out.

On foot, WASD walks and Shift runs. E enters a nearby parked vehicle.
F talks to the nearest person. Teal caps identify Foundry, orange Signal
and purple Violet Club. Member introductions persist between sessions.
M pauses street motion and toggles the territory map. Yellow marks you.
Scroll to zoom. F3 shows runtime stats. R returns you home and
restores the car you are currently driving to its original parking space.

Scope
28 moving cars follow local loops, with 28 more parked along curbs.
112 civilians walk between stops and 56 crew members occupy their blocks.
Routes are approximate, with no turn restrictions or traffic lights.
Pedestrians have collision but route followers can clip scenery. Vehicles
collide with buildings and cars. Heights and materials are invented.
Street campaign
G recruits a nearby friendly member on foot (up to two). They follow,
ride with you and fire automatically. M shows gold borders along your territory.
From spawn head east along 1st through block 16 to the north side of
the street in #15. Stand near the sidewalk, then press B to contest it.

Aim with the mouse independently of WASD. Left-click to shoot or hold
for repeated fire. Shots travel over time and hit the first active
rival in the line of fire. Outside a fight you can practice aiming
without hurting anyone.
Walls and cars block shots. Colored bars mark fighters. Dots at
the screen edge point toward distant participants. Sprint is disabled
at 30 HP or less. Health recovers between fights. In a car Space brakes.
Clear the defenders and stay on foot inside the block for 4 seconds.
Each conflict lasts up to 65 seconds. Going down returns you home.
R is disabled during combat. M pauses the simulation.

A victory adds 10 respect. If possible one companion stays as a guard.
After 40 seconds neighboring survivors may counterattack. Defeat them
or lose the block. You can recruit the guard again. While a response
is pending you cannot start another fight. No hostile neighbors means
no defense is required.

Autosaves in user://spokane_m4.json record ownership, casualties,
respect, companions, patrol assignments and pending defenses. Restarting
returns you home. Position, health, vehicles and exact battle timing
are temporary. M4 saves upgrade in place. Back up the old save before
running M5 if you plan to switch back to M4.
Rival reinforcements can cross scenery to reach their patrol loop.

Organization and independence
H pauses play and opens your roster. Esc resumes. Pick a faction from
the dropdown and a person to inspect their post, rank, friend, trust
and history. The right column records succession, defections and deaths.
Player ranks use respect. Soldier at 10, Lieutenant at 20, Captain at 30.
NPC vacancies go first by rank, then a weighted combination of leadership,
loyalty, ambition and victories. An ambitious member passed over after a
boss dies can split off with a block and a friend. Up to three NPC gangs
can form. These transitions are triggered by campaign events.

F introduces you to a member. G enlists them. Each adds one trust the
first time. A shared victory also adds one. At two trust they will follow.
At 20 respect with two followers, finish any pending defense, then stand
on the Foundry block you want on foot. Press H. Review the two names
(current crew have priority), enter your name and confirm the split.
The split autosaves. You become boss of a gold gang and take just that
one block. Foundry becomes hostile. The first time your new group takes
another block, one local civilian there joins the roster. This can happen
once per captured block. The roster, rank changes, loyalties, casualties,
stories and new factions persist.

Headless checks (Godot 4.8)
godot --headless -s spokane/check.gd
godot --headless --fixed-fps 600 -s spokane/check_living.gd

godot --headless -s spokane/check_war.gd
godot --headless -s spokane/check_aim.gd
godot --headless -s spokane/check_org.gd
godot --headless -s spokane/check_visual.gd
godot --headless --fixed-fps 60 -s spokane/check_impact.gd

Map data © OpenStreetMap contributors, https://www.openstreetmap.org/copyright
The derived database in spokane/city.gd is provided under ODbL 1.0, https://opendatacommons.org/licenses/odbl/1-0/
