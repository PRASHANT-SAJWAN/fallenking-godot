extends CanvasLayer
## All 2D interface: title/loading/pause menus, HUD (hotbar, hearts, mana, xp, minimap,
## clock, messages), Terraria-style inventory with equipment, trash, chest and crafting,
## the zoomable world map and the (placeholder) skill tree.

const SLOT := 50
const GAP := 4
const PANEL_BG := Color(0.09, 0.11, 0.24, 0.86)
const PANEL_EDGE := Color(0.36, 0.44, 0.85)

var main
var root: Control
var font: Font
var title: Control
var seed_edit: LineEdit
var continue_btn: Button
var loading: Control
var loading_label: Label
var loading_bar: ProgressBar
var hud: Control
var overlay: Control
var hot_slots: Array = []
var bag: Control
var bag_slots: Array = []
var equip_box: Control
var chest_box: Control
var chest_slots: Array = []
var craft_box: Control
var craft_grid: GridContainer
var craft_title: Label
var item_label: Label
var minimap: TextureRect
var clock: Label
var msgs: VBoxContainer
var map_panel: Control
var map_view: Control
var globe: GlobeView
var map_legend: Label
var skills: Control
var pause: Control
var inv_open := false
var hover: Variant = null
var popups: Array = []
var _craft_t := 0.0
var _stations := {}


# ================================================================= slot widget
class Slot extends Control:
	var ui
	var kind := "inv"
	var idx := 0
	var recipe: Variant = null
	var label := ""

	func _init(u, k: String, i: int, lbl := "") -> void:
		ui = u
		kind = k
		idx = i
		label = lbl
		custom_minimum_size = Vector2(50, 50)
		size = custom_minimum_size
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_entered.connect(func(): ui.hover = self)
		mouse_exited.connect(func():
			if ui.hover == self:
				ui.hover = null)

	func item() -> Variant:
		if recipe:
			return {"id": recipe["out"], "n": recipe["n"]}
		return Game.get_slot(kind, idx)

	func _draw() -> void:
		var selected := kind == "inv" and idx == Game.sel
		var bg := Color(0.13, 0.17, 0.36, 0.82)
		var edge := Color(0.32, 0.4, 0.8, 0.95)
		if kind == "equip":
			bg = Color(0.2, 0.14, 0.3, 0.85)
		if kind == "trash":
			bg = Color(0.25, 0.12, 0.14, 0.85)
		if kind == "chest":
			bg = Color(0.26, 0.18, 0.1, 0.85)
			edge = Color(0.7, 0.5, 0.3)
		if recipe:
			var ok: bool = Game.can_craft(recipe)
			bg = Color(0.12, 0.26, 0.18, 0.88) if ok else Color(0.12, 0.13, 0.2, 0.7)
			edge = Color(0.45, 0.85, 0.5) if ok else Color(0.3, 0.32, 0.45)
		if selected:
			edge = Color(1.0, 0.85, 0.35)
		draw_rect(Rect2(Vector2.ZERO, size), bg)
		draw_rect(Rect2(Vector2.ZERO, size), edge, false, 3.0 if selected else 2.0)
		var it = item()
		if it:
			var a := 1.0 if (recipe == null or Game.can_craft(recipe)) else 0.45
			draw_texture_rect(Data.icon(it["id"]), Rect2(Vector2(4, 4), size - Vector2(8, 8)), false, Color(1, 1, 1, a))
			if it["n"] > 1:
				var s := str(it["n"])
				draw_string_outline(ui.font, Vector2(5, size.y - 5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0))
				draw_string(ui.font, Vector2(5, size.y - 5), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1))
		elif label != "":
			draw_string(ui.font, Vector2(0, size.y / 2 + 5), label, HORIZONTAL_ALIGNMENT_CENTER, size.x, 12, Color(1, 1, 1, 0.35))
		if kind == "inv" and idx < 10:
			draw_string(ui.font, Vector2(4, 13), str((idx + 1) % 10), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.55))

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if recipe:
				if Game.craft(recipe):
					ui.main.fx.burst(ui.main.player.global_position + Vector3(0, 1.2, 0), Color(1, 0.9, 0.5), 8, 2.5)
			else:
				Game.click_slot(kind, idx, ev.button_index == MOUSE_BUTTON_RIGHT, ev.shift_pressed)
			accept_event()


