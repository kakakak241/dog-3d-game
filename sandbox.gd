extends Node3D

const HeadModifier = preload("res://head_modifier.gd")
const PORT := 17665
var dog: CharacterBody3D
var visual: Node3D
var head: Node3D
var jaw: Node3D
var tongue: MeshInstance3D
var legs: Array[Node3D] = []
var modifier: HeadModifier
var animator: AnimationPlayer
var chase: Camera3D
var portrait: Camera3D
var status: Label
var model_status := "Fallback model"
var udp := PacketPeerUDP.new()
var packet: Dictionary = {}
var last_packet := -10000
var last_face := -10000
var last_bark_id := -1
var bark_timer := 0.0
var head_angles := Vector3.ZERO
var jaw_angle := 0.0
var tongue_out := false
var gait := 0.0
var heading := 0.0
var bark_audio: AudioStreamPlayer
var worker_pid := -1
var camera_index: SpinBox

func material(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.84
	return m

func mesh(parent: Node3D, geometry: Mesh, p: Vector3, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = geometry
	node.material_override = material(color)
	parent.add_child(node)
	node.position = p
	return node

func box_mesh(parent: Node3D, size: Vector3, p: Vector3, color: Color) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return mesh(parent, b, p, color)

func oval(parent: Node3D, p: Vector3, s: Vector3, color: Color) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	var obj := mesh(parent, sphere, p, color)
	obj.scale = s
	return obj

func wall(size: Vector3, p: Vector3, color: Color) -> void:
	var body := StaticBody3D.new()
	add_child(body)
	body.position = p
	box_mesh(body, size, Vector3.ZERO, color)
	var shape := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	shape.shape = b
	body.add_child(shape)

func _ready() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#283443")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color("#e1e9ff")
	env.environment.ambient_light_energy = 0.65
	add_child(env)
	var light := DirectionalLight3D.new()
	add_child(light)
	light.rotation_degrees = Vector3(-55, -35, 0)
	light.shadow_enabled = true
	wall(Vector3(12,0.2,12), Vector3(0,-0.1,0), Color("#b5aa97"))
	for x in [-6.0,6.0]:
		wall(Vector3(0.2,2.8,12), Vector3(x,1.4,0), Color("#758c9a"))
	for z in [-6.0,6.0]:
		wall(Vector3(12,2.8,0.2), Vector3(0,1.4,z), Color("#758c9a"))
	for i in range(-5,6):
		box_mesh(self, Vector3(0.012,0.003,12),Vector3(i,0.002,0),Color("#a39a89"))
		box_mesh(self, Vector3(12,0.003,0.012),Vector3(0,0.002,i),Color("#a39a89"))
	dog = CharacterBody3D.new()
	add_child(dog)
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.16
	capsule.height = 0.72
	collision.shape = capsule
	dog.add_child(collision)
	collision.rotation.z = 0
	collision.rotation.x = PI/2
	collision.position.y = 0.17
	visual = Node3D.new()
	dog.add_child(visual)
	if not load_dog():
		make_fallback()
	chase = Camera3D.new()
	add_child(chase)
	chase.fov = 62
	chase.current = true
	build_hud()
	build_bark()
	if udp.bind(PORT, "127.0.0.1") != OK:
		push_warning("Tracking UDP port busy")
	update_cameras(1.0)

func load_dog() -> bool:
	var path := "res://assets/dachshund.glb"
	var scene: Node3D
	if ResourceLoader.exists(path):
		var packed = load(path)
		if packed is PackedScene:
			scene = packed.instantiate() as Node3D
	elif FileAccess.file_exists(path):
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		if doc.append_from_file(ProjectSettings.globalize_path(path),state) == OK:
			scene = doc.generate_scene(state) as Node3D
	if scene == null:
		return false
	visual.add_child(scene)
	var sk := find_type(scene,"Skeleton3D") as Skeleton3D
	if sk == null or sk.find_bone("Head") < 0:
		scene.queue_free()
		return false
	animator = find_type(scene,"AnimationPlayer") as AnimationPlayer
	if animator != null:
		for clip in ["Idle", "Walk", "Trot", "Run"]:
			if animator.has_animation(clip):
				animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	modifier = HeadModifier.new()
	sk.add_child(modifier)
	modifier.head_index = sk.find_bone("Head")
	modifier.jaw_index = sk.find_bone("Jaw")
	var attachment := BoneAttachment3D.new()
	sk.add_child(attachment)
	attachment.bone_name = "Head"
	tongue = oval(attachment,Vector3(0,-0.035,0.145),Vector3(0.025,0.018,0.10),Color("#ec7792"))
	tongue.rotation.x = 0.45
	tongue.visible = false
	model_status = "Dachshund GLB"
	return true

func find_type(node: Node, kind: String) -> Node:
	if node.is_class(kind):
		return node
	for child in node.get_children():
		var result := find_type(child,kind)
		if result != null:
			return result
	return null

func make_fallback() -> void:
	var brown := Color("#a45f32")
	var dark := Color("#542d20")
	oval(visual,Vector3(0,0.16,-0.05),Vector3(0.19,0.19,0.50),brown)
	for x in [-0.065,0.065]:
		for z in [-0.22,0.13]:
			var leg := Node3D.new()
			visual.add_child(leg)
			leg.position = Vector3(x,0.14,z)
			oval(leg,Vector3(0,-0.055,0),Vector3(0.065,0.15,0.07),dark)
			legs.append(leg)
	oval(visual,Vector3(0,0.19,-0.32),Vector3(0.045,0.045,0.24),dark).rotation.x = -0.45
	head = Node3D.new()
	visual.add_child(head)
	head.position = Vector3(0,0.28,0.20)
	oval(head,Vector3.ZERO,Vector3(0.15,0.16,0.17),brown)
	oval(head,Vector3(0,-0.025,0.105),Vector3(0.09,0.08,0.19),brown)
	oval(head,Vector3(0,-0.008,0.20),Vector3(0.055,0.045,0.05),Color("#231b19"))
	for x in [-0.077,0.077]:
		oval(head,Vector3(x,-0.025,-0.02),Vector3(0.06,0.18,0.11),dark)
		oval(head,Vector3(x*0.72,0.025,0.065),Vector3(0.025,0.03,0.025),Color("#16171b"))
	jaw = Node3D.new()
	head.add_child(jaw)
	jaw.position = Vector3(0,-0.052,0.045)
	oval(jaw,Vector3(0,-0.006,0.075),Vector3(0.075,0.035,0.15),dark)
	tongue = oval(jaw,Vector3(0,-0.006,0.16),Vector3(0.025,0.018,0.10),Color("#ec7792"))
	tongue.visible = false

func build_hud() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var root := Control.new()
	canvas.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	root.add_child(panel)
	panel.position = Vector2(20,20)
	var content := VBoxContainer.new()
	panel.add_child(content)
	var title := Label.new()
	title.text = "DOG SANDBOX  /  V0.1"
	title.add_theme_font_size_override("font_size",24)
	content.add_child(title)
	var help := Label.new()
	help.text = "W/S move • A/D turn • Shift run\nB bark • T tongue • Esc quit"
	content.add_child(help)
	status = Label.new()
	content.add_child(status)
	var controls := HBoxContainer.new()
	content.add_child(controls)
	camera_index = SpinBox.new()
	camera_index.min_value = 0
	camera_index.max_value = 10
	camera_index.tooltip_text = "Camera index"
	controls.add_child(camera_index)
	var start := Button.new()
	start.text = "Start camera"
	start.pressed.connect(start_tracker)
	controls.add_child(start)
	var stop := Button.new()
	stop.text = "Stop"
	stop.pressed.connect(stop_tracker)
	controls.add_child(stop)
	var frame := PanelContainer.new()
	root.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	frame.offset_left = -340
	frame.offset_top = -268
	frame.offset_right = -20
	frame.offset_bottom = -20
	var col := VBoxContainer.new()
	frame.add_child(col)
	var label := Label.new()
	label.text = "LIVE PORTRAIT"
	col.add_child(label)
	var sub := SubViewportContainer.new()
	sub.custom_minimum_size = Vector2(300,210)
	sub.stretch = true
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(300,210)
	viewport.world_3d = get_world_3d()
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.add_child(viewport)
	portrait = Camera3D.new()
	viewport.add_child(portrait)
	portrait.fov = 45
	portrait.current = true

func start_tracker() -> void:
	if worker_pid > 0 and OS.is_process_running(worker_pid):
		return
	var python := ".venv/Scripts/python.exe" if OS.get_name() == "Windows" else ".venv/bin/python"
	var exe := ProjectSettings.globalize_path("res://" + python)
	var script := ProjectSettings.globalize_path("res://tracker/face_tracker.py")
	if not FileAccess.file_exists(exe) or not FileAccess.file_exists(script):
		status.text = "Run tracker/setup.py first (see README)"
		return
	worker_pid = OS.create_process(exe,PackedStringArray([script,"--camera",str(int(camera_index.value))]))
	last_bark_id = -1
	packet = {}
	last_face = -10000

func stop_tracker() -> void:
	if worker_pid > 0 and OS.is_process_running(worker_pid):
		OS.kill(worker_pid)
	worker_pid = -1
	packet = {}
	last_packet = -10000
	last_face = -10000

func _exit_tree() -> void:
	stop_tracker()

func build_bark() -> void:
	# Short original synthesized placeholder; replace with licensed dog recording.
	var rate := 22050
	var bytes := PackedByteArray()
	bytes.resize(int(rate*0.24)*2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in range(int(bytes.size()/2)):
		var t := float(i)/rate
		var envelope := minf(t*95.0,1.0)*exp(-t*15.0)
		var sample := (sin(TAU*(150.0*t+120.0*t*t))*0.6 + rng.randf_range(-1,1)*0.4)*envelope
		bytes.encode_s16(i*2,int(sample*15000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.data = bytes
	bark_audio = AudioStreamPlayer.new()
	add_child(bark_audio)
	bark_audio.stream = stream
	bark_audio.volume_db = -12

func bark() -> void:
	if bark_timer > 0:
		return
	bark_timer = 0.42
	bark_audio.play()
	if animator != null and animator.has_animation("Bark"):
		animator.play("Bark",0.08)

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_B:
			bark()
		elif event.keycode == KEY_ESCAPE:
			get_tree().quit()

func receive_tracking() -> void:
	while udp.get_available_packet_count() > 0:
		var value = JSON.parse_string(udp.get_packet().get_string_from_utf8())
		if value is Dictionary and value.get("v",0) == 1:
			packet = value
			last_packet = Time.get_ticks_msec()
			if packet.get("face",false):
				last_face = last_packet
			else:
				last_face = -10000
			var bid := int(packet.get("bark_id",0))
			if last_bark_id >= 0 and bid != last_bark_id and bid > 0:
				bark()
			last_bark_id = bid

func _physics_process(dt: float) -> void:
	var turn := float(Input.is_physical_key_pressed(KEY_A))-float(Input.is_physical_key_pressed(KEY_D))
	var forward := float(Input.is_physical_key_pressed(KEY_W))-float(Input.is_physical_key_pressed(KEY_S))
	heading += turn*2.5*dt
	dog.rotation.y = heading
	var speed := 2.2 if Input.is_physical_key_pressed(KEY_SHIFT) else 0.95
	var direction := dog.basis.z * forward
	dog.velocity.x = direction.x * speed
	dog.velocity.z = direction.z * speed
	dog.velocity.y = -0.4 if dog.is_on_floor() else dog.velocity.y-9.8*dt
	dog.move_and_slide()
	bark_timer = maxf(0,bark_timer-dt)
	receive_tracking()
	var fresh := Time.get_ticks_msec()-last_face < 350
	var target := Vector3.ZERO
	var mouth := 0.0
	if fresh:
		target = Vector3(deg_to_rad(clampf(float(packet.get("pitch",0)),-40,40)),deg_to_rad(clampf(float(packet.get("yaw",0)),-55,55)),deg_to_rad(clampf(float(packet.get("roll",0)),-35,35)))
		mouth = clampf(float(packet.get("jaw",0)),0,1)*0.45
	else:
		target = Vector3(float(Input.is_physical_key_pressed(KEY_DOWN))-float(Input.is_physical_key_pressed(KEY_UP)),float(Input.is_physical_key_pressed(KEY_LEFT))-float(Input.is_physical_key_pressed(KEY_RIGHT)),0)*0.40
	tongue_out = (fresh and bool(packet.get("tongue",false))) or Input.is_physical_key_pressed(KEY_T)
	if tongue_out:
		mouth = maxf(mouth,0.20)
	if bark_timer > 0:
		mouth = maxf(mouth,0.55*sin(bark_timer/0.42*PI))
	head_angles = head_angles.lerp(target,1-exp(-dt*13))
	jaw_angle = lerpf(jaw_angle,mouth,1-exp(-dt*15))
	if modifier != null:
		modifier.head_angles = head_angles
		modifier.jaw_open = jaw_angle
	else:
		head.rotation = head_angles
		jaw.rotation.x = jaw_angle
	tongue.visible = tongue_out
	var moving := absf(forward) > 0.1
	if animator != null and bark_timer <= 0:
		var anim := "Idle"
		if moving:
			anim = "Run" if speed > 1.5 else "Walk"
		if animator.has_animation(anim) and (animator.current_animation != anim or not animator.is_playing()):
			animator.play(anim,0.15)
	if modifier == null:
		gait += dt*(12 if speed>1.5 else 7)
		for i in range(legs.size()):
			legs[i].rotation.x = sin(gait+PI*(i%2))*0.4 if moving else 0.0
	update_cameras(dt)
	var connection := "OFFLINE / keyboard fallback"
	if Time.get_ticks_msec()-last_packet < 800:
		connection = "LIVE" if fresh else "No face"
	status.text = "%s | %s\nTongue: %s | Mic: %s\nCalibrate in tracker window: C / 1 / 2" % [model_status,connection,"OUT" if tongue_out else "IN",str(packet.get("mic","off"))]

func update_cameras(dt: float) -> void:
	var desired := dog.position + dog.basis*Vector3(0,1.05,-1.85)
	# Keep camera inside empty room.
	desired.x = clampf(desired.x,-5.72,5.72)
	desired.z = clampf(desired.z,-5.72,5.72)
	chase.position = chase.position.lerp(desired,1-exp(-dt*9))
	chase.look_at(dog.position + Vector3(0,0.32,0))
	portrait.position = dog.position+dog.basis*Vector3(0.10,0.38,0.69)
	portrait.look_at(dog.position+dog.basis*Vector3(0,0.28,0.23))
