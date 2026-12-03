extends Node2D

const Fight = preload("res://scripts/combat/match.gd")
const CPU = preload("res://scripts/combat/cpu.gd")
const Rooms = preload("res://scripts/networking/rooms.gd")
const Nearby = preload("res://scripts/networking/nearby.gd")
const Controls = preload("res://scripts/ui/controls.gd")
const ElementArt = preload("res://scripts/ui/element_art.gd")
const FONT = preload("res://assets/fonts/ArcadeMono.ttf")
const ROSTER = [preload("res://resources/akira.tres"),preload("res://resources/ren.tres"),
	preload("res://resources/goro.tres"),preload("res://resources/yuki.tres")]
const STAGES = [preload("res://resources/stage_0.tres"),preload("res://resources/stage_1.tres"),
	preload("res://resources/stage_2.tres"),preload("res://resources/stage_3.tres"),preload("res://resources/stage_4.tres")]
const INK = Color("#11152b")
const CREAM = Color("#fff1ca")
const GOLD = Color("#ffc977")
const PINK = Color("#ff7396")
const CYAN = Color("#80e6e7")
const MUTED = Color("#aab7db")
const DEFAULT_SETTINGS = {"master":.85,"music":.45,"sfx":.75,"graphics":true,"particles":true,
	"shake":true,"flash":true,"vibration":false,"nickname":"Rival","language":0,"scale":1.0,"opacity":.68}
const ES = {"Play":"Jugar","Multiplayer":"Multijugador","Collection":"Colección","Training":"Práctica",
	"Settings":"Opciones","How to play":"Controles","Credits":"Créditos","Exit":"Salir","Back":"Volver",
	"Confirm":"Confirmar","Rematch":"Revancha","Ready":"Listo","Choose fighter":"Elige luchador",
	"Choose arena":"Elige arena","Host Wi-Fi":"Crear Wi-Fi","Join Wi-Fi":"Unirse Wi-Fi","Reset settings":"Restaurar opciones"}
var settings := DEFAULT_SETTINGS.duplicate(true)
var controls := Controls.new()
var shared_controls := [Controls.new(),Controls.new()]
var shared_keys := [0,0]
var nearby := Nearby.new()
var nearby_stamp := ""
var net := Rooms.new()
var cpu := CPU.new()
var sim
var ui := CanvasLayer.new()
var panel: Control
var screen := "menu"
var mode := "arcade"
var difficulty := 1
var arcade_match := 0
var picks := [0,1]
var stage := 0
var preview := 0
var selected_side := 0
var countdown := 0.0
var versus := 0.0
var transition := 0.0
var elapsed := 0.0
var keys := 0
var layouts := []
var music := AudioStreamPlayer.new()
var sfx: Array[AudioStreamPlayer] = []
var audio := {}
var voice_index := 0
var last_impact := 0
var last_phase := ""
var last_generation := -1
var health_display := [100.0,100.0]
var actor_display := [Vector2(205,265),Vector2(435,265)]
var fx: Array = []
var shake := 0.0
var flash := 0.0
var network_menu_stamp := ""
var remembered_host := ""
var remembered_code := ""
var remembered_lan := ""
var show_touch := false

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	net.roster = ROSTER
	net.stage_count = STAGES.size()
	net.name = "Rooms"
	add_child(net)
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--server" or arg.begins_with("--server=") or arg.begins_with("--server-ws="):
			ui.free()
			music.free()
			nearby.free()
			var port := Rooms.PORT
			if arg.contains("="):
				port = clampi(arg.get_slice("=",1).to_int(),1024,65535)
			var websocket := arg.begins_with("--server-ws=")
			var error := net.start_websocket_server(port) if websocket else net.start_server(port,true)
			print("Arcade Rivals server • %s %d • result %d" % ["WebSocket" if websocket else "UDP",port,error])
			if error != OK:
				get_tree().quit(error)
			set_process(false)
			set_physics_process(false)
			return
	load_settings()
	add_child(nearby)
	shared_controls[0].use_shared_layout(false)
	shared_controls[1].use_shared_layout(true)
	add_child(ui)
	for clip in ["ui","hit","block","ult","fight","ko"]:
		audio[clip] = load("res://assets/audio/%s.wav" % clip)
	for i in ROSTER.size():
		var player := AudioStreamPlayer.new()
		sfx.append(player)
		add_child(player)
	add_child(music)
	var theme: AudioStreamWAV = load("res://assets/audio/theme.wav")
	theme.loop_mode = AudioStreamWAV.LOOP_FORWARD
	theme.loop_end = 105840
	music.stream = theme
	if DisplayServer.get_name() != "headless":
		music.play()
	apply_volume()
	show_touch = OS.has_feature("mobile")
	go("menu")

func load_settings() -> void:
	var file := ConfigFile.new()
	if file.load("user://rivals.cfg") == OK:
		for key: String in settings:
			settings[key] = file.get_value("preferences",key,settings[key])
		var saved: Variant = file.get_value("touch","positions",controls.positions)
		if saved is Array:
			controls.restore_layout(saved)
	controls.size = settings.scale
	controls.opacity = settings.opacity

func save_settings() -> void:
	var file := ConfigFile.new()
	for key: String in settings:
		file.set_value("preferences",key,settings[key])
	file.set_value("touch","positions",controls.positions)
	file.save("user://rivals.cfg")

func apply_volume() -> void:
	music.volume_db = linear_to_db(maxf(.0001,settings.master*settings.music))
	for player in sfx:
		player.volume_db = linear_to_db(maxf(.0001,settings.master*settings.sfx))

