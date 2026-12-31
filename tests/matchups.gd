extends Node

# Unit matchups for balance: for every pair of units (gunpowder ones aside, their stats are
# placeholders), an army of each worth BUDGET gold at shop prices fights the other on a flat
# field, the first as the player (in BattleSim's formation, facing the enemies), the second as
# enemies (deployed by BattleGrid.spawn_enemies). Prints one CSV line per fight:
#   player,enemy,n_player,n_enemy,result,player_hp_left_share,enemy_hp_left_share,seconds
# Run: Godot --headless --path . res://tests/matchups.tscn [-- --budget=60]
# Never touches the player's save.

const GRID_SCENE := preload("res://battlegrid.tscn")
const BattleSim := preload("res://tests/battle_sim.gd")
const MAX_T := 120.0
var BUDGET := 60

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--budget="):
			BUDGET = int(arg.get_slice("=", 1))
	GameState.save_path = "user://_matchups_save.json"
	GameState.upgrades.clear()
	GameState.policies.clear()
	GameState.tiles.clear()
	GameState.town_elevation.clear()
	GameState.town_water.clear()
	GameState.town_trees.clear()
	var explored := []
	for x in range(22, 29):
		for y in range(22, 29):
			explored.append({"x": x, "y": y})
	GameState.explored.assign(explored)
	var ids: Array[String] = []
	for id: String in CardData.UNITS:
		if not CardData.unit_types(id).has("gunpowder"):
			ids.append(id)
	print("player,enemy,n_player,n_enemy,result,player_hp_left,enemy_hp_left,seconds")
	for a in ids:
		for b in ids:
			_fight(a, b)
			await get_tree().process_frame
	get_tree().quit()

func _count(id: String) -> int:
	return maxi(1, floori(float(BUDGET) / maxi(1, int(CardData.UNITS[id].get("storeCost", 1)))))

func _fight(a: String, b: String) -> void:
	var holder := Node2D.new()
	holder.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(holder)
	var grid: BattleGrid = GRID_SCENE.instantiate()
	holder.add_child(grid)
	grid.set_map(GameState.town_elevation, GameState.town_water, GameState.town_trees, GameState.tiles, GameState.explored)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(a + b)
	grid.spawn_enemies({b: _count(b)}, rng)
	var player_ids := []
	for i in _count(a):
		player_ids.append(a)
	var cells := BattleSim.formation(grid, player_ids, BattleSim.anchors(grid)[0], false)
	for c in cells:
		if c != BattleGrid.NO_CELL:
			grid.place_unit(c, a)
	var p_max := _hp(grid.units.values())
	var e_max := _hp(grid.enemies.values())
	var battle := Battle.new()
	holder.add_child(battle)
	battle.start(grid, grid.units.values(), grid.enemies.values())
	var t := 0.0
	while not battle.get("_done") and t < MAX_T:
		battle.call("_tick", Battle.TICK)
		t += Battle.TICK
	var p_left := battle.survivors(false)
	var e_left := battle.survivors(true)
	var result := "draw"
	if p_left.size() > 0 and e_left.is_empty():
		result = "win"
	elif e_left.size() > 0 and p_left.is_empty():
		result = "loss"
	elif not battle.get("_done"):
		result = "timeout"
	print("%s,%s,%d,%d,%s,%.2f,%.2f,%.1f" % [a, b, _count(a), _count(b), result,
		_hp(p_left) / maxf(1.0, p_max), _hp(e_left) / maxf(1.0, e_max), t])
	holder.queue_free()

static func _hp(units: Array) -> float:
	var s := 0.0
	for u: Unit in units:
		s += maxf(0.0, u.hp)
	return s
