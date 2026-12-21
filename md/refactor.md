refactor:
- remove ATTACK_RADIUS and COLLISION_RADIUS
- units occupy exactly one cell
- movement follows battlegrid exactly
- if a unit is entering a cell, other units wait
- unit can enter an occupied cell as soon as occupant begins to leave