# ================================================================= map view
class MapView extends Control:
	var ui
	var zoom := 0.8
	var center := Vector2(Data.W / 2, Data.H / 2)
	var dragging := false

	func _draw() -> void:
		var w = ui.main.world
		if w == null:
			return
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.05, 0.1))
		var origin := size / 2 - center * zoom
		draw_texture_rect(w.map_tex, Rect2(origin, Vector2(Data.W, Data.H) * zoom), false)
		draw_rect(Rect2(origin, Vector2(Data.W, Data.H) * zoom), Color(0.6, 0.5, 0.3), false, 2.0)
		for lr in w.gen.lairs:
			ui.draw_boss_pin(self, origin + Vector2(lr["x"], lr["z"]) * zoom, lr["boss"], Game.bosses.has("%d" % lr["b"]), 1.0)
		for r in w.gen.structs:
			if r["k"] == "waystone":
				var p: Vector2 = origin + Vector2(r["x"] + 0.5, r["z"] + 0.5) * zoom
				var pts := PackedVector2Array([p + Vector2(0, -8), p + Vector2(6, 0), p + Vector2(0, 8), p + Vector2(-6, 0)])
				draw_colored_polygon(pts, Color(0.35, 0.75, 1.0))
				draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.05, 0.1, 0.2), 1.5)
		for t in w.gen.towns:
			var p: Vector2 = origin + Vector2(t["x"], t["z"]) * zoom
			var fs := 13 if zoom < 2 else 16
			draw_string_outline(ui.font, p + Vector2(10, -8), t["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.9))
			draw_string(ui.font, p + Vector2(10, -8), t["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 0.92, 0.7))
		var sp: Vector2 = origin + Game.spawn_point * zoom
		draw_rect(Rect2(sp - Vector2(5, 5), Vector2(10, 10)), Color(0.95, 0.85, 0.4))
		draw_rect(Rect2(sp - Vector2(5, 5), Vector2(10, 10)), Color(0.2, 0.1, 0), false, 1.5)
		var pl = ui.main.player
		var pp: Vector2 = origin + pl.p2() * zoom
		ui.draw_heading(self, pp, pl.facing, ui.view_dir(), 1.2)
		var mp := get_local_mouse_position()
		var tile := ((mp - origin) / zoom).floor()
		if tile.x >= 0 and tile.y >= 0 and tile.x < Data.W and tile.y < Data.H:
			var info := "%s · %s  (%d, %d)" % [Data.BIOMES[w.biome_at(tile.x, tile.y)]["name"], Data.TER_NAMES[w.ter_at(int(tile.x), int(tile.y))], tile.x, tile.y]
			draw_string_outline(ui.font, mp + Vector2(16, 24), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0))
			draw_string(ui.font, mp + Vector2(16, 24), info, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1))

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton:
			if ev.pressed and ev.button_index == MOUSE_BUTTON_WHEEL_DOWN and zoom <= 0.85:
				ui.flat_to_globe(center)
				accept_event()
				return
			if ev.pressed and ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var before: Vector2 = (ev.position - size / 2) / zoom + center
				zoom = clampf(zoom * (1.2 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.2), 0.5, 14.0)
				center = before - (ev.position - size / 2) / zoom
			elif ev.button_index == MOUSE_BUTTON_LEFT:
				dragging = ev.pressed
			accept_event()
		elif ev is InputEventMouseMotion and dragging:
			center -= ev.relative / zoom
			accept_event()


# ================================================================= setup
func setup(m) -> void:
	main = m
	layer = 10
	font = ThemeDB.fallback_font
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := Theme.new()
	th.default_font_size = 17
	root.theme = th
	add_child(root)
	_build_hud()
	_build_inventory()
	_build_map()
	_build_skills()
	_build_pause()
	_build_title()
	_build_loading()
	Game.inv_changed.connect(_refresh_slots)
	Game.stats_changed.connect(_refresh_slots)
	show_title()


func _label(text: String, size := 17, col := Color.WHITE, outline := 5) -> Label:
	var l := Label.new()
	l.text = text
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = col
	ls.outline_size = outline
	ls.outline_color = Color(0, 0, 0, 0.85)
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _panel(r: Rect2) -> Panel:
	var p := Panel.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = PANEL_BG
	sb.border_color = PANEL_EDGE
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	sb.shadow_size = 6
	sb.shadow_color = Color(0, 0, 0, 0.35)
	p.add_theme_stylebox_override("panel", sb)
	p.position = r.position
	p.size = r.size
	return p


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 46)
	b.add_theme_font_size_override("font_size", 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.16, 0.12, 0.2)
	sb.border_color = Color(0.75, 0.2, 0.22)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	var sh := sb.duplicate()
	sh.bg_color = Color(0.35, 0.1, 0.14)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sh)
	b.add_theme_stylebox_override("pressed", sh)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.pressed.connect(cb)
	return b


func _build_hud() -> void:
	hud = Control.new()
	hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(hud)
	for i in 10:
		var s := Slot.new(self, "inv", i)
		s.position = Vector2(20 + i * (SLOT + GAP), 20)
		hud.add_child(s)
		hot_slots.append(s)
	item_label = _label("", 18, Color(1, 0.95, 0.8))
	item_label.position = Vector2(22, 20 + SLOT + 4)
	hud.add_child(item_label)
	var right := Control.new()
	right.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(right)
	var mm_frame := _panel(Rect2(-250, 112, 230, 230))
	mm_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right.add_child(mm_frame)
	minimap = TextureRect.new()
	minimap.position = Vector2(7, 7)
	minimap.size = Vector2(216, 216)
	minimap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	minimap.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm_frame.add_child(minimap)
	clock = _label("", 16, Color(0.95, 0.92, 0.85))
	clock.position = Vector2(-250, 346)
	clock.size = Vector2(230, 24)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right.add_child(clock)
	msgs = VBoxContainer.new()
	msgs.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	msgs.position = Vector2(20, -260)
	msgs.size = Vector2(700, 240)
	msgs.alignment = BoxContainer.ALIGNMENT_END
	msgs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(msgs)
	var hint := _label("WASD move · Mouse look · LMB attack (facing) · hold RMB aim, LMB fire · Space dodge · F/E interact · wheel zoom · I pack · M map · K skills · H heal · Esc menu", 13, Color(1, 1, 1, 0.55), 4)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(20, -26)
	hud.add_child(hint)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_overlay)
	hud.add_child(overlay)


