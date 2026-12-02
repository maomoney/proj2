extends Node

# Autoloads are live instances; replacing their scripts mid-run would break them.
const SKIP_RELOAD := ["res://debug_manager.gd", "res://game_state.gd"]

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			var scene := get_tree().current_scene
			if scene and scene.has_method("quick_save"):
				scene.quick_save()
			GameState.should_load_save = true
			_reload_resources("res://")
			get_tree().reload_current_scene()

# Re-reads scripts and scenes from disk, bypassing the resource cache, so edits show up on reload.
func _reload_resources(dir_path: String) -> void:
	for f in DirAccess.get_files_at(dir_path):
		var path := dir_path.path_join(f)
		if path in SKIP_RELOAD:
			continue
		if f.ends_with(".gd") or f.ends_with(".tscn"):
			var res := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
			if res is GDScript:
				(res as GDScript).reload(true)
	for d in DirAccess.get_directories_at(dir_path):
		if not d.begins_with("."):
			_reload_resources(dir_path.path_join(d))
