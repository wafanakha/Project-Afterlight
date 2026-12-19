extends Node

const HOST := "127.0.0.1"
const PORT := 8080
const BINARY_NAME := "server_app"
const MODEL_NAME := "unwritten_tale.Q4_K_M.gguf"
const USE_MOCK := false 

var pid := -1
var _owned := false      


func _ready() -> void:
	var ai := AIClient.new()
	ai.host = HOST
	ai.port = PORT
	add_child(ai)
	var already: bool = await ai.is_server_ready()
	ai.queue_free()
	if already:
		return
	_start()


func _server_dir() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://server")
	return OS.get_executable_path().get_base_dir()


func _start() -> void:
	var dir := _server_dir()
	var bin := dir.path_join(BINARY_NAME)
	var model := dir.path_join(MODEL_NAME)
	if not FileAccess.file_exists(bin):
		push_error("server_app tidak ditemukan: " + bin)
		return

	var args := PackedStringArray()
	if USE_MOCK:
		args.append("--mock")
	else:
		args.append(model)
	args.append_array(["--host", HOST, "--port", str(PORT)])

	OS.set_environment("LD_LIBRARY_PATH", dir)
	pid = OS.create_process(bin, args)
	_owned = pid > 0
	if not _owned:
		push_error("Gagal menjalankan server_app")


func stop_server() -> void:
	if _owned and pid > 0:
		OS.kill(pid)
		pid = -1
		_owned = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		stop_server()


func _exit_tree() -> void:
	stop_server()  