func sound(id: String) -> void:
	if sfx.is_empty() or DisplayServer.get_name() == "headless":
		return
	var player := sfx[voice_index%sfx.size()]
	voice_index += 1
	player.stream = audio[id]
	player.play()

func translated(value: String) -> String:
	return ES.get(value,value) if settings.language == 1 else value

func go(next: String) -> void:
	if screen == "nearby" and next != "nearby":
		nearby.stop()
	screen = next
	transition = .13
	reset_touches()
	controls.edit = next == "layout"
	build_ui()

func wipe() -> void:
	if is_instance_valid(panel):
		ui.remove_child(panel)
		panel.queue_free()
	panel = Control.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(panel)

func button(label: String, x: int, y: int, w: int, action: Callable, selected := false, h := 25) -> Button:
	var node := Button.new()
	node.text = translated(label)
	node.position = Vector2(x,y)
	node.size = Vector2(w,h)
	node.add_theme_font_override("font",FONT)
	node.add_theme_font_size_override("font_size",12)
	for styling in ["normal","hover","pressed","focus"]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color("#414773") if selected or styling != "normal" else Color("#222941")
		if styling == "pressed":
			box.bg_color = Color("#6d405e")
		box.border_color = GOLD if selected or styling == "focus" else Color("#546187")
		box.set_border_width_all(1)
		box.border_width_left = 3
		node.add_theme_stylebox_override(styling,box)
	node.add_theme_color_override("font_color",CREAM)
	node.pressed.connect(func(): sound("ui"); action.call())
	panel.add_child(node)
	return node

func field(value: String, hint: String, x: int, y: int, w: int, count: int) -> LineEdit:
	var line := LineEdit.new()
	line.position = Vector2(x,y)
	line.size = Vector2(w,27)
	line.text = value
	line.placeholder_text = hint
	line.max_length = count
	line.add_theme_font_override("font",FONT)
	line.add_theme_font_size_override("font_size",12)
	panel.add_child(line)
	return line

func back(to := "menu") -> void:
	button("Back",497,25,110,func(): go(to))

func build_ui() -> void:
	wipe()
	match screen:
		"menu":
			var entries := [["Play","difficulty"],["Multiplayer","multiplayer"],["Collection","collection"],
				["Training","training_select"],["Settings","settings"],["How to play","help"],["Credits","credits"],["Exit","exit"]]
			for i in entries.size():
				var entry: Array = entries[i]
				button(entry[0],39,130+i*24,160,func(): open_menu(entry[1]),i==0,22)
		"difficulty":
			back()
			for i in 3:
				button(["Easy","Normal","Hard"][i],54+i*179,170,172,func():
					difficulty=i
					mode="arcade"
					arcade_match=0
					selected_side=0
					preview=picks[0]
					countdown=20
					go("select"))
		"select","collection":
			back("difficulty" if screen == "select" and mode == "arcade" else ("multiplayer" if mode == "local" else "menu"))
			for i in ROSTER.size():
				button(ROSTER[i].title,34+i*74,125,69,func(): preview=i; build_ui(),preview==i,27)
			button("Random",36,318,113,func(): preview=randi_range(0,ROSTER.size()-1); build_ui())
			if screen == "select":
				button("Confirm",455,318,149,confirm_pick,true)
		"stage":
			back("select")
			for i in STAGES.size():
				button(STAGES[i].title,42,77+i*42,168,func(): stage=i; build_ui(),stage==i,32)
			button("Confirm",453,303,148,start_versus,true)
		"settings":
			back()
			slider("master",40,83)
			slider("music",40,117)
			slider("sfx",40,151)
			for i in 5:
				var key: String = ["graphics","particles","shake","flash","vibration"][i]
				var label: String = ["Graphics","Particles","Screen shake","Reduced flash","Vibration"][i]
				var active: bool = not settings[key] if key == "flash" else settings[key]
				button("%s  %s" % [label,"ON" if active else "OFF"],330,75+i*31,260,func():
					settings[key]=not settings[key]
					save_settings()
					build_ui(),active)
			var nickname := field(settings.nickname,"Nickname",40,224,230,16)
			nickname.text_changed.connect(func(value): settings.nickname=value; save_settings())
			button("Language  ·  %s" % ["English","Español"][settings.language],330,233,260,func():
				settings.language=1-settings.language
				save_settings()
				build_ui())
			button("Edit controls",40,280,230,func(): go("layout"))
			button("Reset settings",330,280,260,func():
				settings=DEFAULT_SETTINGS.duplicate(true)
				controls.reset()
				controls.size=settings.scale
				controls.opacity=settings.opacity
				save_settings()
				apply_volume()
				build_ui())
		"layout":
			button("Save",497,25,110,func(): save_settings(); go("settings"),true)
			slider("scale",42,82,.7,1.3)
			slider("opacity",42,116,.2,1)
			button("Reset layout",348,83,187,func(): controls.reset(); save_settings())
		"multiplayer":
			back()
			button("Host nearby game",39,128,261,func():
				net.host_lan(settings.nickname)
				if net.hosting:
					nearby.advertise(settings.nickname,Rooms.PORT)
				go("lobby"),true,32)
			button("Find nearby game",39,168,261,scan_nearby,false,32)
			button("Two players on this screen",39,208,261,func(): select_for("local"),false,32)
			button("Enter IP manually",39,251,261,func(): go("manual_lan"))
			var server := field(remembered_host,"Paste game server link or IP",334,128,266,120)
			var code := field(remembered_code,"Six-character room code",334,163,266,6)
			button("Create private room",334,202,266,func(): connect_room(server.text,"",true,false),true)
			button("Join private room",334,238,266,func(): connect_room(server.text,code.text,false,false))
		"manual_lan":
			back("multiplayer")
			var address := field(remembered_lan,"Host local IP",39,125,280,64)
			button("Join Wi-Fi",39,164,280,func(): connect_room(address.text,"",false,true),true)
		"nearby":
			back("multiplayer")
			for i in nearby.hosts.size():
				var host: Dictionary = nearby.hosts[i].duplicate()
				button("Join "+host.name,39,119+i*39,360,func():
					net.connect_to(host.ip,host.port,false,"",settings.nickname)
					go("lobby"),i==0,32)
			button("Scan again",39,287,166,scan_nearby)
			button("Enter IP manually",215,287,184,func(): go("manual_lan"))
		"lobby":
			button("Leave room",471,25,136,leave_room)
			if not net.view.is_empty():
				var slot: int = net.slot
				for i in ROSTER.size():
					button(ROSTER[i].title,45+i*140,166,128,func(): network_pick(i,net.view.stage,false),net.view.picks[slot]==i)
				if slot == 0:
					button("Arena: %s  >" % STAGES[net.view.stage].title,45,214,289,func():
						network_pick(net.view.picks[slot],(net.view.stage+1)%STAGES.size(),false))
				button("Cancel ready" if net.view.ready[slot] else "Ready",415,214,178,func():
					network_pick(net.view.picks[slot],net.view.stage,not net.view.ready[slot]),true)
		"battle":
			button("Leave" if mode == "network" else "Menu",289,67,62,func():
				if mode == "network": leave_room()
				else: go("menu"),false,20)
			if mode == "training":
				button("HP ∞" if sim.infinite_health else "HP ON",178,303,67,func(): sim.infinite_health=not sim.infinite_health; build_ui())
				button("EN ∞" if sim.infinite_energy else "EN ON",252,303,67,func(): sim.infinite_energy=not sim.infinite_energy; build_ui())
				button("Reset",326,303,72,func(): sim.damage_done=0; sim.last_damage=0; sim.best_combo=0; sim.reset_round(); health_display=[100.0,100.0])
		"results":
			button("Rematch",159,229,150,rematch,true)
			if mode == "arcade" and sim.winner == 0 and arcade_match < 2:
				button("Next rival",329,229,150,next_rival,true)
			button("Leave room" if mode == "network" else "Main menu",221,269,198,func():
				if mode == "network": leave_room()
				else: go("menu"))
		"help","credits":
			back()

