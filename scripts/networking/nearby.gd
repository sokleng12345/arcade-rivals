extends Node

const DISCOVERY_PORT := 24779
const ASK := "ARCADE_RIVALS_DISCOVER_1"
const ANSWER := "AR1"
const SEARCH_SECONDS := 9.0
const HOST_LIFETIME_MS := 2700
const MAX_RESULTS := 4

var hosts: Array[Dictionary] = []
var status := ""
var listening := false
var scanning := false
var game_port := 24777
var nickname := ""
var responding := false
var destination := "255.255.255.255"
var socket: PacketPeerUDP
var remaining := 0.0
var heartbeat := 0.0
var token := ""

func advertise(display_name: String, port: int) -> void:
	stop()
	socket = PacketPeerUDP.new()
	if socket.bind(DISCOVERY_PORT,"0.0.0.0") != OK:
		status = "Nearby discovery unavailable • manual join still works"
		return
	nickname = display_name.strip_edges().replace("\n"," ").replace("\r"," ").replace("|"," ").substr(0,16)
	if nickname.is_empty():
		nickname = "Rival"
	game_port = port
	listening = true
	responding = true

func find(target := "255.255.255.255") -> void:
	stop()
	socket = PacketPeerUDP.new()
	if socket.bind(0,"0.0.0.0") != OK:
		status = "Could not scan the local network"
		return
	socket.set_broadcast_enabled(true)
	destination = target
	token = "%08X" % randi()
	scanning = true
	remaining = SEARCH_SECONDS

func stop() -> void:
	if socket != null:
		socket.close()
		socket = null
	listening = false
	scanning = false
	hosts.clear()
	heartbeat = 0
	status = ""

func _process(delta: float) -> void:
	if socket == null:
		return
	if scanning:
		remaining -= delta
		heartbeat -= delta
		if remaining <= 0:
			scanning = false
			status = "No games found" if hosts.is_empty() else "Scan complete"
		elif heartbeat <= 0:
			heartbeat = .85
			send(destination,DISCOVERY_PORT,ASK+"|"+token)
	for ignored in mini(24,socket.get_available_packet_count()):
		var bytes := socket.get_packet()
		if bytes.size() > 120:
			continue
		var fields := bytes.get_string_from_utf8().split("|")
		var ip := socket.get_packet_ip()
		if listening and responding and fields.size() == 2 and fields[0] == ASK and fields[1].length() == 8:
			send(ip,socket.get_packet_port(),"%s|%s|%d|%s" % [ANSWER,fields[1],game_port,nickname])
		elif scanning and socket.get_packet_port() == DISCOVERY_PORT:
			record(fields,ip)
	if scanning:
		var now := Time.get_ticks_msec()
		hosts = hosts.filter(func(host): return now-host.seen < HOST_LIFETIME_MS)

func send(ip: String, port: int, message: String) -> void:
	if socket.set_dest_address(ip,port) == OK:
		socket.put_packet(message.to_utf8_buffer())

func record(fields: PackedStringArray, ip: String) -> void:
	if fields.size() != 4 or fields[0] != ANSWER or fields[1] != token or not fields[2].is_valid_int():
		return
	var port := fields[2].to_int()
	if port < 1 or port > 65535:
		return
	var display_name := fields[3].replace("\n"," ").replace("\r"," ").substr(0,16)
	var now := Time.get_ticks_msec()
	for host: Dictionary in hosts:
		if host.ip == ip and host.port == port:
			host.seen = now
			host.name = display_name
			return
	if hosts.size() < MAX_RESULTS:
		hosts.append({"ip":ip,"port":port,"name":display_name,"seen":now})
