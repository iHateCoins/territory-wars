Territory Wars | Spokane walk test
Existing Godot 4 project
Copy only the spokane folder alongside your project.godot. Open spokane/downtown.tscn and press F6. No changes to project settings are needed.
Standalone
Extract this archive into a separate folder and import project.godot. Press F5.

WASD moves. Hold Shift to run. Scroll to zoom. M toggles territory view. R returns you to Jefferson and 1st, block 17.
Teal is Foundry, orange is Signal, purple is Violet Club. Yellow marks your position.
The map shows initial ownership only. No strategic save import, pedestrians or combat yet. Heights and materials are invented. Geometry uses exterior outlines, so courtyards and some passages may be blocked.
Tested headlessly in Godot 4.8. Run godot --headless -s spokane/check.gd from the project directory for collision checks.

Map data © OpenStreetMap contributors, https://www.openstreetmap.org/copyright
The derived database in spokane/city.gd is provided under ODbL 1.0, https://opendatacommons.org/licenses/odbl/1-0/