func slider(key: String, x: int, y: int, low := 0.0, high := 1.0) -> void:
	var node := HSlider.new()
	node.position = Vector2(x+107,y)
	node.size = Vector2(126,20)
	node.min_value = low
	node.max_value = high
	node.step = .01
	node.value = settings[key]
	node.value_changed.connect(func(value):
		settings[key]=value
		controls.size=settings.scale
		controls.opacity=settings.opacity
		apply_volume()
		save_settings())
	panel.add_child(node)

func open_menu(next: String) -> void:
	if next == "exit":
		get_tree().quit()
	elif next == "training_select":
		select_for("training")
	else:
		preview = picks[0]
		go(next)

func select_for(selected_mode: String) -> void:
	mode = selected_mode
	selected_side = 0
	preview = picks[0]
	countdown = 20
	go("select")

func scan_nearby() -> void:
	nearby.find()
	nearby_stamp = ""
	go("nearby")

func confirm_pick() -> void:
	picks[selected_side] = preview
	if selected_side == 0:
		selected_side = 1
		preview = (picks[0]+1)%ROSTER.size()
		countdown = 20
		build_ui()
	else:
		go("stage")

func start_versus() -> void:
	versus = 1.4
	go("versus")

func start_match() -> void:
	sim = Fight.new()
	sim.setup(ROSTER,picks,mode=="training")
	for controller in shared_controls:
		controller.size = clampf(controls.size,.75,1.09)
		controller.opacity = controls.opacity
	cpu = CPU.new()
	health_display = [100.0,100.0]
	actor_display = [Vector2(205,265),Vector2(435,265)]
	last_impact = 0
	last_phase = ""
	fx.clear()
	go("battle")

func next_rival() -> void:
	arcade_match += 1
	picks[1] = (picks[1]+1)%ROSTER.size()
	if picks[1]==picks[0]:
		picks[1]=(picks[1]+1)%ROSTER.size()
	stage = (stage+1)%STAGES.size()
	start_versus()

func rematch() -> void:
	if mode == "network":
		network_pick(net.view.picks[net.slot],net.view.stage,true)
		go("lobby")
	else:
		start_versus()

func connect_room(address: String, code: String, create: bool, lan: bool) -> void:
	var host := address.strip_edges()
	var port := Rooms.PORT
	var websocket_url := Rooms.secure_websocket_url(host) if not lan else ""
	if not lan and websocket_url.is_empty() and host.contains("://"):
		net.status = "Use an https:// or wss:// game server link"
		return
	if not lan and websocket_url.is_empty() and host.contains(":") and host.count(":")==1:
		port = host.get_slice(":",1).to_int()
		host = host.get_slice(":",0)
	if host.is_empty() or port not in range(1,65536) or (not lan and not create and code.strip_edges().length()!=6):
		net.status = "Enter the host address and six-character code when joining online"
		return
	if lan:
		remembered_lan = address.strip_edges()
	else:
		remembered_host = address.strip_edges()
		remembered_code = code.strip_edges().to_upper()
	if not websocket_url.is_empty():
		net.connect_websocket(websocket_url,create,code,settings.nickname)
	else:
		net.connect_to(host,port,create,code,settings.nickname)
	go("lobby")

