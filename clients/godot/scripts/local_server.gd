class_name LocalServer
extends Node
## Starts the game server on this computer. Playing alone and playing online are the same thing:
## in both cases the rules run in the server and this program only shows them.

signal ready_on(port: int)
signal failed(reason: String)

var _pipe: FileAccess
var _errors: FileAccess
var _pid := -1
var _text := ""
var _problem := ""
var _announced := false


## The newest server found: next to the exported game, or where "dotnet build" puts it.
static func find() -> String:
	var program := "SuperGame.Server.exe" if OS.has_feature("windows") else "SuperGame.Server"
	var built := ProjectSettings.globalize_path("res://").path_join("../../artifacts/bin/SuperGame.Server").simplify_path()
	var best := ""
	var newest := -1
	for folder: String in [OS.get_executable_path().get_base_dir().path_join("server"), built.path_join("release"), built.path_join("debug")]:
		var path := folder.path_join(program)
		if not FileAccess.file_exists(path):
			continue
		# A build only writes the libraries that have changed, so every one of them counts.
		for library: String in ["SuperGame.Core.dll", "SuperGame.Modules.dll", "SuperGame.Server.dll", program]:
			if FileAccess.file_exists(folder.path_join(library)):
				var date := FileAccess.get_modified_time(folder.path_join(library))
				if date > newest:
					newest = date
					best = path
	return best


## Branches, settings and texts, in one language.
static func describe(lang: String) -> Dictionary:
	var path := find()
	if path == "":
		return {}
	var output: Array = []
	OS.execute(path, ["--describe", lang], output, true)
	var answer: Variant = JSON.parse_string("".join(output))
	if answer is Dictionary:
		return answer
	push_error("The server answered: " + "".join(output).left(2000))
	return {}


## Writes a new file in profiles/ and returns the id of the branch, or "" when that is impossible.
static func create_branch(title: String, based_on: String, changes: Dictionary) -> String:
	var output: Array = []
	OS.execute(find(), ["--profile", based_on, "--settings", _write_settings(changes), "--create-branch", title], output, true)
	var answer := "".join(output).strip_edges()
	if answer.begins_with("CREATED "):
		return answer.trim_prefix("CREATED ")
	push_error("The server answered: " + answer.left(2000))
	return ""


static func _write_settings(changes: Dictionary) -> String:
	var path := ProjectSettings.globalize_path(Config.folder + "settings_of_branch.json")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(changes))
	file.close()
	return path


static func save_path(branch: String) -> String:
	return ProjectSettings.globalize_path(Config.folder + "saves/%s.json" % branch)


func start(branch: String, changes: Dictionary, keep_save: bool, extra: PackedStringArray = []) -> void:
	var path := find()
	if path == "":
		failed.emit(Config.t("ui.no_server"))
		return
	var save := save_path(branch)
	DirAccess.make_dir_recursive_absolute(save.get_base_dir())
	if not keep_save and FileAccess.file_exists(save):
		DirAccess.rename_absolute(save, save.get_basename() + ".old.json") # Never destroy a game without a way back.
	var arguments := PackedStringArray(["--profile", branch, "--settings", _write_settings(changes), "--save", save, "--port", "0", "--local-admin", "--stop-when-empty", "0.5"])
	arguments.append_array(extra)
	var process := OS.execute_with_pipe(path, arguments, false)
	if process.is_empty():
		failed.emit(Config.t("ui.no_server"))
		return
	_pipe = process.stdio
	_errors = process.stderr
	_pid = process.pid
	set_process(true)


## False once the server has saved the game and stopped, which it does by itself when everybody has left.
func is_running() -> bool:
	return _pid != -1 and OS.is_process_running(_pid)


func _ready() -> void:
	set_process(_pid != -1)


## Reads during the whole game: what the server complains about must be seen, and a full pipe would stop it.
func _process(_delta: float) -> void:
	_text += _pipe.get_buffer(4096).get_string_from_utf8()
	var complaint := _errors.get_buffer(4096).get_string_from_utf8()
	if complaint != "":
		_problem += complaint
		printerr("[server] " + complaint.strip_edges())
	var at := _text.find("READY port=")
	if not _announced and at >= 0 and _text.find("\n", at) >= 0:
		_announced = true
		ready_on.emit(int(_text.substr(at + 11).get_slice(" ", 0)))
	elif not is_running():
		set_process(false)
		if not _announced:
			failed.emit(_problem.strip_edges() if _problem != "" else "the server stopped")
