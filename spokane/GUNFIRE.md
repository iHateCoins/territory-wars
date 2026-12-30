# G8.1 gunfire

War launches the same swept projectile for a player or NPC. Gunfire reads
the firing pose and surviving shot positions. Its effects have a private
random stream, follow the combat clock and pause with the strategic map.

The shared pool supports 24 muzzle bursts, 4 shadowless lights, 96 cases
and 128 simultaneous tracer visuals. The player has a reserved burst and
light. If the tracer batch fills, personal shots have priority. All shots
continue through normal hit testing regardless of visual capacity.

The flash lasts 64 ms. Smoke fades over 0.52 s. Spent cases use a flat
visual ground plane, three damped bounces and a seven-second lifetime.
They do not collide with walls or affect navigation. Active cases can
be recycled early during heavy fire. The effects are not serialized.

After importing the project, run
`godot --headless -s tests/g8_gunfire.gd --quit-after 60`.
For live review, compare both zoom limits, fire beside a shaded facade,
and open the strategic map mid-shot. Check visibility, light spill and
frame time in a busy firefight. Headless checks cover state and pool
limits only.