func _build_inventory() -> void:
	bag = Control.new()
	bag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(bag)
	hud.move_child(bag, 0)
	var bg := _panel(Rect2(10, 10, 10 * (SLOT + GAP) + 16, 5 * (SLOT + GAP) + 16))
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bag.add_child(bg)
	for i in range(10, Game.INV_SIZE):
		var s := Slot.new(self, "inv", i)
		var r := i / 10
		s.position = Vector2(20 + (i % 10) * (SLOT + GAP), 20 + r * (SLOT + GAP))
		bag.add_child(s)
		bag_slots.append(s)
	var tr := Slot.new(self, "trash", 0, "Trash")
	tr.position = Vector2(20 + 10 * (SLOT + GAP) + 12, 20 + 4 * (SLOT + GAP))
	bag.add_child(tr)
	bag_slots.append(tr)
	equip_box = Control.new()
	equip_box.position = Vector2(20 + 10 * (SLOT + GAP) + 12, 20)
	bag.add_child(equip_box)
	var ebg := _panel(Rect2(-6, -10, SLOT * 2 + GAP + 12, 4 * (SLOT + GAP) - 4 + 16))
	ebg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	equip_box.add_child(ebg)
	var labels := ["Head", "Body", "Legs", "Acc", "Acc"]
	for i in 5:
		var s := Slot.new(self, "equip", i, labels[i])
		s.position = Vector2(0 if i < 3 else SLOT + GAP, (i if i < 3 else i - 3) * (SLOT + GAP))
		equip_box.add_child(s)
		bag_slots.append(s)
	var def_label := _label("", 15, Color(0.8, 0.85, 1))
	def_label.name = "Def"
	def_label.position = Vector2(SLOT + GAP, 2 * (SLOT + GAP) + 10)
	equip_box.add_child(def_label)
	chest_box = Control.new()
	chest_box.position = Vector2(20, 20 + 5 * (SLOT + GAP) + 20)
	bag.add_child(chest_box)
	var cbg := _panel(Rect2(-10, -30, 10 * (SLOT + GAP) + 16, 3 * (SLOT + GAP) + 40))
	cbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chest_box.add_child(cbg)
	var ct := _label("Chest  (shift-click moves stacks)", 15, Color(1, 0.85, 0.6))
	ct.position = Vector2(0, -26)
	chest_box.add_child(ct)
	for i in Game.CHEST_SIZE:
		var s := Slot.new(self, "chest", i)
		s.position = Vector2((i % 10) * (SLOT + GAP), (i / 10) * (SLOT + GAP))
		chest_box.add_child(s)
		chest_slots.append(s)
	craft_box = Control.new()
	bag.add_child(craft_box)
	var kbg := _panel(Rect2(-10, -34, 8 * (SLOT + GAP) + 30, 3 * (SLOT + GAP) + 50))
	kbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	craft_box.add_child(kbg)
	craft_title = _label("Crafting", 16, Color(1, 0.9, 0.55))
	craft_title.position = Vector2(0, -30)
	craft_box.add_child(craft_title)
	var sc := ScrollContainer.new()
	sc.size = Vector2(8 * (SLOT + GAP) + 14, 3 * (SLOT + GAP))
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	craft_box.add_child(sc)
	craft_grid = GridContainer.new()
	craft_grid.columns = 8
	craft_grid.add_theme_constant_override("h_separation", GAP)
	craft_grid.add_theme_constant_override("v_separation", GAP)
	sc.add_child(craft_grid)
	bag.visible = false


func _build_map() -> void:
	map_panel = Control.new()
	map_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(map_panel)
	map_view = MapView.new()
	map_view.ui = self
	map_view.set_anchors_preset(Control.PRESET_FULL_RECT)
	map_view.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	map_panel.add_child(map_view)
	map_view.visible = false
	globe = GlobeView.new()
	globe.ui = self
	globe.set_anchors_preset(Control.PRESET_FULL_RECT)
	globe.zoom_into.connect(_globe_to_flat)
	map_panel.add_child(globe)
	var head := _label("World Map", 28, Color(1, 0.9, 0.6))
	head.position = Vector2(30, 20)
	map_panel.add_child(head)
	map_legend = _label("", 14, Color(1, 1, 1, 0.8))
	map_legend.position = Vector2(30, 62)
	map_panel.add_child(map_legend)
	_set_map_legend(true)
	map_panel.visible = false


func _build_skills() -> void:
	skills = Control.new()
	skills.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(skills)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	skills.add_child(dim)
	var p := _panel(Rect2(0, 0, 820, 560))
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.position = Vector2(-410, -280)
	skills.add_child(p)
	var t := _label("Skill Tree", 30, Color(1, 0.85, 0.4))
	t.name = "Title"
	t.position = Vector2(30, 18)
	p.add_child(t)
	var info := _label("", 17)
	info.name = "Info"
	info.position = Vector2(30, 64)
	p.add_child(info)
	var tree := Control.new()
	tree.position = Vector2(0, 110)
	tree.size = Vector2(820, 380)
	tree.draw.connect(func():
		var names := ["Warrior", "Ranger", "Mage"]
		var cols := [Color(0.9, 0.3, 0.3), Color(0.4, 0.85, 0.4), Color(0.5, 0.6, 1.0)]
		for b in 3:
			var x := 140 + b * 270
			tree.draw_string(font, Vector2(x - 60, 20), names[b], HORIZONTAL_ALIGNMENT_CENTER, 120, 20, cols[b])
			for k in 4:
				var y := 70 + k * 80
				if k < 3:
					tree.draw_line(Vector2(x, y), Vector2(x, y + 80), Color(1, 1, 1, 0.2), 3)
				if k == 1:
					tree.draw_line(Vector2(x, y), Vector2(x + (60 if b < 2 else -60), y + 40), Color(1, 1, 1, 0.12), 2)
				tree.draw_circle(Vector2(x, y), 24, Color(0.08, 0.09, 0.16))
				tree.draw_arc(Vector2(x, y), 24, 0, TAU, 32, cols[b].darkened(0.4), 3)
				tree.draw_string(font, Vector2(x - 20, y + 8), "?", HORIZONTAL_ALIGNMENT_CENTER, 40, 22, Color(1, 1, 1, 0.4)))
	p.add_child(tree)
	var note := _label("Skills are not designed yet. Points you earn now are saved for when they are.   (K to close)", 15, Color(1, 1, 1, 0.65))
	note.position = Vector2(30, 515)
	p.add_child(note)
	skills.visible = false


func _build_pause() -> void:
	pause = Control.new()
	pause.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(pause)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause.add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-130, -140)
	box.add_theme_constant_override("separation", 12)
	pause.add_child(box)
	box.add_child(_label("Paused", 34, Color(1, 0.85, 0.5)))
	box.add_child(_button("Resume", func(): pause.visible = false))
	box.add_child(_button("Save", func(): Game.save_game()))
	box.add_child(_button("Save and quit to title", func():
		pause.visible = false
		main.quit_to_title()))
	pause.visible = false


