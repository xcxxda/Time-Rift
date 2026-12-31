extends RefCounted

var process := {}
var pipe: FileAccess
var error := ""
var runtime := {}
var requests=0

func connect_engine() -> bool:
	var path = "res://data/runtime.json"
	if FileAccess.file_exists(path):
		runtime = JSON.parse_string(FileAccess.get_file_as_string(path))
	var node = OS.get_environment("RIFT_NODE")
	if node.is_empty():
		node = runtime.get("node", "")
	if not FileAccess.file_exists(node):
		node = "node"
	var python = runtime.get("python","")
	if OS.get_environment("RIFT_PYTHON").is_empty() and FileAccess.file_exists(python):
		OS.set_environment("RIFT_PYTHON",python)
	process = OS.execute_with_pipe(node,[ProjectSettings.globalize_path("res://ui/bridge.mjs")],true)
	if process.is_empty():
		error = "无法启动规则进程，请检查 Node 路径"
		return false
	pipe = process.stdio
	return true

func request(input: Dictionary) -> Dictionary:
	if not pipe: return {"error":error}
	requests+=1
	pipe.store_line(JSON.stringify(input))
	pipe.flush()
	var reply = pipe.get_line()
	if reply.is_empty():
		error = "规则进程无响应"
		if not OS.is_process_running(process.pid):
			error += process.stderr.get_line()
		return {"error":error}
	var state = JSON.parse_string(reply)
	if not state is Dictionary: return {"error":"对局数据格式异常"}
	return state

func close():
	if pipe:
		if OS.is_process_running(process.pid):
			pipe.store_line('{"quit":true}')
			pipe.flush()
		pipe.close()
		pipe = null
