extends Node

# Autoplay: plays a whole run, from the main menu's New Game to the game over screen, through
# the real scenes (shop, town, battlefield), driving them by calling their own handlers the way
# the UI does. Each turn it shops for resource output, buys only the units a simulated next
# battle says it needs not to lose (see BattleSim), builds, chops forests, stands its army in
# the formation that fares best in simulation, and fights; it logs a line per turn, and quits
# with an exit code:
#   0  the run finished (victory or game over)
#   1  stuck: a scene or a battle went on for longer than its timeout
#   2  the turn limit (--max-turns) was reached first
#
# Run it with tests/autoplay.sh, or by hand (at a fixed frame rate so it's deterministic for a
# seed; headless it runs as fast as the machine allows):
#   Godot --headless --fixed-fps 60 --path . res://tests/autoplay.tscn -- --seed=1 --max-turns=150
# Without --headless it plays in a window to watch, at normal speed (HEADED_*), and leaves the
# game over screen up for END_LINGER before quitting. --speed=N overrides the time scale.
#
# It never touches the player's save: GameState.save_path is redirected to SAVE_PATH below
# (SAVE_PATH_NAMED with --save=name, so runs can go side by side) before any scene loads, and
# that file is deleted when the run starts and ends. --stats logs a line per battle (army,
# enemies, routs, ...) and the run's techs, upgrades and policies at its end, for balance sweeps.

const SAVE_PATH := "user://autoplay_save.json"
const SAVE_PATH_NAMED := "user://autoplay_save_%s.json"
const MENU_SCENE := "res://main.tscn"
const DEFAULT_SEED := 1
const DEFAULT_MAX_TURNS := 150
# Time runs this much faster than real time (tweens, timers, animations), and battles at
# BATTLE_SPEED on top (Battle steps at most MAX_TICKS per frame, so more is wasted).
const TIME_SCALE := 8.0
const BATTLE_SPEED := 2.0
const HEADED_TIME_SCALE := 1.0
const HEADED_BATTLE_SPEED := 1.0
# Headed: seconds (game time) between the bot's moves, so they can be followed, and the game
# over screen stays up before quitting.
const HEADED_STEP := 0.4
const END_LINGER := 5.0
# Seconds (game time) a scene may take to settle or a battle to end before the run is stuck.
const SCENE_TIMEOUT := 120.0
const BATTLE_TIMEOUT := 1200.0
const BattleSim := preload("res://tests/battle_sim.gd")
# Strategy (see the Shop section): at most this many shop refreshes a turn, each only with
# REFRESH_RESERVE gold to spare after paying for it; at most MAX_ARMY_SIMS simulated battles
# a shop visit deciding the army, buying at most MAX_UNITS_BOUGHT units at once. A building or
# worker is only worth buying for at least MIN_VALUE_PER_GOLD gold worth a turn per gold it
# costs; a Launch Site counts as LAUNCH_VALUE a turn.
const MAX_REFRESHES := 3
const REFRESH_RESERVE := 10
const MAX_ARMY_SIMS := 12
const MAX_UNITS_BOUGHT := 6
# A unit fights every battle after it's bought: its cost counts this much against one battle's.
const UNIT_SPEND_WEIGHT := 0.5
const MIN_VALUE_PER_GOLD := 0.05
const LAUNCH_VALUE := 50.0
# A building that only helps in combat (a unitBonus, siteBonus, fleeingKillReward or
# wall, slowZone, tower or rout rewards, and no yield) counts as this much gold a turn, so
# the bot builds some.
const COMBAT_BUILDING_VALUE := 3.0
const COMBAT_FIELDS := ["unitBonus", "siteBonus", "fleeingKillReward", "lootProof", "wall",
	"slowZone", "tower", "routReward", "routedKillReward"]

var _seed := DEFAULT_SEED
var _max_turns := DEFAULT_MAX_TURNS
var _started_msec := 0
var _headed := DisplayServer.get_name() != "headless"
var _step := 0.0  # extra pause after each move (see HEADED_STEP)
var _verbose := false  # --verbose: log the bot's decisions too
# --start=id: the opening (a GameState.START_PACKAGES key); by default they take turns by seed.
var _start := ""
var _save_name := ""  # --save=name (see SAVE_PATH_NAMED)
var _stats := false   # --stats