func _build_title() -> void:
	title = Control.new()
	title.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(title)
	var bg := TextureRect.new()
	var gt := GradientTexture2D.new()
	var g := Gradient.new()
	g.set_color(0, Color(0.16, 0.05, 0.08))
	g.set_color(1, Color(0.02, 0.03, 0.07))
	gt.gradient = g
	gt.fill_from = Vector2(0.5, 0)
	gt.fill_to = Vector2(0.5, 1)
	bg.texture = gt
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	title.add_child(bg)
	var knight := TextureRect.new()
	var kt := AtlasTexture.new()
	kt.atlas = Data.atlases["chars"]["tex"]
	kt.region = Data.rect("chars", "knight_down_0")
	knight.texture = kt
	knight.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	knight.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	knight.size = Vector2(24, 32) * 7
	knight.set_anchors_preset(Control.PRESET_CENTER)
	knight.position = Vector2(-84, -330)
	title.add_child(knight)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.position = Vector2(-200, -90)
	box.custom_minimum_size = Vector2(400, 0)
	box.add_theme_constant_override("separation", 12)
	title.add_child(box)
	var t := _label("THE FALLEN KING", 54, Color(0.95, 0.25, 0.25), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var st := _label("Open World", 22, Color(1, 0.85, 0.6))
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(st)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	row.add_child(_label("World seed ", 17))
	seed_edit = LineEdit.new()
	seed_edit.custom_minimum_size = Vector2(150, 36)
	seed_edit.placeholder_text = "random"
	row.add_child(seed_edit)
	var b1 := _button("New world", func():
		var s := seed_edit.text.strip_edges()
		var v := s.hash() & 0xffffff if s != "" and not s.is_valid_int() else (int(s) if s != "" else randi() % 1000000)
		main.start_new(v))
	var bc := CenterContainer.new()
	bc.add_child(b1)
	box.add_child(bc)
	continue_btn = _button("Continue", func(): main.continue_game())
	var cc := CenterContainer.new()
	cc.add_child(continue_btn)
	box.add_child(cc)
	var ac := CenterContainer.new()
	ac.add_child(_button("Boss Arena (playtest)", func(): main.start_arena()))
	box.add_child(ac)
	var qc := CenterContainer.new()
	qc.add_child(_button("Quit", func(): get_tree().quit()))
	box.add_child(qc)


func _build_loading() -> void:
	loading = Control.new()
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(loading)
	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.03, 0.06)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	loading.add_child(bg)
	loading_label = _label("", 24, Color(1, 0.85, 0.6))
	loading_label.set_anchors_preset(Control.PRESET_CENTER)
	loading_label.position = Vector2(-300, -50)
	loading_label.size = Vector2(600, 30)
	loading_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading.add_child(loading_label)
	loading_bar = ProgressBar.new()
	loading_bar.set_anchors_preset(Control.PRESET_CENTER)
	loading_bar.position = Vector2(-250, 0)
	loading_bar.size = Vector2(500, 20)
	loading_bar.max_value = 1.0
	loading_bar.show_percentage = false
	loading.add_child(loading_bar)
	loading.visible = false


# ================================================================= state changes
func show_title() -> void:
	title.visible = true
	loading.visible = false
	hud.visible = false
	map_panel.visible = false
	skills.visible = false
	pause.visible = false
	continue_btn.disabled = not Game.has_save()


func show_loading() -> void:
	title.visible = false
	loading.visible = true


func set_loading(t: String, p: float) -> void:
	loading_label.text = t + "..."
	loading_bar.value = p


func on_game_start() -> void:
	loading.visible = false
	title.visible = false
	hud.visible = true
	minimap.texture = AtlasTexture.new()
	minimap.texture.atlas = main.world.map_tex
	map_view.center = main.player.p2()
	_refresh_slots()


func is_paused() -> bool:
	return pause.visible


func map_open() -> bool:
	return map_panel.visible


func any_panel_open() -> bool:
	return inv_open or map_panel.visible or skills.visible or pause.visible


func typing() -> bool:
	return seed_edit.has_focus()


func pointer_on_ui() -> bool:
	if map_panel.visible or skills.visible or pause.visible:
		return true
	var c := root.get_viewport().gui_get_hovered_control()
	return c != null and c.mouse_filter == Control.MOUSE_FILTER_STOP


func on_escape() -> void:
	if map_panel.visible:
		map_panel.visible = false
	elif skills.visible:
		skills.visible = false
	elif inv_open:
		toggle_inventory()
	else:
		pause.visible = not pause.visible


func toggle_inventory() -> void:
	if inv_open:
		inv_open = false
		Game.return_cursor()
		Game.open_chest = ""
		bag.visible = false
		_refresh_slots()
	else:
		open_inventory(false)


func open_inventory(chest: bool) -> void:
	inv_open = true
	if not chest:
		Game.open_chest = ""
	bag.visible = true
	chest_box.visible = Game.open_chest != ""
	craft_box.position = Vector2(30, (chest_box.position.y + 3 * (SLOT + GAP) + 60) if chest_box.visible else (20 + 5 * (SLOT + GAP) + 56))
	_rebuild_crafting()
	_refresh_slots()


func toggle_map() -> void:
	map_panel.visible = not map_panel.visible
	if map_panel.visible:
		globe.set_map(main.world.map_tex)
		globe.open_at(main.player.p2())
		globe.visible = true
		map_view.visible = false
		_set_map_legend(true)


func _set_map_legend(is_globe: bool) -> void:
	if is_globe:
		map_legend.text = "Drag to spin the planet · Wheel zoom (keep zooming in for the detailed map) · Space find yourself · M / Esc close\nRed pin: you   Blue diamonds: waystones (fast travel coming later)"
	else:
		map_legend.text = "Wheel zoom (zoom out for the planet) · Drag pan · Space centre on you · M / Esc close\nRed arrow: you   Gold square: spawn point   Blue diamonds: waystones"


func _globe_to_flat(t: Vector2) -> void:
	globe.visible = false
	map_view.visible = true
	map_view.center = t
	map_view.zoom = 2.5
	_set_map_legend(false)


func flat_to_globe(t: Vector2) -> void:
	map_view.visible = false
	globe.visible = true
	globe.focus(t, true)
	globe.dist = GlobeView.D_MIN + 0.4
	globe.dist_target = globe.dist
	_set_map_legend(true)


func toggle_skills() -> void:
	skills.visible = not skills.visible


var banner := {"t": 99.0, "title": "", "sub": ""}


