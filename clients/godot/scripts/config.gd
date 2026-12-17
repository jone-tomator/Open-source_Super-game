extends Node
## Settings and texts. The list of settings comes from the server: the client never declares one by itself.

signal changed(key: String)

## Where the settings and the games of the player are kept. Pictures and tests have their own place, emptied each time.
var folder := "user://"
var info := {}            ## Everything the server knows before a game starts: branches, settings, texts, themes, maps.
var defs := {}            ## Definition of each setting, by key.
var world := {}           ## Values of the world being played. Empty in the main menu.
var playing := ""         ## Branch of the world being played, which may be the choice of somebody else.
var forced := {}          ## Personal settings given on the command line. Never saved.
var saved := {"lang": "", "name": "", "branch": "classic", "address": "127.0.0.1:7777", "client": {}, "branches": {}}


func _ready() -> void:
	if OS.get_cmdline_user_args().has("--pictures"):
		folder = "user://pictures/"
		for place: String in [folder, folder + "saves/"]:
			DirAccess.make_dir_recursive_absolute(place)
			for file in DirAccess.get_files_at(place):
				DirAccess.remove_absolute(place + file)
	if FileAccess.file_exists(folder + "client.json"):
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder + "client.json"))
		if old is Dictionary:
			saved.merge(old, true)
	if saved.lang == "":
		saved.lang = OS.get_locale_language()


func store() -> void:
	var file := FileAccess.open(folder + "client.json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(saved, "\t"))


func describe(new_info: Dictionary) -> void:
	info = new_info
	if not info.get("languages", [saved.lang]).has(saved.lang):
		saved.lang = "en"
	defs.clear()
	for d: Dictionary in info.get("params", []):
		defs[d.key] = d


func t(key: String, values := {}) -> String:
	return str((info.get("strings", {}) as Dictionary).get(key, key)).format(values)


func branch() -> Dictionary:
	for p: Dictionary in info.get("profiles", []):
		if p.id == (playing if playing != "" else str(saved.branch)):
			return p
	return (info.get("profiles", [{}]) as Array)[0]


## The value that really applies now: mine for a personal setting, the one of the world otherwise.
func value(key: String) -> Variant:
	var d: Dictionary = defs.get(key, {})
	if d.get("client", true):
		return forced.get(key, saved.client.get(key, d.get("default", 0.0)))
	if world.has(key):
		return world[key]
	return (saved.branches.get(saved.branch, {}) as Dictionary).get(key, original(key))


## The value before any change made by the player.
func original(key: String) -> Variant:
	var d: Dictionary = defs.get(key, {})
	if d.get("client", true):
		return d.get("default", 0.0)
	return (branch().get("values", {}) as Dictionary).get(key, d.get("default", 0.0))


## The rules that are not those of the branch: in the world being played, or prepared for the next game.
func differences() -> Dictionary:
	var found := {}
	for key: String in defs:
		if not defs[key].client and value(key) != original(key):
			found[key] = value(key)
	return found


func num(key: String) -> float:
	var v: Variant = value(key)
	return v if v is float or v is int else 0.0


func on(key: String) -> bool:
	var v: Variant = value(key)
	return v if v is bool else false


## Changes a personal setting, or prepares the next game of the selected branch. Null gives the original value back.
func change(key: String, new_value: Variant) -> void:
	var mine: Dictionary = saved.client
	if not defs[key].client:
		if not saved.branches.has(saved.branch):
			saved.branches[saved.branch] = {}
		mine = saved.branches[saved.branch]
	if new_value == null or new_value == original(key):
		mine.erase(key)
	else:
		mine[key] = new_value
	store()
	changed.emit(key)


## Called when the server says that a setting of the world has changed.
func world_changed(key: String, new_value: Variant) -> void:
	world[key] = new_value
	changed.emit(key)


func theme_of(id: String) -> Dictionary:
	var themes: Dictionary = info.get("themes", {})
	return themes.get(id, themes.values()[0] if not themes.is_empty() else {})