func leave_room() -> void:
	nearby.stop()
	net.clear()
	last_generation = -1
	network_menu_stamp = ""
	go("multiplayer")

func network_pick(pick: int, map_id: int, ready: bool) -> void:
	net.update_selection(pick,map_id,ready)

func _input(event: InputEvent) -> void:
	if screen not in ["battle","layout"]:
		return
	if event is InputEventScreenTouch:
		show_touch = true
		touch(event.index,event.position,event.pressed,false)
	elif event is InputEventScreenDrag:
		touch(event.index,event.position,true,true)
	elif screen == "layout" and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		controls.pointer(-1,event.position,event.pressed,false)
	elif screen == "layout" and event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		controls.pointer(-1,event.position,true,true)

func touch(index: int, at: Vector2, pressed: bool, dragged: bool) -> void:
	if screen == "battle" and mode == "local":
		for controller in shared_controls:
			controller.pointer(index,at,pressed,dragged)
	else:
		controls.pointer(index,at,pressed,dragged)

func reset_touches() -> void:
	controls.release_all()
	for controller in shared_controls:
		controller.release_all()
	keys = 0
	shared_keys = [0,0]

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_touches()
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if screen == "lobby" or (mode == "network" and screen in ["battle","results"]):
			leave_room()
		else:
			go("menu")

func _physics_process(_delta: float) -> void:
	if screen != "battle":
		return
	if mode == "local":
		for i in 2:
			shared_keys[i] = shared_controls[i].read(i)
		sim.step(shared_keys)
		return
	keys = controls.read()
	if mode == "network":
		net.local_input(keys)
	elif sim != null:
		var cpu_level := mini(2,difficulty+int(arcade_match>=2))
		sim.step([keys,0 if mode=="training" else cpu.decide(sim,cpu_level)])

func _process(delta: float) -> void:
	elapsed += delta
	transition = maxf(0,transition-delta)
	shake = maxf(0,shake-delta*18)
	flash = maxf(0,flash-delta*5)
	if screen == "select":
		countdown -= delta
		if countdown <= 0:
			confirm_pick()
	elif screen == "versus":
		versus -= delta
		if versus <= 0:
			start_match()
	if screen in ["lobby","battle","results"] and (mode == "network" or screen=="lobby"):
		update_network()
	if screen == "battle":
		update_battle(delta)
	if screen == "nearby":
		var rows := PackedStringArray()
		for host: Dictionary in nearby.hosts:
			rows.append("%s:%d:%s" % [host.ip,host.port,host.name])
		var stamp := "|".join(rows)
		if stamp != nearby_stamp:
			nearby_stamp = stamp
			build_ui()
	if nearby.listening:
		nearby.responding = net.hosting and net.view.get("names",[]).size() == 1
	queue_redraw()

func update_network() -> void:
	if net.view.is_empty() or not net.view.active:
		if mode == "network" and screen != "lobby":
			go("lobby")
	if screen == "lobby":
		var stamp := str(net.view)
		if stamp != network_menu_stamp:
			network_menu_stamp = stamp
			build_ui()
	if not net.snapshot.is_empty() and net.snapshot.generation != last_generation:
		last_generation = net.snapshot.generation
		picks = net.view.picks.duplicate()
		stage = net.view.stage
		mode = "network"
		last_impact = 0
		last_phase = ""
		health_display = [100.0,100.0]
		actor_display = [Vector2(205,265),Vector2(435,265)]
		fx.clear()
		go("battle")

func battle_state() -> Dictionary:
	if mode == "network":
		return net.snapshot
	if sim == null:
		return {}
	var actors := []
	for f: Dictionary in sim.fighters:
		actors.append([f.x,f.y,f.face,f.hp,f.energy,f.pose,f.combo,f.guard,f.move,f.age])
	return {"fighters":actors,"clock":sim.clock,"phase":sim.phase,"ticks":sim.ticks,"wins":sim.wins,
		"round_no":sim.round_no,"winner":sim.winner,"impact":sim.impact,"impact_kind":sim.impact_kind,"impact_id":sim.impact_id}

func update_battle(delta: float) -> void:
	var state := battle_state()
	if state.is_empty():
		return
	for i in 2:
		health_display[i] = move_toward(health_display[i],state.fighters[i][3],delta*110)
		var target := Vector2(state.fighters[i][0],state.fighters[i][1])
		actor_display[i] = actor_display[i].lerp(target,minf(1,delta*23)) if mode=="network" and actor_display[i].distance_to(target)<95 else target
	if state.impact_id != last_impact:
		last_impact = state.impact_id
		var kind: int = state.impact_kind
		sound("block" if kind==1 else ("ult" if kind==3 else "hit"))
		if settings.shake:
			shake=4 if kind==3 else 2
		if settings.flash and kind==3:
			flash=.66
		if settings.vibration and OS.has_feature("mobile"):
			Input.vibrate_handheld(23 if kind==3 else 10)
		for j in (18 if settings.particles else 5):
			fx.append([state.impact,Vector2.from_angle(randf()*TAU)*randf_range(40,180),.26,kind])
	if state.phase != last_phase:
		last_phase = state.phase
		if state.phase == "fight" or state.phase == "round":
			sound("fight" if state.phase=="fight" else "ko")
		if state.phase == "over":
			go("results")
	for j in range(fx.size()-1,-1,-1):
		fx[j][0] += fx[j][1]*delta
		fx[j][1].y += delta*320
		fx[j][2] -= delta
		if fx[j][2]<=0:
			fx.remove_at(j)

