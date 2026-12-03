extends Node

const Fight = preload("res://scripts/combat/match.gd")
const PORT = 24777
var roster: Array
var stage_count := 5
var rooms := {}
var membership := {}
var local_room := ""
var view := {}
var snapshot := {}
var slot := 0
var status := ""
var dedicated := false
var hosting := false
var pending := []
var latency := -1
var network_tick := 0
var seed_rng := RandomNumberGenerator.new()

func _ready() -> void:
	seed_rng.randomize()
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_lost.bind("Connection failed"))
	multiplayer.server_disconnected.connect(_lost.bind("Connection lost"))
	multiplayer.peer_disconnected.connect(_remove)

func start_server(port: int, headless: bool) -> Error:
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port,32 if headless else 1,3)
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	hosting = true
	dedicated = headless
	status = "Listening on UDP %d" % port
	return OK

func start_websocket_server(port: int) -> Error:
	var peer := WebSocketMultiplayerPeer.new()
	var error := peer.create_server(port,"127.0.0.1")
	if error != OK:
		return error
	multiplayer.multiplayer_peer = peer
	hosting = true
	dedicated = true
	status = "Listening on local WebSocket port %d" % port
	return OK

static func secure_websocket_url(address: String) -> String:
	var separator := address.find("://")
	if separator < 0:
		return ""
	var scheme := address.left(separator).to_lower()
	var target := address.substr(separator+3)
	var authority := target.get_slice("/",0).get_slice("?",0).get_slice("#",0)
	if scheme not in ["https","wss"] or authority.is_empty() or authority.contains("@"):
		return ""
	return "wss://"+target.get_slice("#",0)

func connect_websocket(address: String, create: bool, code: String, nickname: String) -> void:
	clear()
	var peer := WebSocketMultiplayerPeer.new()
	var error := peer.create_client(address)
	if error != OK:
		status = "Could not connect (%d)" % error
		return
	pending = [create,code,nickname]
	multiplayer.multiplayer_peer = peer
	status = "Connecting…"

func host_lan(nickname: String) -> void:
	clear()
	var error := start_server(PORT,false)
	if error == OK:
		_enter(1,true,"",nickname)
	else:
		status = "Could not host (%d)" % error

func connect_to(address: String, port: int, create: bool, code: String, nickname: String) -> void:
	clear()
	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(address,port,3)
	if error != OK:
		status = "Could not connect (%d)" % error
		return
	pending = [create,code,nickname]
	multiplayer.multiplayer_peer = peer
	status = "Connecting…"

func _connected() -> void:
	status = "Connected • entering lobby"
	request_room.rpc_id(1,pending[0],pending[1],pending[2])

func clear() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer is ENetMultiplayerPeer or peer is WebSocketMultiplayerPeer:
		peer.close()
	multiplayer.multiplayer_peer = null
	hosting = false
	rooms.clear()
	membership.clear()
	local_room = ""
	view = {}
	snapshot = {}
	pending = []
	latency = -1
	status = ""

func _lost(message: String) -> void:
	clear()
	status = message + " • rejoin from Multiplayer"

@rpc("any_peer","call_remote","reliable",0)
func request_room(create: bool, code: String, nickname: String) -> void:
	if hosting:
		_enter(multiplayer.get_remote_sender_id(),create,code,nickname)

func _enter(id: int, create: bool, code: String, nickname: String) -> void:
	if membership.has(id):
		return
	var key := code.strip_edges().to_upper().substr(0,6)
	if not dedicated:
		key = "LAN"
	elif create and rooms.size() < 16:
		key = "%06X" % seed_rng.randi_range(0,0xffffff)
		while rooms.has(key):
			key = "%06X" % seed_rng.randi_range(0,0xffffff)
	if create and not rooms.has(key) and rooms.size() < 16:
		rooms[key] = {"ids":[],"names":[],"picks":[0,1],"ready":[false,false],
			"stage":0,"match":null,"inputs":[0,0],"edges":[0,0],"last":[0,0],"received":[-100,-100],
			"generation":0,"status":"Waiting for opponent"}
	if not rooms.has(key) or rooms[key].ids.size() >= 2:
		if id != 1:
			denied.rpc_id(id,"Room unavailable or full")
		return
	var room: Dictionary = rooms[key]
	var clean := nickname.strip_edges().replace("\n"," ").replace("\r"," ").substr(0,16)
	room.ids.append(id)
	room.names.append(clean if not clean.is_empty() else "Rival")
	membership[id] = key
	if room.ids.size() == 2:
		room.status = "Both players must ready"
	_publish(key)

@rpc("authority","call_remote","reliable",0)
func denied(message: String) -> void:
	_lost(message)

func _remove(id: int) -> void:
	if not hosting or not membership.has(id):
		return
	var key: String = membership[id]
	membership.erase(id)
	var room: Dictionary = rooms[key]
	var index: int = room.ids.find(id)
	room.ids.remove_at(index)
	room.names.remove_at(index)
	if index == 0:
		room.picks = [room.picks[1],0]
	if room.ids.is_empty():
		rooms.erase(key)
		return
	room.match = null
	room.ready = [false,false]
	room.inputs = [0,0]
	room.edges = [0,0]
	room.last = [0,0]
	room.received = [-100,-100]
	room.status = "Opponent disconnected • waiting for a new join"
	_publish(key)

