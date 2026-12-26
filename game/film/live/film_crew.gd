extends RefCounted
## Work that needs nobody else, spread over the processor's cores: `give` it out as it comes up, go on, and `gather` what came of it, in the order it was given out.
## (Threads of its own: the engine's are busy with the graphics card's programs when the game starts.  No class_name: only loaded where the game is.)

var _todo: Array[Callable] = []
var _got := []
var _next := 0
var _all := false
var _door := Mutex.new()
var _more := Semaphore.new()
var _threads: Array[Thread] = []


func _init(most := 6) -> void:
	for i in clampi(OS.get_processor_count() - 1, 0, most):
		var t := Thread.new()
		if t.start(_work) == OK:
			_threads.append(t)


func give(what: Callable) -> void:
	_door.lock()
	_todo.append(what)
	_got.append(null)
	_door.unlock()
	_more.post()


func _take() -> int:
	_door.lock()
	var i := _next if _next < _todo.size() else -1
	if i >= 0:
		_next += 1
	_door.unlock()
	return i


func _do(i: int) -> void:
	_door.lock()
	var what := _todo[i]
	_door.unlock()
	var r: Variant = what.call()
	_door.lock()
	_got[i] = r
	_door.unlock()


func _work() -> void:
	while true:
		_more.wait()
		var i := _take()
		if i >= 0:
			_do(i)
		elif _all:
			return


## who asks lends a hand. After this nothing more can be given
func gather() -> Array:
	while true:
		var i := _take()
		if i < 0:
			break
		_do(i)
	_all = true
	for t in _threads:
		_more.post()
	for t in _threads:
		t.wait_to_finish()
	_threads.clear()
	return _got