## Big centred title when the knight enters a region (or fells a boss).
func region_banner(title: String, sub: String) -> void:
	banner = {"t": 0.0, "title": title, "sub": sub}


func _draw_banner() -> void:
	var t: float = banner["t"]
	if t > 4.0:
		return
	var a := clampf(t / 0.5, 0.0, 1.0) * clampf((4.0 - t) / 0.8, 0.0, 1.0)
	var vs := overlay.get_viewport_rect().size
	var y := vs.y * 0.24
	var w := 620.0
	overlay.draw_rect(Rect2(vs.x / 2 - w / 2, y - 42, w, 76), Color(0.02, 0.03, 0.06, 0.45 * a))
	overlay.draw_line(Vector2(vs.x / 2 - w / 2 + 40, y + 6), Vector2(vs.x / 2 + w / 2 - 40, y + 6), Color(1, 0.85, 0.5, 0.6 * a), 1.5)
	overlay.draw_string_outline(font, Vector2(vs.x / 2 - w / 2, y - 4), banner["title"], HORIZONTAL_ALIGNMENT_CENTER, w, 34, 6, Color(0, 0, 0, a))
	overlay.draw_string(font, Vector2(vs.x / 2 - w / 2, y - 4), banner["title"], HORIZONTAL_ALIGNMENT_CENTER, w, 34, Color(1, 0.92, 0.72, a))
	overlay.draw_string_outline(font, Vector2(vs.x / 2 - w / 2, y + 26), banner["sub"], HORIZONTAL_ALIGNMENT_CENTER, w, 16, 4, Color(0, 0, 0, a))
	overlay.draw_string(font, Vector2(vs.x / 2 - w / 2, y + 26), banner["sub"], HORIZONTAL_ALIGNMENT_CENTER, w, 16, Color(0.85, 0.88, 0.95, a))


## Boss health bar across the top while a boss is awake and close.
func _draw_boss_bar() -> void:
	var e = main.boss_e
	if e == null or not is_instance_valid(e) or e.dead or e.p2().distance_to(main.player.p2()) > 34.0:
		return
	var vs := overlay.get_viewport_rect().size
	var w := 560.0
	var x := vs.x / 2 - w / 2
	var y := 118.0
	var f: float = clampf(e.hp / e.max_hp, 0.0, 1.0)
	overlay.draw_string_outline(font, Vector2(x, y - 8), e.boss_name, HORIZONTAL_ALIGNMENT_CENTER, w, 20, 5, Color(0, 0, 0))
	overlay.draw_string(font, Vector2(x, y - 8), e.boss_name, HORIZONTAL_ALIGNMENT_CENTER, w, 20, Color(1, 0.75, 0.6))
	overlay.draw_rect(Rect2(x - 3, y - 3, w + 6, 18), Color(0.02, 0.02, 0.03, 0.9))
	overlay.draw_rect(Rect2(x, y, w * f, 12), Color(0.78, 0.12, 0.14))
	overlay.draw_rect(Rect2(x, y, w * f, 4), Color(1, 0.45, 0.4, 0.6))
	if e.stun_t > 0.0:
		overlay.draw_string_outline(font, Vector2(x, y + 32), "STUNNED", HORIZONTAL_ALIGNMENT_CENTER, w, 14, 4, Color(0, 0, 0))
		overlay.draw_string(font, Vector2(x, y + 32), "STUNNED", HORIZONTAL_ALIGNMENT_CENTER, w, 14, Color(1, 0.9, 0.3))


## Player marker for every map: a faint wedge for where the camera looks and a red
## arrow for where the knight faces. Directions are map-space (x right, y down).
func draw_heading(c: CanvasItem, p: Vector2, facing: Vector2, view: Vector2, s := 1.0) -> void:
	if view.length() > 0.01:
		var va := view.angle()
		var cone := PackedVector2Array([p])
		for k in 9:
			cone.append(p + Vector2.from_angle(va - 0.5 + k * 0.125) * 34.0 * s)
		c.draw_colored_polygon(cone, Color(1, 1, 1, 0.16))
	var f := facing.normalized() if facing.length() > 0.01 else Vector2(0, -1)
	var side := Vector2(-f.y, f.x)
	var tip := p + f * 13.0 * s
	var pts := PackedVector2Array([tip, p - f * 7.0 * s + side * 8.0 * s, p - f * 3.0 * s, p - f * 7.0 * s - side * 8.0 * s])
	c.draw_colored_polygon(pts, Color(0.95, 0.15, 0.15))
	c.draw_polyline(pts + PackedVector2Array([tip]), Color(1, 1, 1), 2.0 * s)


## Ground direction the camera looks along.
func view_dir() -> Vector2:
	return Vector2(-sin(Data.cam_yaw), -cos(Data.cam_yaw))


## Lair marker for the maps: a red horned skull, greyed once its boss is slain.
func draw_boss_pin(c: CanvasItem, p: Vector2, name_: String, dead: bool, a: float) -> void:
	var col := Color(0.5, 0.5, 0.5, a) if dead else Color(0.92, 0.2, 0.2, a)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, -5), p + Vector2(-11, -13), p + Vector2(-4, -8)]), col)
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(7, -5), p + Vector2(11, -13), p + Vector2(4, -8)]), col)
	c.draw_circle(p, 8.0, Color(0, 0, 0, 0.8 * a))
	c.draw_circle(p, 6.5, col)
	c.draw_circle(p + Vector2(-2.5, -1), 1.8, Color(0, 0, 0, a))
	c.draw_circle(p + Vector2(2.5, -1), 1.8, Color(0, 0, 0, a))
	var label := name_ + (" (slain)" if dead else "")
	c.draw_string_outline(font, p + Vector2(12, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.9 * a))
	c.draw_string(font, p + Vector2(12, 5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 0.7, 0.65, a))


func message(t: String, col := Color.WHITE) -> void:
	var l := _label(t, 17, col)
	msgs.add_child(l)
	while msgs.get_child_count() > 7:
		msgs.get_child(0).queue_free()
		msgs.remove_child(msgs.get_child(0))
	var tw := create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.5)
	tw.tween_callback(l.queue_free)