func text_at(value: String, at: Vector2, size: int, color := CREAM) -> void:
	draw_string(FONT,at+Vector2(1,2),value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,INK)
	draw_string(FONT,at,value,HORIZONTAL_ALIGNMENT_LEFT,-1,size,color)

func centered(value: String, x: float, y: float, size: int, color := CREAM) -> void:
	var width := FONT.get_string_size(value,HORIZONTAL_ALIGNMENT_LEFT,-1,size).x
	text_at(value,Vector2(roundf(x-width/2),y),size,color)

func box(r: Rect2, fill := INK, edge := Color("#505d82")) -> void:
	draw_rect(r,fill)
	draw_rect(r,edge,false,1)

func title(value: String, sub: String) -> void:
	text_at(value,Vector2(34,52),25)
	text_at(sub,Vector2(35,68),9,MUTED)
	draw_line(Vector2(34,73),Vector2(606,73),Color("#505d82"))

func stage_draw(index: int) -> void:
	draw_texture(STAGES[index].sky,Vector2.ZERO)
	var atmosphere: int = STAGES[index].atmosphere
	if settings.graphics and atmosphere in [0,1,3]:
		for i in 6:
			var x := fposmod(i*142+elapsed*(3+i%2*2),780)-120
			var y := 43+i%3*23
			draw_rect(Rect2(x,y,83,4),Color(1,.78,.79,.15))
			draw_rect(Rect2(x+17,y-4,42,4),Color(1,.78,.79,.19))
	draw_texture(STAGES[index].foreground,Vector2.ZERO)
	if not settings.graphics:
		return
	match atmosphere:
		0:
			for i in 20:
				var x := fposmod(i*53+elapsed*(9+i%3),640)
				draw_rect(Rect2(x,235+i%12,11+i%9,1),Color(.8,.8,.95,.24))
			for i in 10:
				var x := 350+i*13
				var y := 236+roundi(sin(elapsed*4+i*1.7)*2)
				draw_rect(Rect2(x,y,6,12),Color("#222640"))
				draw_rect(Rect2(x+1,y-4,4,4),Color("#b87b83"))
		1:
			for i in 24:
				var y := fposmod(i*31+elapsed*(15+i%5*2),250)
				var x := fposmod(i*81+y*.37+sin(y*.08+i)*12,640)
				draw_rect(Rect2(x,y,3,2),Color("#f5a4c6"))
		2:
			for i in 45:
				var y := fposmod(i*23+elapsed*190,294)
				var x := fposmod(i*71-y*.28,640)
				draw_line(Vector2(x,y),Vector2(x-3,y+8),Color(.53,.67,1,.3))
			for i in 18:
				draw_rect(Rect2(20+i*34,254+i%5*6,9+sin(elapsed*7+i)*6,1),Color(1,.33,.65,.37))
		3:
			for i in 22:
				var y := fposmod(i*17+elapsed*55,80)
				draw_rect(Rect2(548+i%11*2-y*.08,158+y,1,4),Color(.8,.9,1,.42))
		4:
			for i in 48:
				var x := fposmod(i*71,640)
				var y := 142+i%4*28+sin(elapsed*5+i)*2
				draw_rect(Rect2(x,y,3,2),Color("#f4a7cd") if i%2 else Color("#9ce7f1"))

