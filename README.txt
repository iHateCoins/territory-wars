Territory Wars | M4 • Downtown Spokane
Open project.godot in Godot 4 and press F5.

First steps
At block 17 press F to meet Moe Vale, then F again for a follow-up.
Press E for the nearby red car. W drives forward, S slows and reverses,
A/D steer and Space brakes. Stop and press E to step out.

On foot, WASD walks and Shift runs. E enters a nearby parked vehicle.
F talks to the nearest person. Teal caps identify Foundry, orange Signal
and purple Violet Club. NPCs remember a conversation until you quit.
M pauses street motion and toggles the territory map. Yellow marks you.
Scroll to zoom. F3 shows runtime stats. R returns you to block 17 and
restores the car you are currently driving to its original parking space.

Scope
28 moving cars follow local loops, with 28 more parked along curbs.
112 civilians walk between stops and 56 crew members occupy their blocks.
Routes are approximate, with no turn restrictions or traffic lights.
Pedestrians have no physical collision and can clip scenery. Vehicles
collide with buildings and cars. Heights and materials are invented.
M4 street campaign
G recruits a nearby Foundry member on foot (up to two). They follow,
ride with you and fire automatically. M shows gold borders along Foundry.
From spawn head east along 1st through block 16 to the north side of
the street in #15. Stand near the sidewalk, then press B to contest it.

Aim with the mouse independently of WASD. Left-click to shoot or hold
for repeated fire. Shots travel up to 22 m and hit the first active
rival in the line of fire. Outside a fight you can practice aiming
without hurting anyone.
Walls block shots. Cars do not. Colored bars mark fighters. Dots at
the screen edge point toward distant participants. Sprint is disabled
at 30 HP or less. Health recovers between fights. In a car Space brakes.
Clear the defenders and stay on foot inside the block for 4 seconds.
Each conflict lasts up to 65 seconds. Going down returns you to #17.
R is disabled during combat. M pauses the simulation.

A victory adds 10 respect. If possible one companion stays as a guard.
After 40 seconds neighboring survivors may counterattack. Defeat them
or lose the block. You can recruit the guard again. While a response
is pending you cannot start another fight. No hostile neighbors means
no defense is required.

Autosaves in user://spokane_m4.json record ownership, casualties,
respect, companions, patrol assignments and pending defenses. Restarting
returns you to #17. Position, health, vehicles, dialogue and exact battle
timing are temporary. No leadership succession or independent gangs yet.
Rival reinforcements can cross scenery to reach their patrol loop.

Headless checks (Godot 4.8)
godot --headless -s spokane/check.gd
godot --headless --fixed-fps 600 -s spokane/check_living.gd

godot --headless -s spokane/check_war.gd
godot --headless -s spokane/check_aim.gd

Map data © OpenStreetMap contributors, https://www.openstreetmap.org/copyright
The derived database in spokane/city.gd is provided under ODbL 1.0, https://opendatacommons.org/licenses/odbl/1-0/
