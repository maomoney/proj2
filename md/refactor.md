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