func fighter(index: int, at: Vector2, pose: int, face: int, frame: int, scale_factor := 1.0,
		modulate_color := Color.WHITE) -> void:
	var size := 96*scale_factor
	draw_set_transform(at.round(),0,Vector2(face,1))
	draw_texture_rect_region(ROSTER[index].sprite,Rect2(-46*scale_factor,-91*scale_factor,size,size),
		Rect2((frame%4)*96,clampi(pose,0,17)*96,96,96),modulate_color)
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	if not is_instance_valid(panel):
		return
	if screen == "battle":
		draw_battle()
		draw_transition()
		return
	if screen == "menu":
		draw_menu()
		draw_transition()
		return
	stage_draw(stage if screen in ["stage","versus","results"] else 2)
	draw_rect(Rect2(0,0,640,360),Color(.035,.05,.10,.86))
	match screen:
		"difficulty":
			title("ARCADE LADDER","THREE OPPONENTS   /   FIRST TO TWO ROUNDS")
			for i in 3:
				box(Rect2(54+i*179,120,172,98),Color("#202742"))
				text_at(["LEARN THE ROPES","ARCADE STANDARD","TOURNAMENT PACE"][i],Vector2(63+i*179,148),10,GOLD)
		"select","collection":
			draw_selection()
		"stage":
			title(translated("Choose arena").to_upper(),"FIVE STAGES   /   SHARED FIGHTING BOUNDARIES")
			box(Rect2(229,90,373,209),INK,GOLD)
			draw_texture_rect(STAGES[stage].sky,Rect2(231,92,369,205),false)
			draw_texture_rect(STAGES[stage].foreground,Rect2(231,92,369,205),false)
		"settings":
			title("SETTINGS","AUDIO   /   DISPLAY   /   PLAYER")
			for i in 3:
				text_at(["MASTER","MUSIC","EFFECTS"][i],Vector2(40,98+i*34),11,MUTED)
			text_at("NICKNAME",Vector2(40,216),11,MUTED)
		"layout":
			title("TOUCH LAYOUT","DRAG THE STICK OR BUTTONS   /   CHANGES SAVE ON THIS DEVICE")
			text_at("SIZE",Vector2(42,97),11,MUTED)
			text_at("OPACITY",Vector2(42,131),11,MUTED)
			draw_controls()
		"multiplayer":
			title("MULTIPLAYER","TWO PLAYERS   /   PRIVATE MATCHES")
			text_at("LOCAL VERSUS",Vector2(39,109),18,CYAN)
			text_at("ONLINE PRIVATE ROOM",Vector2(334,109),17,GOLD)
			text_at("Same Wi-Fi or phone hotspot",Vector2(39,296),10,MUTED)
			text_at("Requires a hosted Arcade Rivals server",Vector2(334,286),10,MUTED)
			text_at(net.status,Vector2(39,325),10,PINK)
		"manual_lan":
			title("JOIN WI-FI","SAME NETWORK OR PHONE HOTSPOT")
			text_at("Enter the IP shown in your friend's lobby.",Vector2(39,105),11,MUTED)
			text_at(net.status,Vector2(39,228),10,PINK)
		"nearby":
			title("NEARBY GAMES","SAME NETWORK OR PHONE HOTSPOT")
			text_at("Scanning…" if nearby.scanning else nearby.status,Vector2(39,103),11,CYAN)
			text_at("Ask your friend to tap Host nearby game.",Vector2(39,331),11,MUTED)
		"lobby":
			title("PLAYER LOBBY","ROOM  %s" % net.view.get("key","—"))
			for i in 2:
				var ready: Array = net.view.get("ready",[false,false])
				var names: Array = net.view.get("names",[])
				box(Rect2(45+i*282,92,265,57),Color("#212941"))
				text_at("%dP   %s" % [i+1,names[i] if i<names.size() else "Waiting…"],Vector2(55+i*282,114),14,CYAN if i==0 else PINK)
				text_at("READY" if ready[i] else "STANDBY",Vector2(55+i*282,136),10,MUTED)
			text_at(net.status,Vector2(45,275),12,GOLD)
			if net.view.get("key","")=="LAN" and net.hosting:
				var addresses := PackedStringArray()
				for addr: String in IP.get_local_addresses():
					if addr.count(".")==3 and not addr.begins_with("127.") and not addr.begins_with("169.254."):
						addresses.append(addr)
				var hint := "Visible in Find nearby game" if nearby.listening else nearby.status
				text_at(hint,Vector2(45,296),11,CYAN)
				text_at("HOST IP   "+", ".join(addresses),Vector2(45,316),11,MUTED)
			elif net.latency >= 0:
				text_at("PING   %d ms" % net.latency,Vector2(45,297),11,MUTED)
		"versus":
			for i in 2:
				var data = ROSTER[picks[i]]
				var side_x := 37 if i == 0 else 385
				draw_texture_rect(data.portrait,Rect2(side_x,53,218,218),false)
				draw_rect(Rect2(side_x,53,218,218),data.color,false,1)
				fighter(picks[i],Vector2(209 if i==0 else 431,270),0,1 if i==0 else -1,int(elapsed*9),1.42)
			centered("VS",320,179,59,GOLD)
			centered(ROSTER[picks[0]].title.to_upper(),155,297,23)
			centered(ROSTER[picks[1]].title.to_upper(),485,297,23)
			centered(STAGES[stage].title.to_upper(),320,327,13,CYAN)
		"results":
			var state := battle_state()
			if not state.is_empty():
				var winner: int = state.winner
				var local := net.slot if mode=="network" else 0
				var result := "YOU WIN!" if winner==local else "YOU LOSE!"
				if mode == "local":
					result = "PLAYER %d WINS!" % (winner+1)
				centered(result,320,127,48,GOLD if winner==local else PINK)
				centered("%s  %d  /  %d  %s" % [ROSTER[picks[0]].title,state.wins[0],state.wins[1],ROSTER[picks[1]].title],320,168,17)
				centered("ARCADE CLEARED" if mode=="arcade" and winner==0 and arcade_match==2 else STAGES[stage].title.to_upper(),320,195,11,MUTED)
		"help":
			title("HOW TO PLAY","FIRST TO TWO ROUNDS WINS")
			var lines := ["MOVE   A / D or arrows     JUMP   W     CROUCH   S",
				"LIGHT  J     HEAVY  K     KICK  L     GUARD  I",
				"SPECIAL  U (25 energy)     ULTIMATE  O (100 energy)",
				"HOLD CROUCH + SPECIAL for your secondary ability.",
				"DASH   Double-tap a direction or press Shift.",
				"CONTROLLER   D-pad / stick • X Y B attacks • LB guard",
				"A special • RB ultimate • press left stick to dash.",
				"TOUCH   Drag the stick to move, jump or crouch.",
				"Drawn rounds replay. At time-out, higher health wins."]
			for i in lines.size():
				text_at(lines[i],Vector2(40,103+i*24),12,CREAM if i%2==0 else MUTED)
		"credits":
			title("CREDITS","ARCADE RIVALS")
			text_at("Design, code, artwork and audio created for Arcade Rivals.",Vector2(40,117),13)
			text_at("Engine   Godot 4  /  MIT license",Vector2(40,153),12,MUTED)
			text_at("Typeface   DejaVu Sans Mono  /  see assets/fonts/LICENSE.txt",Vector2(40,179),12,MUTED)
			text_at("Original sprite sheets and stage layers are included.",Vector2(40,205),12,MUTED)

	draw_transition()

func draw_transition() -> void:
	if transition > 0:
		draw_rect(Rect2(0,0,640,360),Color(.03,.04,.09,transition*3))

