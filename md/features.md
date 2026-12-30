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


feature:
- hold position: prior to start of combat, can configure units to wait X seconds before moving
- add slider in unit stats panel to set hold_position_seconds - use hourglass icon: assets/icons/hourglass.png
  - can also configure via multi-select
- add hourglass icon over units where hold_position_seconds != 0
- units holding position will not move but will attack if enemy comes within range
- add white bar for countdown when combat starts

feature:
- generate random clusters of trees as part of battlegrid: assets/map/tree.png
- trees are obstacles - units cannot move through trees
  - pathing algorithm accounts for trees
- on enter battlefield - if unit occupies same cell as a tree, move to nearest empty cell

feature:
- generate rivers using assets/map/water.png
- water tiles are impassable - units cannot move through water
  - pathing algorithm accounts for water
- on enter battlefield - if unit occupies same cell as water, move to nearest non-water cell
- water only appears on elevation 0 cells
- ensure no islands - all non-water cells must be pathable

feature:
- add hills, forests, rivers in grid.gd
- similar style battlegrid.gd, separate consts in grid.gd
- same assets as battlegrid.gd for cliffs, trees, water
- shift building positions on higher elevations

feature:
- implement building yields
- gold_row displays $available/$total_yield for each resource
- total_yield = total yields of all buildings currently in town
- resources are a stockpile: each turn's yield is added to it after combat, and placing a unit, building or worker spends its resource cost (units returned to hand, workers taken out refund it)
- cannot place units or buildings if resources not available - flash red + return to hand

feature:
- define base sell values for each resource, as map of consts 
- after each combat phase, increase gold by sell value of each surplus resource x quantity remaining
  - create floating text for each resource - display show sells one at a time
- add sell summary to combat summary modal

feature:
- implement science and gold yields
- per turn yields added directly to total at end of combat phase
- increment w tween + float text, before sell animations
- add tooltips similar to other resources
- add consts for base gold yield (+10), base science yield (+10)

feature:
- add tooltip when placing buildings with yield, showing "+ (icon) $amount"
- can select buildings in town
- when selected, display building stats panel to left, similar to unit stats panel

feature:
- building yields increased by cell type:
  - mines +1 yield on hill cells
  - farms +1 yield on cells adjacent to water
- adjust tooltip and building stats panel
- can select empty cells: display yield bonuses in stats panel

feature:
- enemies loot during combat
- on enemy entering an unlooted tile:
  - subtract gold = 20% building shop value, rounded down
  - flag building as looted - display visibly
  - add float text - (icon) $amount using desc font, assets/icons/coin8.png
  - add (icon) $total_looted_amount above each unit sprite
- when enemy <= 20% units left, remaining units attempt to flee
  - set flee_threshold const
- killed enemies return looted gold
- add to battle summary: total enemies escaped + total gold lost to looting - subtract from total gold yield

feature:
- can place workers in buildings 
  - by drag + drop
  - by clicking a + button in building stats panel
- can remove workers from buildings
  - by drag + drop 
  - by clicking a - button in building stats panel
- max 3 workers per building (if yieldPerWorker defined)
- visibly indicate workers in building:
  - draw icons on top of building sprites on grid
  - use assets/icons/worker.png
  - indicate empty worker slots by tinting icon 100% black
- implement yieldPerWorker
 - adjusted visible in building stats panel
 - effects that adjust yield also adjust yieldPerWorker

 - ensure cannot remove worker if would result in negative available
 - draw worker icons 8x8, 16px higher
 

 feature:
- can remove forests - takes 2 turns + gives 12 gold
- add "(Axe icon) Chop" button to stats panel for forests
  - use assets/icons/axe.png
- when clicked:
  - draw "(axe icon) + (turns remaining)" on map cell
  - update on subsequent turn when entering town
  - increment gold, remove forest when entering town 2 turns later

feature:
- add HP to gold row - use assets/icons/hp16.png
  - place left of gold 
- HP starts at 21
- on losing combat, lose HP = # enemies remaining, capped at 7
  - display visibly in combat summary
- when HP reaches 0, game ends
  - create game over screen:
    - summarize run stats
    - exit button to main menu

feature:
- vertical progress bar to the right side - visible in all scenes
- show rocket icon - assets/icon/rocket.png
- launch progress starts at 0/21
- display launch progress yield by number of launch_sites in town
- increment launch progress at end of combat
  - create float_text
- if launch progress reaches 21, game ends in victory:
  - go to run summary screen, display "Victory"
  - re-use game_over.gd

feature:
- implement func get_enemies 
- after turn 5, gradually introduce new unit types
- consts for "first appears at" for each unit type
- enemies are of 2 unique types per turn