func update_selection(pick: int, stage: int, ready: bool) -> void:
	if hosting:
		_select(1,pick,stage,ready)
	elif multiplayer.has_multiplayer_peer() and not local_room.is_empty():
		select_rpc.rpc_id(1,pick,stage,ready)

@rpc("any_peer","call_remote","reliable",0)
func select_rpc(pick: int, stage: int, ready: bool) -> void:
	if hosting:
		_select(multiplayer.get_remote_sender_id(),pick,stage,ready)

func _select(id: int, pick: int, stage: int, ready: bool) -> void:
	if not membership.has(id) or pick < 0 or pick >= roster.size() or stage < 0 or stage >= stage_count:
		return
	var key: String = membership[id]
	var room: Dictionary = rooms[key]
	if room.match != null and room.match.phase != "over":
		return
	var index: int = room.ids.find(id)
	room.picks[index] = pick
	if index == 0 and stage != room.stage:
		room.stage = stage
		room.ready[1] = false
	room.ready[index] = ready
	if room.ids.size() == 2 and room.ready[0] and room.ready[1]:
		room.match = Fight.new()
		room.match.setup(roster,room.picks)
		room.inputs = [0,0]
		room.edges = [0,0]
		room.last = [0,0]
		room.received = [-100,-100]
		room.ready = [false,false]
		room.generation += 1
		room.status = "Match in progress"
	_publish(key)

func _publish(key: String) -> void:
	var room: Dictionary = rooms[key]
	for i in room.ids.size():
		var id: int = room.ids[i]
		var info := {"key":key,"slot":i,"names":room.names.duplicate(),"picks":room.picks.duplicate(),
			"ready":room.ready.duplicate(),"stage":room.stage,"active":room.match != null,
			"generation":room.generation,"status":room.status}
		if id == 1:
			lobby(info)
		else:
			lobby.rpc_id(id,info)

@rpc("authority","call_remote","reliable",0)
func lobby(info: Dictionary) -> void:
	if not info.active or info.generation != view.get("generation",-1):
		snapshot = {}
	view = info
	local_room = info.key
	slot = info.slot
	status = info.status

func local_input(keys: int) -> void:
	if not view.get("active",false):
		return
	if hosting:
		_input_from(1,keys)
	elif multiplayer.has_multiplayer_peer():
		input_rpc.rpc_id(1,keys)

@rpc("any_peer","call_remote","unreliable_ordered",1)
func input_rpc(keys: int) -> void:
	if hosting:
		_input_from(multiplayer.get_remote_sender_id(),keys)

func _input_from(id: int, keys: int) -> void:
	if not membership.has(id) or keys < 0 or keys > 2047:
		return
	var room: Dictionary = rooms[membership[id]]
	var index: int = room.ids.find(id)
	if room.match == null or room.received[index] == network_tick:
		return
	room.received[index] = network_tick
	room.edges[index] |= keys & ~int(room.last[index])
	room.last[index] = keys
	room.inputs[index] = keys

func _physics_process(_delta: float) -> void:
	network_tick += 1
	if not hosting:
		if network_tick%60 == 0 and not local_room.is_empty():
			ping.rpc_id(1,Time.get_ticks_msec())
		return
	for room: Dictionary in rooms.values():
		if room.match == null:
			continue
		var state = room.match
		var commands: Array = room.inputs.duplicate()
		for i in 2:
			if network_tick-room.received[i] > 15:
				commands[i] = 0
				room.last[i] = 0
			else:
				commands[i] |= room.edges[i]
			room.edges[i] = 0
		state.step(commands)
		if network_tick%3:
			continue
		var fighters := []
		for f: Dictionary in state.fighters:
			fighters.append([f.x,f.y,f.face,f.hp,f.energy,f.pose,f.combo,f.guard,f.move,f.age])
		var frame := {"generation":room.generation,"fighters":fighters,"clock":state.clock,
			"phase":state.phase,"ticks":state.ticks,"wins":state.wins,"round_no":state.round_no,
			"winner":state.winner,"impact":state.impact,"impact_id":state.impact_id,"impact_kind":state.impact_kind}
		for id: int in room.ids:
			if id == 1:
				state_rpc(frame)
			else:
				state_rpc.rpc_id(id,frame)

@rpc("authority","call_remote","unreliable_ordered",2)
func state_rpc(frame: Dictionary) -> void:
	if frame.generation == view.get("generation",-1):
		snapshot = frame

@rpc("any_peer","call_remote","unreliable",1)
func ping(sent: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if hosting and membership.has(id):
		pong.rpc_id(id,sent)

@rpc("authority","call_remote","unreliable",1)
func pong(sent: int) -> void:
	latency = clampi(Time.get_ticks_msec()-sent,0,9999)