func draw_menu() -> void:
	stage_draw(2)
	draw_rect(Rect2(0,0,640,360),Color(.03,.03,.09,.29))
	draw_rect(Rect2(0,0,219,360),Color(.04,.055,.12,.89))
	draw_line(Vector2(219,0),Vector2(219,360),Color("#46577e"))
	text_at("ARCADE",Vector2(34,65),36,CREAM)
	text_at("RIVALS",Vector2(34,101),36,Color("#ff83a8").lerp(GOLD,(sin(elapsed*2)+1)*.3))
	draw_line(Vector2(37,112),Vector2(195,112),PINK,2)
	fighter(0,Vector2(333,263),[0,0,5,0][int(elapsed*2)%4],1,int(elapsed*8),1.68)
	fighter(1,Vector2(517,263),[0,4,0,7][int(elapsed*2)%4],-1,int(elapsed*8),1.68)
	text_at("AKIRA",Vector2(287,281),11,GOLD)
	text_at("REN",Vector2(518,281),11,CYAN)
	for y in range(0,360,4):
		draw_line(Vector2(220,y),Vector2(640,y),Color(0,0,.08,.11))

func draw_selection() -> void:
	if screen == "collection":
		title("FIGHTER COLLECTION","ROSTER  /  MOVE LIST")
	else:
		title(translated("Choose fighter").to_upper(),"1P  /  %s      2P  /  %s      %02d" %
			[ROSTER[picks[0]].title if selected_side==1 else "SELECTING","SELECTING" if selected_side==1 else "WAITING",ceili(countdown)])
	var data = ROSTER[preview]
	for i in ROSTER.size():
		var mini_card := Rect2(34+i*74,82,69,42)
		draw_texture_rect_region(ROSTER[i].portrait,mini_card,
			portrait_crop(ROSTER[i].portrait,Vector2(.27,.18),Vector2(.62,.38)))
		draw_rect(mini_card,ROSTER[i].color if preview==i else Color("#536085"),false,1)
	box(Rect2(34,168,288,140),Color("#202742"))
	text_at(data.title.to_upper(),Vector2(49,195),25,data.color)
	text_at(data.style,Vector2(50,214),11,MUTED)
	for i in 3:
		text_at(["STR","SPD","DEF"][i],Vector2(51+i*84,239),9,MUTED)
		var metric: float = [data.power/1.25,data.speed/170,1.0-data.armor/5][i]
		draw_rect(Rect2(51+i*84,248,65,5),INK)
		draw_rect(Rect2(51+i*84,248,65*metric,5),data.color)
	var showcase := Rect2(338,82,268,190)
	box(showcase,Color("#151c34"),data.color)
	draw_texture_rect(data.portrait,Rect2(415,83,190,188),false)
	draw_line(Vector2(338,249),Vector2(424,249),data.color,1)
	draw_rect(Rect2(339,250,85,20),Color("#0e142a"))
	fighter(preview,Vector2(383,248),0,1,int(elapsed*9),1.43)
	text_at(["FLAME","THUNDER","EARTH","FROST"][data.element],Vector2(345,263),10,data.color)
	for i in 3:
		text_at(["S  ","▼S ","U  "][i]+data.moves[i],Vector2(53,271+i*13),9,CREAM)
		text_at(data.descriptions[i],Vector2(338,285+i*13),9,MUTED)

func portrait_crop(texture: Texture2D, start: Vector2, extent: Vector2) -> Rect2:
	return Rect2(start*texture.get_size(),extent*texture.get_size())

func draw_controls() -> void:
	if screen == "battle" and mode == "local":
		draw_touch(shared_controls[0],shared_keys[0],CYAN)
		draw_touch(shared_controls[1],shared_keys[1],PINK)
	else:
		draw_touch(controls,keys,CYAN)

func draw_touch(controller: RefCounted, pressed: int, accent: Color) -> void:
	var origin: Vector2 = controller.center(0)
	var base: float = 34.0*controller.size
	var alpha: float = controller.opacity
	var vector: Vector2 = controller.stick
	var knob := origin+vector*base*.67
	draw_circle(origin,base,Color(INK,alpha*.88))
	draw_arc(origin,base,0,TAU,40,Color(accent,alpha),1.5)
	draw_arc(origin,base*.61,0,TAU,32,Color(accent,alpha*.25),1.0)
	for index in 4:
		var ray := Vector2.from_angle(index*PI/2)
		draw_line(origin+ray*(base-6),origin+ray*(base-2),Color(accent,alpha),1.5)
	draw_circle(knob,13.0*controller.size,Color(accent,alpha*.37 if vector.is_zero_approx() else alpha*.75))
	draw_arc(knob,13.0*controller.size,0,TAU,28,Color(accent,alpha),1.5)
	draw_circle(knob,3.0*controller.size,Color(CREAM,alpha))
	for i in range(1,controller.positions.size()):
		var at: Vector2 = controller.center(i)
		var radius: float = 17.0*controller.size
		var active := bool(pressed & (1 << (i+3)))
		var tint := GOLD if i==6 else accent
		draw_circle(at,radius,Color(INK,alpha*.7))
		draw_circle(at,radius,Color(tint,alpha*.58 if active else alpha*.16))
		draw_arc(at,radius,0,TAU,24,Color(tint,alpha),1.25)
		centered(Controls.LABELS[i-1],at.x,at.y+4,12,Color(CREAM,maxf(.45,alpha)))

