feature:
- Done button in battlefield starts combat phase rather than returning to shop
- Combat:
  - Disable "Done" button
  - units target closest opponent
  - units can move up, down, left, or right
  - units can attack within 8px radius
    - use unit stats defined in card_data.gd
  - implement unit collisions, 8px radius
  - implement pathing - move around if target obstructed
  - use appropriate sprites:
    - row 0: idle right
    - row 1: attack right
    - row 2: attack down
    - row 3: attack up
    - row 4: move right
    - row 5: move down
    - row 6: move up
    - row 7: death right
  - flip sprites horizontally for attack/move/death/idle left

- combat phase ends when 1 side 0 units remaining - display battle summary modal:
  - display either victory/ defeat
  - display units remaining/ enemy units remaining
  - "return to shop" button at bottom


feature:
- battlegrid cells have elevation: 
  - 0 (default), 1, 2
  - each cell must be within 1 elevation of its neighbours
  - render grass tiles 8px higher or 16px higher, depending on elevation

feature:
- unit stats panel to the left of screen
  - visible when hovering over a unit
  - does not zoom
  - 80px x 200 px
  - shows sprite + stats
  - shows cell elevation
- can select units with left click
  - selected unit shows stats panel
  - de-select unit when dragging any unit and hide stats panel
  - de-select unit by clicking anywhere else

feature:
- can multi-select units by click-dragging outside unit
- show selection area box while click-dragging
- show units panel with no stats:
  - "(X) units selected"
    - "clubman"
    - "clubman"
    - "bowman"
    - etc.
- can click-drag multi-selected units:
  - can move back to hand (re-create multiple cards)
  - can move to different area of map (preserve relative positions)