func add_popup(pos: Vector3, text: String, col: Color) -> void:
	popups.append({"p": pos, "t": 0.0, "text": text, "c": col})


func _refresh_slots() -> void:
	for s in hot_slots:
		s.queue_redraw()
	for s in bag_slots:
		s.queue_redraw()
	for s in chest_slots:
		s.queue_redraw()
	for s in craft_grid.get_children():
		s.queue_redraw()
	var id := Game.selected_id()
	item_label.text = Data.item_name(id) if id != "" and not inv_open else ""
	if id != "":
		item_label.label_settings.font_color = Data.RARITY_COL[Data.ITEMS[id]["rarity"]]
	var dl = equip_box.get_node_or_null("Def")
	if dl:
		dl.text = "Defense %d" % Game.defense()


func _rebuild_crafting() -> void:
	if main.player == null:
		return
	_stations = Game.stations_near(main.player.global_position)
	for c in craft_grid.get_children():
		c.queue_free()
	var list := []
	for r in Data.RECIPES:
		if _stations.has(r["at"]):
			list.append(r)
	list.sort_custom(func(a, b): return int(Game.can_craft(a)) > int(Game.can_craft(b)))
	for r in list:
		var s := Slot.new(self, "recipe", 0)
		s.recipe = r
		craft_grid.add_child(s)
	var names := []
	for k in _stations:
		if k != "":
			names.append(k.capitalize())
	craft_title.text = "Crafting  -  near: " + (", ".join(names) if names.size() > 0 else "nothing (build a workbench)")


# ================================================================= per-frame
func _process(dt: float) -> void:
	banner["t"] = banner["t"] + dt
	if not hud.visible or main.world == null:
		return
	var pl = main.player
	if minimap.texture:
		var c: Vector2 = pl.p2()
		(minimap.texture as AtlasTexture).region = Rect2(c - Vector2(80, 80), Vector2(160, 160))
	var hrs := fposmod(Game.time * 24.0 + 6.0, 24.0)
	clock.text = "Day %d  ·  %02d:%02d  ·  %s" % [Game.day, int(hrs), int(fmod(hrs, 1.0) * 60), Data.TER_NAMES[main.world.ter_at(floori(pl.position.x), floori(pl.position.z))]]
	if inv_open:
		_craft_t -= dt
		if _craft_t <= 0:
			_craft_t = 0.6
			var st := Game.stations_near(pl.global_position)
			if st.keys() != _stations.keys():
				_rebuild_crafting()
	for p in popups:
		p["t"] += dt
	popups = popups.filter(func(p): return p["t"] < 1.1)
	if skills.visible:
		var info: Label = skills.get_child(1).get_node("Info")
		info.text = "Level %d   ·   %d / %d xp   ·   Unspent skill points: %d   ·   Kills: %d" % [Game.level, Game.xp, Game.xp_needed(), Game.skill_points, Game.kills]
	if map_panel.visible:
		if Input.is_key_pressed(KEY_SPACE):
			map_view.center = pl.p2()
			globe.focus(pl.p2())
		map_view.queue_redraw()
	overlay.queue_redraw()