func _ready() -> void:
	var time_scale := HEADED_TIME_SCALE if _headed else TIME_SCALE
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			_seed = int(arg.get_slice("=", 1))
		elif arg.begins_with("--max-turns="):
			_max_turns = int(arg.get_slice("=", 1))
		elif arg == "--verbose":
			_verbose = true
		elif arg.begins_with("--start="):
			_start = arg.get_slice("=", 1)
		elif arg.begins_with("--speed="):
			time_scale = maxf(0.1, float(arg.get_slice("=", 1)))
		elif arg.begins_with("--save="):
			_save_name = arg.get_slice("=", 1).validate_filename()
		elif arg == "--stats":
			_stats = true
	GameState.save_path = SAVE_PATH_NAMED % _save_name if _save_name != "" else SAVE_PATH
	GameState.delete_save()
	Engine.time_scale = time_scale
	GameState.battle_speed = HEADED_BATTLE_SPEED if _headed else BATTLE_SPEED
	_step = HEADED_STEP if _headed else 0.0
	_started_msec = Time.get_ticks_msec()
	_run.call_deferred()

func _run() -> void:
	# This node stays a child of the root for the whole run; the game's scenes come and go
	# beside it as the current scene (a scene change frees only that).
	var menu: Node = (load(MENU_SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(menu)
	get_tree().current_scene = menu
	await get_tree().process_frame
	var starts := GameState.START_PACKAGES.keys()
	if not starts.has(_start):
		_start = starts[posmod(_seed - 1, starts.size())]
	_log("seed %d, start %s, max turns %d, %s at %.1fx" % [_seed, _start, _max_turns,
		"headed" if _headed else "headless", Engine.time_scale])
	seed(_seed)  # the map and the run seed (shop rolls, enemy armies) follow from it
	menu.call("_start_new_game", _start)
	while true:
		var scene := await _next_scene()
		match scene.scene_file_path:
			"res://shop.tscn":
				if GameState.turn > _max_turns:
					_log_run_stats()
					_finish(2, "turn limit reached")
					return
				await _play_shop(scene)
			"res://town.tscn":
				if GameState.turn > _max_turns:
					_log_run_stats()
					_finish(2, "turn limit reached")
					return
				await _play_town(scene)
			"res://battlefield.tscn":
				await _play_battle(scene)
			"res://game_over.tscn":
				_log_run_stats()
				var stats := GameState.run_stats
				if _headed:
					await _pause(END_LINGER)
				_finish(0, "%s on turn %d: %d won, %d lost, %d drawn, %d enemies defeated" % [
					"Victory" if GameState.run_won else "Game over", GameState.turn,
					stats.get("wins", 0), stats.get("losses", 0), stats.get("draws", 0),
					stats.get("enemies_defeated", 0)])
				return
			_:
				pass  # still on the menu (generating the map)

var _last_scene: Node = null

# The current scene once it's a new one and has had a moment to set up (decks dealt, etc.).
func _next_scene() -> Node:
	var waited := 0.0
	while true:
		await get_tree().process_frame
		waited += get_process_delta_time()
		var scene := get_tree().current_scene
		if scene != null and scene != _last_scene and scene.is_node_ready():
			_last_scene = scene
			await _pause(0.5)
			return scene
		if waited > SCENE_TIMEOUT:
			_finish(1, "stuck: no new scene after %s" % _scene_name(_last_scene))
			await get_tree().create_timer(3600.0).timeout  # quitting
	return null

# --- Shop ---
#
# Economy first: the army only gets what the next battle needs not to be lost. Each shop visit
# it simulates the next battle (see BattleSim) with the units it has, then with the cheapest
# additions from the shop's unit cards, and buys the cheapest that doesn't lose (no HP lost);
# all the rest goes into resource output: techs, then the buildings and workers that add the
# most yield (in gold worth) per gold. It refreshes while that leaves gold
# unspent or the army short.

func _play_shop(shop: Node) -> void:
	await _until(func() -> bool: return shop.get("_hand")._deal_queue.is_empty(), "shop deal")
	_pick_policy(shop)
	var refreshes := 0
	var safe := false
	# Each deal: the army first (while it's short; the best set there is if none wins), then
	# the economy; then a refresh, while one is affordable.
	while true:
		if not safe:
			safe = await _buy_army(shop)
		while _buy_economy(shop):
			await _pause(0.1 + _step)
		if refreshes >= MAX_REFRESHES or not _can_refresh(shop):
			break
		refreshes += 1
		shop.call("_on_refresh_pressed")
		await _pause(0.3 + _step)
	await _pause(_step)
	shop.call("_on_done_button_pressed")

# Whether a refresh is free, or leaves REFRESH_RESERVE gold after paying for it.
static func _can_refresh(shop: Node) -> bool:
	return int(shop.get("free_refreshes")) > 0 \
		or int(shop.get("gold")) >= int(shop.get("refresh_cost")) + REFRESH_RESERVE

# Buys the cheapest set of the shop's units (none, if the army will do) the next battle
# simulates as won with; if there's none, the set costing least in all (UNIT_SPEND_WEIGHT of
# what it costs, plus what the battle costs, see BattleSim.cost). True if the army now wins.
func _buy_army(shop: Node) -> bool:
	var gold: int = shop.get("gold")
	var hand: Array[String] = shop.get("_hand").all_cards()
	var army: Array = []
	for u: Dictionary in GameState.battle_units:
		army.append(u["card_id"])
	for id in hand:
		if CardData.get_type(id) == "Unit":
			army.append(id)
	var offers: Array[Node2D] = []
	for card: Node2D in shop.get("cards"):
		if CardData.get_type(card.card_id) == "Unit":
			offers.append(card)
	var best_combo: Array = []
	var best_total := INF
	var sims := 0
	for combo: Array in _unit_combos(offers, gold, army):
		if sims >= MAX_ARMY_SIMS:
			break
		var ids := army.duplicate()
		var spend := 0
		for card: Node2D in combo:
			ids.append(card.card_id)
			spend += _cost(card.card_id)
		var result := _simulate_formation(ids)
		sims += 1
		await get_tree().process_frame  # keep a window responsive between simulations
		if _safe(result):
			best_combo = combo
			best_total = -1.0
			break
		var total: float = UNIT_SPEND_WEIGHT * spend + result["cost"]
		if total < best_total:
			best_combo = combo
			best_total = total
	_debug("army %s; offers %s; %d sims; %s" % [army, offers.map(func(c: Node2D) -> String: return "%s x%d" % [c.card_id, c.stack_count]),
		sims, "safe with %s" % [best_combo.map(func(c: Node2D) -> String: return c.card_id)] if best_total < 0.0 else "no safe set (best total %.0f)" % best_total])
	for card: Node2D in best_combo:
		shop.call("_on_card_purchased", card)
		await _pause(0.1 + _step)
	return best_total < 0.0

# Sets of the shop's unit cards (each card once per unit in its stack) the gold covers and
# whose resource costs (with army's) the stockpile pays: the cheapest first (the empty set
# first of all), but the largest one moved up to the last that MAX_ARMY_SIMS reaches, so it's tried when nothing
# cheaper wins.
func _unit_combos(offers: Array[Node2D], gold: int, army: Array) -> Array:
	var picks: Array[Node2D] = []
	for card in offers:
		for i in card.stack_count:
			picks.append(card)
	var combos: Array = [[]]
	for card in picks:
		var more: Array = []
		for combo: Array in combos:
			if combo.size() < MAX_UNITS_BOUGHT:
				more.append(combo + [card])
		combos.append_array(more)
	# One of each distinct multiset (stacks repeat), affordable, resource costs covered.
	var seen := {}
	var out: Array = []
	for combo: Array in combos:
		var ids: Array = combo.map(func(c: Node2D) -> String: return c.card_id)
		ids.sort()
		var key := ",".join(ids)
		if seen.has(key):
			continue
		seen[key] = true
		var spend := 0
		for id: String in ids:
			spend += _cost(id)
		if spend <= gold and (ids.is_empty() or _costs_fit(army + ids)):
			out.append([spend, combo])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var sets: Array = out.map(func(e: Array) -> Array: return e[1])
	if sets.size() > 2:
		var largest := 0
		for i in sets.size():
			if sets[i].size() > sets[largest].size() or (sets[i].size() == sets[largest].size() and out[i][0] > out[largest][0]):
				largest = i
		var big: Array = sets.pop_at(largest)
		sets.insert(mini(sets.size(), MAX_ARMY_SIMS - 1), big)
	return sets

# Whether a simulated battle result is one the army can stop buying at: a win (a draw keeps
# no HP but the enemies escape with their loot).
static func _safe(result: Dictionary) -> bool:
	return bool(result["victory"])

# The next battle with units ids in the default formation (facing the enemies, on good
# ground): the simulated result (see BattleSim.run).
func _simulate_formation(ids: Array) -> Dictionary:
	var grid := BattleSim.make_grid(self)
	var cells := BattleSim.formation(grid, ids, BattleSim.anchors(grid)[0], true)
	BattleSim.free_grid(grid)
	return BattleSim.run(self, BattleSim.placement(ids, cells, 0.0, 0.0))

# Buys the economy card worth most per gold, if any is worth buying: a tech (science buys
# nothing else; cheapest first), a Launch Site, or a building or worker by the yield it adds
# where it would go. True if it bought one.
func _buy_economy(shop: Node) -> bool:
	var gold: int = shop.get("gold")
	var science: int = shop.get("science")
	var hand: Array[String] = shop.get("_hand").all_cards()
	var best: Node2D = null
	var best_value := MIN_VALUE_PER_GOLD
	for card: Node2D in shop.get("cards"):
		var id: String = card.card_id
		var cost := _cost(id)
		var value := 0.0
		match CardData.get_type(id):
			"Tech":
				value = 1000.0 - cost if cost <= science else 0.0
			"Building":
				if cost <= gold:
					value = _building_value(id, hand) / maxf(1.0, cost)
			"Worker":
				if cost <= gold:
					value = _worker_value(hand) / maxf(1.0, cost)
		if value > best_value:
			best = card
			best_value = value
	if best == null:
		return false
	_debug("buy %s (%.2f/gold)" % [best.card_id, best_value])
	shop.call("_on_card_purchased", best)
	return true

# Gold worth per turn a building id adds at the best cell open to it (its yield and the bonuses
# it gives and gets), or LAUNCH_VALUE for a Launch Site; 0 if it has nowhere to go (cells left
# over after the buildings already in hand) or the stockpile can't pay its resource cost.
func _building_value(id: String, hand: Array[String]) -> float:
	var data: Dictionary = CardData.get_all().get(id, {})
	if not _lacking_with_chops(GameState.cost_of(id)).is_empty():
		return 0.0
	var cells := _open_cells(id)
	var queued := hand.filter(func(h: String) -> bool: return CardData.get_type(h) == "Building").size()
	if cells.size() <= queued:
		return 0.0
	if int(data.get("launchProgress", 0)) > 0:
		return LAUNCH_VALUE
	var best := 0.0
	if COMBAT_FIELDS.any(func(k: String) -> bool: return data.has(k)):
		best = COMBAT_BUILDING_VALUE
	for c: Vector2i in cells:
		best = maxf(best, _worth(GameState.yield_delta(id, c)))
	return best

# Gold worth per turn one more worker adds in the best free slot (not counting slots the
# workers in hand will take); 0 if there's no slot.
func _worker_value(hand: Array[String]) -> float:
	var gains: Array[float] = []
	for t: Dictionary in GameState.tiles:
		var c := Vector2i(t["x"], t["y"])
		if int(t.get("workers", 0)) >= CardData.worker_slots(t["card_id"]):
			continue
		if not GameState.workers_lacking({c: 1}).is_empty():
			continue
		gains.append(_worth(GameState.workers_yield_delta({c: 1})))
	gains.sort()
	gains.reverse()
	var queued := hand.count(CardData.WORKER_ID)
	if gains.size() <= queued:
		return 0.0
	return gains[queued]

# Gold worth of yield amounts (card data keys): coin and science 1 each, a resource its
# BattleSim.RESOURCE_WORTH.
static func _worth(amounts: Dictionary) -> float:
	var worth := 0.0
	for k: String in amounts:
		var each := 1.0 if k == "coin" or k == "science" else float(BattleSim.RESOURCE_WORTH.get(k, 0))
		worth += each * int(amounts[k])
	return worth

# Explored town cells building id could go on now, from GameState (the town isn't loaded in
# the shop): dry, no building, no tree (but a forest for a "forest" placement), and its
# "placement" if any.
static func _open_cells(id: String) -> Array[Vector2i]:
	var placement: String = CardData.get_all().get(id, {}).get("placement", "")
	var blocked := {}
	for t: Dictionary in GameState.tiles:
		blocked[Vector2i(t["x"], t["y"])] = true
	for t: Dictionary in GameState.town_trees:
		var c := Vector2i(int(t["x"]), int(t["y"]))
		if placement != "forest":
			blocked[c] = true
	for w: Dictionary in GameState.town_water:
		blocked[Vector2i(int(w["x"]), int(w["y"]))] = true
	var out: Array[Vector2i] = []
	for e: Dictionary in GameState.explored:
		var c := Vector2i(int(e["x"]), int(e["y"]))
		if not blocked.has(c) and (placement == "" or GameState.cell_is(c, placement)):
			out.append(c)
	return out

static func _cost(id: String) -> int:
	return int(CardData.get_all().get(id, {}).get("storeCost", 0))

# Whether the stockpile covers the resource costs of units ids not on the battlefield yet
# (battle_units were paid for when placed).
func _costs_fit(ids: Array) -> bool:
	var all := CardData.get_all()
	var avail := GameState.available_resources()
	var placed := GameState.battle_units.size()
	for i in range(placed, ids.size()):
		var up: Dictionary = all.get(ids[i], {}).get("resourceCost", {})
		for r: String in up:
			avail[r] = int(avail.get(r, 0)) - int(up[r])
			if int(avail[r]) < 0:
				return false
	return true

# --- Town ---
#
# Answers the offers due (see _pick_offers), puts each building where it adds the most yield
# (exploring a cell for it if none is open), and each worker where it adds the most; then
# explores (see _explore_more), deploys units, and chops forests while that completes a
# building offer or open land is short (the rest are kept for Lumber Camps).

# Exploring (gold, whatever shopping left): a forest while the forests at hand can't make a
# building offer, more land while fewer than MIN_OPEN_CELLS cells are open to build on. Land next to water (farms) or on a hill (mines) is preferred. Exploring moves the
# enemies' side out (they spawn on explorable ground), so a cell is only explored if the next
# battle, simulated, doesn't fare worse for it (see _safe_to_explore).
const MIN_OPEN_CELLS := 3
const EXPLORE_TERRAIN_BONUS := 2.0


func _play_town(town: Node) -> void:
	var grid: Grid = town.get("_grid")
	var hand: HandManager = town.get("_hand")
	await _until(func() -> bool: return town.get("_turn_started"), "turn start")
	await _pick_offers(town)
	for card in _hand_cards(hand, "Building"):
		while GameState.lacking_resources(card.card_id).has("lumber") and _chop_one(town, grid):
			await _pause(0.1 + _step)
		var c := _best_build_cell(grid, card.card_id)
		if c == Grid.NO_CELL and _explore_for(town, grid, card.card_id):
			c = _best_build_cell(grid, card.card_id)
		if c != Grid.NO_CELL:
			town.call("place_card", card, c)
			await _pause(0.1 + _step)
	for card in _hand_cards(hand, "Worker"):
		var c := _best_worker_cell(grid)
		if c != Grid.NO_CELL:
			town.call("place_card", card, c)
			await _pause(0.1 + _step)
	await _explore_more(town, grid)
	_harvest_features(town, grid)
	# Units are deployed in town (the battlefield only rearranges them, see _arrange): each on
	# the explored ground nearest the center with room.
	for card in _hand_cards(hand, "Unit"):
		var c := _deploy_cell(grid)
		if c != Grid.NO_CELL:
			town.call("place_card", card, c)  # refused (stays in hand) if resources run short
			await _pause(0.1 + _step)
	while (_chop_completes_offer() or _open_land(grid) < MIN_OPEN_CELLS) and _chop_one(town, grid):
		await _pause(0.1 + _step)
		await _pick_offers(town)
	await _pause(0.2 + _step)
	if not GameState.is_combat_turn():
		_log("turn %3d  no combat (next on turn %d)  gold %4d  science %4d  launch %2d/%d  buildings %2d  workers %2d  explored %3d  food %3d  lumber %3d" % [
			GameState.turn, GameState.next_combat_turn(), GameState.gold, GameState.science,
			GameState.launch_progress, GameState.LAUNCH_GOAL, GameState.tiles.size(), _workers(),
			GameState.explored.size(), _food(), _lumber()])
	var turn := GameState.turn
	var combat := GameState.is_combat_turn()
	town.call("_on_done_button_pressed")
	if combat:
		return
	# No combat: the next turn starts in this same town (or the run is won and the scene changes).
	await _until(func() -> bool:
		return GameState.turn != turn or get_tree().current_scene != town, "turn end")
	if get_tree().current_scene != town:
		return
	if GameState.turn > _max_turns:
		_finish(2, "turn limit reached")
		return
	await _play_town(town)

# Adopts one of the pending policy pair (see PolicyPicker), picked by the run's rng so runs
# vary but stay reproducible per seed; logs it.
func _pick_policy(shop: Node) -> void:
	var picker: PolicyPicker = shop.get("_policy_picker")
	if picker == null:
		return
	var pair: Array = PolicyData.pairs()[GameState.pending_policy]["options"]
	var id: String = pair[GameState.roll_rng(["bot policy", GameState.turn]).randi() % 2]["id"]
	_log("  policy %s over %s" % [id, (pair[0]["id"] if pair[1]["id"] == id else pair[1]["id"])])
	picker.choose(id)

# Answers every open offer (see Town._show_next_offer): a unit offer (of any kind) takes the
# priciest card (the strongest, as the shop prices them); a building offer takes the building worth the most
# (see _building_value), or is sold for Gold if none is worth anything.
func _pick_offers(town: Node) -> void:
	while town.get("_offer") != null:
		var track: String = town.get("_offer_track")
		if track != "":  # a track bonus: always worth it
			_log("  track bonus %s" % GameState.next_track_bonus(track)["name"])
			town.call("buy_track_bonus", track)
			await _pause(0.1 + _step)
			continue
		var upgrade_ids: Array = town.get("_offer_upgrades")
		if not upgrade_ids.is_empty():  # an upgrade offer: one for a card it has, else any (seeded)
			var owned := _owned_cards()
			var useful := upgrade_ids.filter(func(id: String) -> bool: return owned.has(UpgradeData.UPGRADES[id]["card"]))
			var pool: Array = useful if not useful.is_empty() else upgrade_ids
			var pick: String = pool[GameState.roll_rng(["bot upgrade", GameState.upgrades.size()]).randi() % pool.size()]
			_log("  upgrade %s" % pick)
			town.call("buy_upgrade", pick)
			await _pause(0.1 + _step)
			continue
		var cards: Array = town.get("_offer_cards")
		var units: bool = GameState.OFFERS[town.get("_offer_resource")]["types"].has("Unit")
		var best := ""
		var best_value := 0.0
		for card: Node2D in cards:
			var value := float(_cost(card.card_id)) if units else _building_value(card.card_id, GameState.hand_cards)
			if value > best_value:
				best = card.card_id
				best_value = value
		_debug("offer %s: %s" % [cards.map(func(c: Node2D) -> String: return c.card_id), best if best != "" else "skip"])
		if best != "":
			town.call("take_offer", best)
		else:
			town.call("sell_offer")
		await _pause(0.1 + _step)

# Card ids the player has: units in the army or hand, buildings in town or hand.
static func _owned_cards() -> Dictionary:
	var out := {}
	for u: Dictionary in GameState.battle_units:
		out[u["card_id"]] = true
	for t: Dictionary in GameState.tiles:
		out[t["card_id"]] = true
	for id in GameState.hand_cards:
		out[id] = true
	return out

# Explores, best first (see above), with the gold left after shopping.
func _explore_more(town: Node, grid: Grid) -> void:
	var refused := {}  # cells the battle check turned down: not worth simulating again
	while true:
		var best := Grid.NO_CELL
		var best_score := INF
		var land := _open_land(grid) < MIN_OPEN_CELLS
		var wood := _lumber() + GameState.chop_lumber() * _choppable(grid).size() < GameState.offer_threshold("lumber")
		for c in _explorable(grid):
			if refused.has(c) or grid.has_water(c):
				continue
			var cost: int = town.call("_explore_cost", c)
			var score := float(cost)
			if grid.has_tree(c):
				if not wood:
					continue
			elif land:
				if GameState.cell_is(c, "water"):
					score -= EXPLORE_TERRAIN_BONUS
				if GameState.cell_is(c, "hill"):
					score -= EXPLORE_TERRAIN_BONUS
			else:
				continue
			if GameState.gold >= cost and score < best_score:
				best = c
				best_score = score
		if best == Grid.NO_CELL:
			break
		if not await _safe_to_explore(best):
			refused[best] = true
			continue
		if not town.call("explore", best):
			break
		await _pause(0.1 + _step)

# Harvests every either-or map feature on explored ground with no building on it (the bot
# takes the reward now rather than plan a building for it).
func _harvest_features(town: Node, grid: Grid) -> void:
	for f: Dictionary in GameState.town_features.duplicate():
		var c := Vector2i(int(f["x"]), int(f["y"]))
		if FeatureData.is_either_or(f["id"]) and grid.is_explored(c) and not grid.tiles.has(c):
			_log("  harvest %s" % f["id"])
			town.call("_on_harvest_requested", c)

# Whether exploring town cell c leaves the next battle (simulated, the army in the default
# formation) no worse: won if it was, and no more HP lost. With no army there's nothing to lose.
func _safe_to_explore(c: Vector2i) -> bool:
	var ids: Array = []
	for u: Dictionary in GameState.battle_units:
		ids.append(u["card_id"])
	for id in GameState.hand_cards:
		if CardData.get_type(id) == "Unit":
			ids.append(id)
	if ids.is_empty():
		return true
	var before := _simulate_formation(ids)
	await get_tree().process_frame
	GameState.explored.append({"x": c.x, "y": c.y})
	var after := _simulate_formation(ids)
	GameState.explored.pop_back()
	await get_tree().process_frame
	return (after["victory"] or not before["victory"]) and int(after["hp_lost"]) <= int(before["hp_lost"])

# Explored cells open to build on: dry, no tree, no building.
static func _open_land(grid: Grid) -> int:
	var n := 0
	for c: Vector2i in grid.explored:
		if grid.can_build(c):
			n += 1
	return n

# The hand's cards of a type (all their nodes, stacks included).
static func _hand_cards(hand: HandManager, type: String) -> Array[Node2D]:
	var out: Array[Node2D] = []
	for n in hand.hand_nodes:
		if CardData.get_type(n.card_id) == type:
			out.append(n)
	return out

# The explored cell building id adds the most yield on (if the stockpile pays its cost),
# nearest the center on ties; NO_CELL if none.
static func _best_build_cell(grid: Grid, id: String) -> Vector2i:
	var best := Grid.NO_CELL
	var best_score := -INF
	for c: Vector2i in grid.explored:
		if not grid.can_build(c, id) or not GameState.lacking_resources(id).is_empty():
			continue
		var gain := 0
		for v: int in GameState.yield_delta(id, c).values():
			gain += v
		var score := gain - 0.01 * grid.distance_from_center(c)
		if score > best_score:
			best = c
			best_score = score
	return best

# Explores the cheapest explorable cell building id could then stand on, if the gold covers
# it. True if it explored one.
static func _explore_for(town: Node, grid: Grid, id: String) -> bool:
	var placement: String = CardData.get_all().get(id, {}).get("placement", "")
	var best := Grid.NO_CELL
	var best_cost := 0
	for c: Vector2i in _explorable(grid):
		if grid.has_water(c) or grid.has_tree(c) != (placement == "forest") \
				or (placement not in ["", "forest"] and not GameState.cell_is(c, placement)):
			continue
		var cost: int = town.call("_explore_cost", c)
		if best == Grid.NO_CELL or cost < best_cost:
			best = c
			best_cost = cost
	return best != Grid.NO_CELL and GameState.gold >= best_cost and town.call("explore", best)

static func _food() -> int:
	return int(GameState.available_resources()["food"])

# Whether one more chop brings the Lumber to a building offer (see GameState.offer_threshold("lumber")).
static func _chop_completes_offer() -> bool:
	var after := _lumber() + GameState.chop_lumber()
	return _lumber() < GameState.offer_threshold("lumber") and after >= GameState.offer_threshold("lumber")

static func _lumber() -> int:
	return int(GameState.available_resources()["lumber"])

# Explored forests with no building (a Lumber Camp stands on one) that could be chopped.
static func _choppable(grid: Grid) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in grid.trees:
		if grid.is_explored(c) and not grid.tiles.has(c):
			out.append(c)
	return out

# Chops the explored forest nearest the center for lumber. False if there's none.
static func _chop_one(town: Node, grid: Grid) -> bool:
	var cells := _choppable(grid)
	if cells.is_empty():
		return false
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return grid.distance_from_center(a) < grid.distance_from_center(b))
	town.call("_on_chop_requested", cells[0])
	return true

# Resources in cost the stockpile lacks even after chopping every explored forest (from
# GameState: the town isn't loaded in the shop).
static func _lacking_with_chops(cost: Dictionary) -> Array[String]:
	var have := GameState.available_resources()
	var trees := {}
	for t: Dictionary in GameState.town_trees:
		trees[Vector2i(int(t["x"]), int(t["y"]))] = true
	for t: Dictionary in GameState.tiles:
		trees.erase(Vector2i(t["x"], t["y"]))
	var forests := 0
	for e: Dictionary in GameState.explored:
		if trees.has(Vector2i(int(e["x"]), int(e["y"]))):
			forests += 1
	have["lumber"] = int(have["lumber"]) + GameState.chop_lumber() * forests
	var out: Array[String] = []
	for r: String in cost:
		if int(have.get(r, 0)) < int(cost[r]):
			out.append(r)
	return out

static func _explorable(grid: Grid) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in grid.explored:
		for d in GameState.ADJACENT_DIRS:
			if grid.can_explore(c + d) and not out.has(c + d):
				out.append(c + d)
	return out

# The building with a free worker slot a worker adds the most yield to (if the stockpile pays
# the worker's cost); NO_CELL if none.
static func _best_worker_cell(grid: Grid) -> Vector2i:
	var best := Grid.NO_CELL
	var best_gain := -INF
	for c: Vector2i in grid.tiles:
		if not grid.has_worker_slot(c) or not GameState.workers_lacking({c: 1}).is_empty():
			continue
		var gain := 0
		for v: int in GameState.workers_yield_delta({c: 1}).values():
			gain += v
		if gain > best_gain:
			best = c
			best_gain = gain
	return best

# --- Battlefield ---
#
# Puts the hand's units on the field, then tries formations (BattleSim.formation, facing each
# of BattleSim.anchors, on good ground or not, with or without holding posts) in simulated
# battles and stands the army in the one that costs least (BattleSim.cost).

# Who holds a post, [melee, ranged] (1: holds): no one, the ranged units, everyone.
const HOLDS := [[0.0, 0.0], [0.0, 1.0], [1.0, 1.0]]

func _play_battle(field: Node) -> void:
	var grid: BattleGrid = field.get("_grid")
	var predicted := await _arrange(grid)
	GameState.battle_units = grid.units_to_state()
	var units := grid.units.size()
	var enemies := grid.enemies.size()
	var army := _tally(grid.units.values().map(func(u: Unit) -> String: return u.card_id + ("*" if u.hold_post else "")))
	var foes := _tally(grid.enemies.values().map(func(u: Unit) -> String: return u.card_id))
	await _pause(0.2 + _step)
	field.call("_on_done_button_pressed")
	var modal: Control = field.get_node("UI/SummaryModal")
	await _until(func() -> bool: return modal.visible and not field.get("_settling"), "battle", BATTLE_TIMEOUT)
	var result: String = (field.get_node("UI/SummaryModal/MarginContainer/VBox/ResultLabel") as Label).text
	_log("turn %3d  %-11s (sim: %-4s) units %2d vs %2d  hp %2d  gold %4d  science %4d  launch %2d/%d  buildings %2d  workers %2d  explored %3d  food %3d  lumber %3d" % [
		GameState.turn, result, "win" if predicted.get("victory", false) else "loss", units, enemies,
		GameState.hp, GameState.gold, GameState.science, GameState.launch_progress,
		GameState.LAUNCH_GOAL, GameState.tiles.size(), _workers(), GameState.explored.size(),
		_food(), _lumber()])
	if _stats:
		var battle: Battle = field.get("_battle")
		_log("  stats turn=%d result=%s army=%s foes=%s routs=%d routed=%d escaped=%d charges=%d looted=%s bounty=%s" % [
			GameState.turn, result.replace(" ", "_"), JSON.stringify(army), JSON.stringify(foes), battle.routs,
			battle.routed_players, battle.escaped, battle.charges, JSON.stringify(battle.loot_lost()),
			JSON.stringify(battle.bounty_total)])
	await _pause(_step * 3)  # headed: time to read the summary
	field.call("_on_return_to_shop_pressed")

# Stands the player's units on grid in the formation whose simulated battle costs least, and
# returns that battle's result.
func _arrange(grid: BattleGrid) -> Dictionary:
	var ids: Array = []
	for c: Vector2i in grid.units:
		ids.append(grid.units[c].card_id)
	if ids.is_empty():
		return {}
	var best := {}
	var best_cells: Array[Vector2i] = []
	var best_hold: Array = HOLDS[0]
	for anchor in BattleSim.anchors(grid):
		for terrain in [true, false]:
			var cells := BattleSim.formation(grid, ids, anchor, terrain)
			for hold: Array in HOLDS:
				var result := BattleSim.run(self, BattleSim.placement(ids, cells, hold[0], hold[1]))
				await get_tree().process_frame
				if best.is_empty() or float(result["cost"]) < float(best["cost"]):
					best = result
					best_cells = cells
					best_hold = hold
	var taken: Array[Unit] = []
	for c: Vector2i in grid.units.keys():
		taken.append(grid.take_unit(c))
	for i in taken.size():
		var c := best_cells[i] if best_cells[i] != BattleGrid.NO_CELL else taken[i].cell
		grid.put_unit(taken[i], c)
		taken[i].hold_post = (best_hold[1] if BattleSim.range_of(taken[i].card_id) > 1 else best_hold[0]) > 0.0
	return best

# How many times each string is in items.
static func _tally(items: Array) -> Dictionary:
	var out := {}
	for s: String in items:
		out[s] = int(out.get(s, 0)) + 1
	return out

# With --stats: the run's techs, upgrades, policies and buildings, one line.
func _log_run_stats() -> void:
	if not _stats:
		return
	_log("  runstats turn=%d hp=%d launch=%d techs=%s upgrades=%s policies=%s buildings=%s" % [
		GameState.turn, GameState.hp, GameState.launch_progress, JSON.stringify(GameState.techs_researched),
		JSON.stringify(GameState.upgrades), JSON.stringify(GameState.policies),
		JSON.stringify(_tally(GameState.tiles.map(func(t: Dictionary) -> String: return t["card_id"])))])

static func _workers() -> int:
	var n := 0
	for t: Dictionary in GameState.tiles:
		n += int(t.get("workers", 0))
	return n

static func _range_of(id: String) -> int:
	return int(CardData.get_all().get(id, {}).get("range", 1))

# Explored town cell nearest the center a unit can be deployed on (see Grid.deploy_cell), or
# NO_CELL.
static func _deploy_cell(grid: Grid) -> Vector2i:
	var best := Grid.NO_CELL
	for c: Vector2i in grid.explored:
		if grid.deploy_cell(c, grid.cell_screen_center(c)) == Grid.NO_CELL:
			continue
		if best == Grid.NO_CELL or grid.distance_from_center(c) < grid.distance_from_center(best):
			best = c
	return best

# --- Helpers ---

# Waits t seconds of game time.
func _pause(t: float) -> void:
	await get_tree().create_timer(t).timeout

# Waits until cond() holds, checking every frame; the run is stuck after timeout seconds.
func _until(cond: Callable, what: String, timeout := SCENE_TIMEOUT) -> void:
	var waited := 0.0
	while not cond.call():
		await get_tree().process_frame
		waited += get_process_delta_time()
		if waited > timeout:
			_finish(1, "stuck: %s took over %d s (turn %d)" % [what, timeout, GameState.turn])
			await get_tree().create_timer(3600.0).timeout  # quitting

func _scene_name(scene: Node) -> String:
	return scene.scene_file_path if scene != null else "start"

func _log(text: String) -> void:
	print("[autoplay] ", text)

func _debug(text: String) -> void:
	if _verbose:
		print("[autoplay]   ", text)

func _finish(code: int, text: String) -> void:
	_log("%s (%.1f s)" % [text, (Time.get_ticks_msec() - _started_msec) / 1000.0])
	GameState.delete_save()
	get_tree().quit(code)