func draw_battle() -> void:
	var state := battle_state()
	if state.is_empty():
		return
	var shift := Vector2(roundf(sin(elapsed*115)*shake),roundf(cos(elapsed*93)*shake))
	draw_set_transform(shift)
	stage_draw(stage)
	draw_set_transform(Vector2.ZERO)
	for i in 2:
		var f: Array = state.fighters[i]
		var at: Vector2 = actor_display[i]+shift
		draw_set_transform(Vector2(at.x,268),0,Vector2(1,.22))
		draw_circle(Vector2.ZERO,22,Color(.04,.04,.09,.53))
		draw_set_transform(Vector2.ZERO)
		var pose: int = f[5]
		if state.phase=="intro":
			pose=13
		if state.phase in ["round","over"]:
			pose=12 if f[3]==0 else (16 if state.winner==i else 17)
		var frame := int(elapsed*10)%4
		if f[8]>=0:
			var timing: Array = Fight.MOVES[f[8]]
			var recovery: int = maxi(0,f[9]-timing[0]-timing[1])
			frame = 3-clampi(int(recovery*3.0/timing[2]),0,3) if recovery else clampi(f[9]*3/maxi(1,timing[0]),0,3)
		var data = ROSTER[picks[i]]
		var tint: Color = data.color
		if pose==8 and settings.graphics:
			fighter(picks[i],at-Vector2(f[2]*25,0),8,f[2],frame,1,Color(tint,.24))
			fighter(picks[i],at-Vector2(f[2]*13,0),8,f[2],frame,1,Color(tint,.48))
		fighter(picks[i],at,pose,f[2],frame)
		if f[7]>0:
			ElementArt.guard(self,at,tint,data.element==3,f[7])
		var move: int = f[8]
		if move == 3 or move == 4 or (move == 5 and data.secondary_guard == 0):
			var reach: float = data.special_reach
			if move == 4:
				reach = Fight.MOVES[4][4]
			elif move == 5:
				reach = data.secondary_reach
			ElementArt.attack(self,at,f[2],data.element,move,f[9],reach,not settings.flash)
		if pose in [5,6,7] and frame == 3 and settings.graphics:
			var trail := at+Vector2(28*f[2],-44)
			var swing := Vector2(14*f[2],-7 if pose==7 else -3)
			draw_line(trail,trail+swing,Color(tint,.36),2)
		if f[6]>=2:
			centered("COMBO ×%d" % f[6],at.x,at.y-82,14,GOLD)
	for particle: Array in fx:
		var color := CYAN if particle[3]==1 else (PINK if particle[3]==3 else GOLD)
		draw_rect(Rect2(particle[0].round(),Vector2(4,2)),Color(color,clampf(particle[2]*5,0,1)))
	if flash>0:
		draw_rect(Rect2(0,0,640,360),Color(1,.86,.76,flash*.35))
	draw_hud(state)
	if show_touch or mode == "local":
		draw_controls()
	if mode=="training":
		text_at("DMG %d  LAST %d  BEST ×%d" % [sim.damage_done,sim.last_damage,sim.best_combo],Vector2(175,282),10,GOLD)
		var held := PackedStringArray()
		for i in 11:
			if keys & (1<<i):
				held.append(Controls.label(i))
		text_at("INPUT  "+(" · ".join(held) if not held.is_empty() else "—"),Vector2(175,295),9,MUTED)
	if state.phase=="intro":
		if mode=="network" and state.round_no==1 and state.ticks>54:
			centered("%s  VS  %s" % [ROSTER[picks[0]].title.to_upper(),ROSTER[picks[1]].title.to_upper()],320,145,26,GOLD)
			centered(STAGES[stage].title.to_upper(),320,171,12,CYAN)
			return
		var name := "FINAL ROUND" if state.wins==[1,1] else "ROUND %d" % state.round_no
		centered(name if state.ticks>27 else "FIGHT!",320,156,32,GOLD)
	elif state.phase=="round":
		var msg := "DRAW!"
		if state.winner>=0:
			var losing: int = state.fighters[1-state.winner][3]
			msg = "PERFECT!" if losing==0 and state.fighters[state.winner][3]==100 else ("K.O.!" if losing==0 else "TIME UP")
		centered(msg,320,156,34,PINK)

func draw_hud(state: Dictionary) -> void:
	draw_rect(Rect2(0,0,640,63),Color(.04,.06,.13,.83))
	centered(str(ceili(state.clock/60.0)).pad_zeros(2) if mode!="training" else "∞",320,39,31,GOLD)
	for i in 2:
		var data = ROSTER[picks[i]]
		var px := 17 if i==0 else 584
		var x := 61 if i==0 else 369
		var f: Array = state.fighters[i]
		box(Rect2(px,12,39,38),INK,data.color)
		draw_texture_rect_region(data.portrait,Rect2(px+3,14,33,33),
			portrait_crop(data.portrait,Vector2(.21,.10),Vector2(.58,.58)))
		text_at("%dP  %s" % [i+1,data.title.to_upper()],Vector2(x,20),11,data.color)
		box(Rect2(x,24,210,13),INK,Color("#8d6f94"))
		var width := clampf(health_display[i],0,100)*2.06
		draw_rect(Rect2(x+2+(206-width if i else 0),26,width,9),PINK if f[3]<26 else GOLD)
		for j in 2:
			draw_circle(Vector2(x+10+j*11 if i==0 else x+199-j*11,47),3,GOLD if state.wins[i]>j else Color("#55567b"))
		var energy_x := 15 if i==0 else 512
		var bar := Rect2(energy_x,348,113,7)
		box(bar,INK,data.color)
		var fill: Color = data.color
		if f[4]==100:
			fill=fill.lerp(CREAM,(sin(elapsed*11)+1)*.4)
		draw_rect(Rect2(energy_x+1,349,f[4]*1.11,5),fill)
	if mode == "local":
		centered("1P VS 2P",320,57,8,MUTED)
	elif mode=="network":
		centered("HOST" if net.hosting else ("%d ms" % net.latency if net.latency>=0 else "LINK"),320,57,8,MUTED)