func _draw_overlay() -> void:
	var cam: Camera3D = main.cam
	var pl = main.player
	if pl == null:
		return
	var vs := overlay.size
	# floating numbers
	for p in popups:
		var wp: Vector3 = p["p"] + Vector3(0, p["t"] * 1.2, 0)
		if cam.is_position_behind(wp):
			continue
		var sp := cam.unproject_position(wp)
		var a := clampf(1.6 - p["t"] * 1.5, 0.0, 1.0)
		var c: Color = p["c"]
		c.a = a
		var fs := 22 if p["text"].length() < 5 else 17
		overlay.draw_string_outline(font, sp - Vector2(80, 0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 160, fs, 5, Color(0, 0, 0, a))
		overlay.draw_string(font, sp - Vector2(80, 0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 160, fs, c)
	# enemy health bars
	for e in main.hittables():
		if e.hp_bar_t > 0 and e.hp < e.max_hp:
			var sp := cam.unproject_position(e.global_position + Vector3(0, -0.15, 0))
			var w := 40.0
			overlay.draw_rect(Rect2(sp + Vector2(-w / 2 - 1, 5), Vector2(w + 2, 7)), Color(0, 0, 0, 0.75))
			var f := clampf(e.hp / e.max_hp, 0, 1)
			overlay.draw_rect(Rect2(sp + Vector2(-w / 2, 6), Vector2(w * f, 5)), Color(1, 0.25, 0.25).lerp(Color(0.35, 1, 0.35), f))
	# hearts, mana, xp (top right)
	var fx_tex: Texture2D = Data.atlases["fx"]["tex"]
	var hr := Data.rect("fx", "heart")
	var hearts := int(ceil(pl.max_hp / 20.0))
	var x0 := vs.x - 20 - 10 * 26
	overlay.draw_string_outline(font, Vector2(x0, 28), "Life %d/%d" % [ceili(pl.hp), int(pl.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0))
	overlay.draw_string(font, Vector2(x0, 28), "Life %d/%d" % [ceili(pl.hp), int(pl.max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 1, 1))
	for i in hearts:
		var p := Vector2(x0 + (i % 10) * 26, 36 + (i / 10) * 24)
		var fill := clampf((pl.hp - i * 20.0) / 20.0, 0.0, 1.0)
		overlay.draw_texture_rect_region(fx_tex, Rect2(p, Vector2(22, 20)), hr, Color(0.25, 0.1, 0.14, 0.85))
		if fill > 0:
			var s := 0.55 + 0.45 * fill
			var sz := Vector2(22, 20) * s
			overlay.draw_texture_rect_region(fx_tex, Rect2(p + (Vector2(22, 20) - sz) / 2, sz), hr)
	var my := 36 + ((hearts - 1) / 10 + 1) * 24 + 4
	var mf := clampf(pl.mana / Game.max_mana(), 0, 1)
	overlay.draw_rect(Rect2(x0, my, 254, 10), Color(0, 0, 0, 0.6))
	overlay.draw_rect(Rect2(x0 + 1, my + 1, 252 * mf, 8), Color(0.3, 0.5, 1.0))
	var xf := float(Game.xp) / Game.xp_needed()
	overlay.draw_rect(Rect2(x0, my + 14, 254, 8), Color(0, 0, 0, 0.6))
	overlay.draw_rect(Rect2(x0 + 1, my + 15, 252 * xf, 6), Color(0.95, 0.8, 0.3))
	var lv := "Lv %d" % Game.level + ("   +%d skill pt (K)" % Game.skill_points if Game.skill_points > 0 else "")
	overlay.draw_string_outline(font, Vector2(x0, my + 40), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0))
	overlay.draw_string(font, Vector2(x0, my + 40), lv, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 0.9, 0.5))
	# minimap marker
	var mm_rect := minimap.get_global_rect()
	var mc := mm_rect.get_center()
	draw_heading(overlay, mc, pl.facing, view_dir(), 0.85)
	# interaction prompt
	var it: Dictionary = main.interact_target
	if not it.is_empty() and not pl.dead:
		var sp := cam.unproject_position(pl.global_position + Vector3(0, 2.9, 0))
		var txt: String = "[F] " + it["text"]
		overlay.draw_string_outline(font, sp - Vector2(150, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, 300, 17, 5, Color(0, 0, 0, 0.9))
		overlay.draw_string(font, sp - Vector2(150, 0), txt, HORIZONTAL_ALIGNMENT_CENTER, 300, 17, Color(1, 0.95, 0.7))
	if pl.dead:
		var t := "You were slain  -  %d" % ceili(pl.respawn_t)
		overlay.draw_string_outline(font, Vector2(0, vs.y * 0.4), t, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 40, 8, Color(0, 0, 0))
		overlay.draw_string(font, Vector2(0, vs.y * 0.4), t, HORIZONTAL_ALIGNMENT_CENTER, vs.x, 40, Color(0.9, 0.2, 0.2))
	# cursor item and tooltip
	var mp := overlay.get_local_mouse_position()
	# aim crosshair (right mouse held); the mouse is captured in play, so it moves this instead
	if main.placing() and not any_panel_open() and not pointer_on_ui():
		var k: String = Data.ITEMS[Game.selected_id()]["place"]
		var lt: String = ("Click to build " + Data.STRUCTS[k]["name"]) if main.place_ok_now else "Can't build here"
		var lc := Color(0.7, 1, 0.7) if main.place_ok_now else Color(1, 0.55, 0.5)
		overlay.draw_string_outline(font, mp + Vector2(18, 30), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.9))
		overlay.draw_string(font, mp + Vector2(18, 30), lt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, lc)
	# stunned enemies: little stars circling over their heads
	var tm := Time.get_ticks_msec() / 1000.0
	for e in main.enemies:
		if is_instance_valid(e) and not e.dead and e.stun_t > 0.0:
			var top := cam.unproject_position(e.global_position + Vector3(0, e.hit_height() + 0.25, 0))
			for k in 3:
				var ang := tm * 6.0 + k * TAU / 3.0
				var sp := top + Vector2(cos(ang) * 14.0, sin(ang) * 5.0)
				overlay.draw_circle(sp, 3.2, Color(0, 0, 0, 0.6))
				overlay.draw_circle(sp, 2.2, Color(1, 0.9, 0.3))
	_draw_shield_icon(pl)
	_draw_boss_bar()
	_draw_banner()
	if pl.aiming and not pl.dead:
		mp = main.crosshair
		_draw_hitbox(cam)
		_draw_crosshair(mp, pl)
	if Game.cursor:
		overlay.draw_texture_rect(Data.icon(Game.cursor["id"]), Rect2(mp + Vector2(10, 10), Vector2(40, 40)), false)
		if Game.cursor["n"] > 1:
			overlay.draw_string_outline(font, mp + Vector2(12, 50), str(Game.cursor["n"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0))
			overlay.draw_string(font, mp + Vector2(12, 50), str(Game.cursor["n"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1))
	elif hover and is_instance_valid(hover) and hover.is_visible_in_tree():
		var item = hover.item()
		if item:
			_tooltip(mp + Vector2(18, 18), item["id"], hover.recipe)


# Forcefield button next to the hotbar: glows while active, sweeps while recharging.
func _draw_shield_icon(pl) -> void:
	var c := Vector2(590, 44)
	var R := 21.0
	var ready: bool = pl.shield_cd <= 0.0 and not pl.blocking
	var col := Color(0.45, 0.72, 1.0)
	if pl.blocking:
		col = Color(1.0, 0.85, 0.4) if pl.block_t < pl.PARRY_WINDOW else Color(0.6, 0.85, 1.0)
	overlay.draw_circle(c, R + 2, Color(0.04, 0.05, 0.12, 0.85))
	overlay.draw_circle(c, R, Color(col.r, col.g, col.b, 0.22 if ready or pl.blocking else 0.08))
	if pl.blocking:
		var f: float = pl.shield_t / pl.SHIELD_TIME
		overlay.draw_arc(c, R - 2, -PI / 2, -PI / 2 + TAU * f, 32, col, 4.0)
	elif pl.shield_cd > 0.0:
		var f2: float = 1.0 - pl.shield_cd / pl.SHIELD_CD
		overlay.draw_arc(c, R - 2, -PI / 2, -PI / 2 + TAU * f2, 32, Color(0.5, 0.55, 0.7), 3.0)
	else:
		overlay.draw_arc(c, R - 2, 0, TAU, 32, col, 2.0)
	# shield glyph
	var g := PackedVector2Array([c + Vector2(-9, -10), c + Vector2(9, -10), c + Vector2(8, 2), c + Vector2(0, 11), c + Vector2(-8, 2)])
	overlay.draw_colored_polygon(g, col if ready or pl.blocking else Color(0.35, 0.38, 0.48))
	overlay.draw_polyline(g + PackedVector2Array([g[0]]), Color(0, 0, 0, 0.7), 1.5)
	if pl.shield_cd > 0.0 and not pl.blocking:
		var t := "%.1f" % pl.shield_cd
		overlay.draw_string_outline(font, c + Vector2(-20, 6), t, HORIZONTAL_ALIGNMENT_CENTER, 40, 15, 4, Color(0, 0, 0))
		overlay.draw_string(font, c + Vector2(-20, 6), t, HORIZONTAL_ALIGNMENT_CENTER, 40, 15, Color(1, 1, 1))
	overlay.draw_string_outline(font, c + Vector2(-24, R + 16), "RMB", HORIZONTAL_ALIGNMENT_CENTER, 48, 11, 3, Color(0, 0, 0))
	overlay.draw_string(font, c + Vector2(-24, R + 16), "RMB", HORIZONTAL_ALIGNMENT_CENTER, 48, 11, Color(1, 1, 1, 0.7))


# Corner brackets around the 3D hit box of the creature under the crosshair.
func _draw_hitbox(cam: Camera3D) -> void:
	var e = main.aim_target
	if e == null or not is_instance_valid(e) or e.dead:
		return
	var box: AABB = e.hit_aabb()
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for i in 8:
		var sp := cam.unproject_position(box.get_endpoint(i))
		lo = lo.min(sp)
		hi = hi.max(sp)
	lo -= Vector2(4, 4)
	hi += Vector2(4, 4)
	var c := Color(1, 0.25, 0.22)
	var L := minf(12.0, (hi.x - lo.x) * 0.3)
	for corner in [[lo, Vector2(1, 1)], [Vector2(hi.x, lo.y), Vector2(-1, 1)], [hi, Vector2(-1, -1)], [Vector2(lo.x, hi.y), Vector2(1, -1)]]:
		var p: Vector2 = corner[0]
		var d: Vector2 = corner[1]
		for pass_i in 2:
			var w := 4.0 if pass_i == 0 else 2.0
			var col := Color(0, 0, 0, 0.7) if pass_i == 0 else c
			overlay.draw_line(p, p + Vector2(d.x * L, 0), col, w)
			overlay.draw_line(p, p + Vector2(0, d.y * L), col, w)
	# health strip and name above the box
	var f: float = clampf(e.hp / e.max_hp, 0.0, 1.0)
	var bw := maxf(40.0, hi.x - lo.x)
	var bx := (lo.x + hi.x) / 2.0 - bw / 2.0
	overlay.draw_rect(Rect2(bx - 1, lo.y - 11, bw + 2, 6), Color(0, 0, 0, 0.75))
	overlay.draw_rect(Rect2(bx, lo.y - 10, bw * f, 4), Color(1, 0.3, 0.25))
	var nm: String = (Data.ENEMIES if Data.ENEMIES.has(e.get("type")) else Data.ANIMALS).get(e.get("type"), {}).get("name", "")
	if nm != "":
		overlay.draw_string_outline(font, Vector2(bx - 40, lo.y - 15), nm, HORIZONTAL_ALIGNMENT_CENTER, bw + 80, 13, 4, Color(0, 0, 0, 0.85))
		overlay.draw_string(font, Vector2(bx - 40, lo.y - 15), nm, HORIZONTAL_ALIGNMENT_CENTER, bw + 80, 13, Color(1, 0.85, 0.8))


# Gun-style crosshair: four ticks around a dot. The gap is the current aim error, so it
# opens while moving, after shots and dodges, and closes as you hold still.
func _draw_crosshair(mp: Vector2, pl) -> void:
	var s: float = pl.spread
	var on_target: bool = main.aim_target != null
	var col := Color(1.0, 0.62, 0.28).lerp(Color(0.62, 1.0, 0.6), 1.0 - s)
	if on_target:
		col = Color(1, 0.32, 0.28)
	var gap := 5.0 + s * 34.0
	var tick := 9.0 + s * 4.0
	if s > 0.05:
		overlay.draw_arc(mp, gap + tick * 0.5, 0, TAU, 40, Color(col.r, col.g, col.b, 0.18 * s), 1.5)
	for v in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		overlay.draw_line(mp + v * gap, mp + v * (gap + tick), Color(0, 0, 0, 0.75), 4.0)
		overlay.draw_line(mp + v * gap, mp + v * (gap + tick), col, 2.0)
	overlay.draw_circle(mp, 2.6, Color(0, 0, 0, 0.75))
	overlay.draw_circle(mp, 1.6, col if s > 0.1 else Color(1, 1, 1))


func _tooltip(at: Vector2, id: String, recipe) -> void:
	var d: Dictionary = Data.ITEMS[id]
	var lines: Array = [[d["name"], Data.RARITY_COL[d["rarity"]], 18]]
	for l in Data.item_desc(id).split("\n"):
		if l != "":
			lines.append([l, Color(0.9, 0.9, 0.95), 15])
	if recipe:
		lines.append(["Requires:", Color(1, 0.85, 0.5), 15])
		for need in recipe["need"]:
			var have := Game.count(need)
			lines.append(["  %s  %d/%d" % [Data.item_name(need), have, recipe["need"][need]], Color(0.6, 1, 0.6) if have >= recipe["need"][need] else Color(1, 0.5, 0.5), 15])
		if recipe["at"] != "":
			lines.append(["  at a " + Data.STRUCTS[recipe["at"]]["name"], Color(0.8, 0.8, 1), 14])
	var w := 0.0
	for l in lines:
		w = maxf(w, font.get_string_size(l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[2]).x)
	var h := lines.size() * 21 + 12
	if at.x + w + 24 > overlay.size.x:
		at.x = overlay.size.x - w - 24
	if at.y + h > overlay.size.y:
		at.y = overlay.size.y - h
	overlay.draw_rect(Rect2(at, Vector2(w + 20, h)), Color(0.05, 0.06, 0.14, 0.94))
	overlay.draw_rect(Rect2(at, Vector2(w + 20, h)), PANEL_EDGE, false, 2.0)
	var y := at.y + 22
	for l in lines:
		overlay.draw_string(font, Vector2(at.x + 10, y), l[0], HORIZONTAL_ALIGNMENT_LEFT, -1, l[2], l[1])
		y += 21
