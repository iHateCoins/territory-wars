Territory Wars | M3 • Downtown Spokane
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
Territory ownership is static. No save import, succession or combat yet.

Headless checks (Godot 4.8)
godot --headless -s spokane/check.gd
godot --headless --fixed-fps 600 -s spokane/check_living.gd

Map data © OpenStreetMap contributors, https://www.openstreetmap.org/copyright
The derived database in spokane/city.gd is provided under ODbL 1.0, https://opendatacommons.org/licenses/odbl/1-0/
