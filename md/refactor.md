refactor:
- remove ATTACK_RADIUS and COLLISION_RADIUS
- units occupy exactly one cell
- movement follows battlegrid exactly
- if a unit is entering a cell, other units wait
- unit can enter an occupied cell as soon as occupant begins to leave

refactor: 
- units can move through trees but at 50% reduced speed - adjust animations + pathing algorithm
- units in forest cells receive -50% damage - adjust floating damage text
- floating damage text shows total (bonus/penalty) rather than base damange

refactor:
- on entering battlefield, instead of randomly generating battlegrid, generate from existing grid.gd
- overlay 32x32 grid - each 64x64 cell becomes 4 32x32 cells
- buildings are drawn in the same positions, occupy 4 cells
- use 64x64 assets
- explorable tiles become enemy spawn area - add dotted red boxes
- unexplored cells are not drawn, not interactable
- remove map generation code from battlegrid.gd