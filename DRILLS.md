# Border drills

Open spokane/drill.tscn in Godot 4.8 and press F6. F5 launches the normal campaign.

- Press 1 to reset the attack. Walk east across the road onto block 15. Watch the inbound count as reinforcements move inside. Try hanging back, then replay and lead the push.
- Press 2 to reset on defense. Signal attacks block 16 from the same border.
- Close the roster before using either shortcut. F8 stops the scene.

The counter tracks standing attackers assigned to the assault. It excludes the player and personal crew. The drill disables campaign loading, saving and unrelated autonomous offensives. Traffic, gunfire and local responses are live.

Run the smoke test with `godot --headless --fixed-fps 60 -s spokane/check_drill.gd`.
