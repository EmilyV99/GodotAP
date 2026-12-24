@tool class_name BaseConsole extends Control

@export_group("Nodes")
@export var scroll_cont: ScrollContainer
@export var parts_cont: VBoxContainer
@export_group("")
@export var spacing: int :
	set(val):
		spacing = val
		if parts_cont:
			parts_cont.add_theme_constant_override(&"separation", spacing)
	get:
		if not parts_cont:
			return spacing
		return parts_cont.get_theme_constant(&"separation")
@export var scroll_to_bottom_on_new_message: bool = false
## Maximum number of elements that can be in the parts container. Setting to 0 disables this.
@export var max_parts: int = 1000

static var console_label_fonts: FontStorage

## The console's base writer.
var writer: ConsoleWriter = make_console_writer(self)

class ConsoleWriter:
	## The root console.
	var console: BaseConsole
	## The target container nodes are added to.
	var target: Control
	## The last control added.
	var last_added: Control
	## The last added control casted into a label. This may return null on extended classes.
	var last_label: ConsoleLabel:
		get:
			if last_added is ConsoleLabel:
				return last_added
			return null
	## The text of the last label added.
	var last_text: String:
		get: return _get_last_label_text()
	var bold: bool
	var italic: bool
	var underline: bool

	signal node_added(node: Control)

	func _add_to_target(node: Control) -> Control:
		last_added = node
		if target is BaseConsole or target is ConsoleFoldableContainer:
			return target.add(node)
		if target is ConsoleHFlow:
			target.add_text_split(node)
			return node
		target.add_child(node)
		return node
	
	## Make a new ConsoleWriter attached to a console and a target. See `BaseConsole.make_console_writer`.
	static func make(_console: BaseConsole, _target: Control = null) -> ConsoleWriter:
		var part := ConsoleWriter.new()
		part.console = _console
		part.target = _target if _target else _console
		return part

	## Print the node into the console.
	func add(node: Control) -> ConsoleWriter:
		_add_to_target(node)
		node_added.emit(node)
		return self

	## Print nothing into the console, clearing context of previously added parts.
	func add_nil() -> ConsoleWriter:
		last_added = null
		return self

	## Add container into the console. Returns a new ConsoleWriter with container as the new target.
	func add_container(node: Control) -> ConsoleWriter:
		return make(console, _add_to_target(node))
	
	## Print text into the console.
	func add_text(text: String, ttip := "", col := AP.ComplexColor.NIL) -> ConsoleWriter:
		add(ConsoleLabel.make_text(text, ttip, col))
		return self

	## Add text onto the last label if applicable, otherwise add new label
	func append_text(text: String) -> ConsoleWriter:
		if last_label:
			last_label.text += text
			if target is ConsoleHFlow:
				target.last_text += text
			return self
		return add_text(text)
		
	## Print location into the console
	func add_location(id: int, data: DataCache) -> ConsoleWriter:
		return add(ConsoleLabel.make_location(id, data))
	## Print item into the console
	func add_item(id: int, flags: int, data: DataCache) -> ConsoleWriter:
		return add(ConsoleLabel.make_item(id, flags, data))
	## Print network item into the console
	func add_item_from_network_item(item: NetworkItem) -> ConsoleWriter:
		if item: return add(item.output())
		return add_nil()
	## Print player into the console
	func add_player(id: int) -> ConsoleWriter:
		return add(ConsoleLabel.make_player(id))
	## Print player into the console
	func add_player_from_network_player(player: NetworkPlayer) -> ConsoleWriter:
		if player:
			return add(player.output())
		return add_nil()

	static func _make_spacing(space: Vector2) -> Control:
		var part = Control.new()
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		part.custom_minimum_size = space
		return part

	## Add spacing into the console.
	func add_header_spacing(vspace: float = -0.5) -> ConsoleWriter:
		if vspace < 0:
			vspace = console.get_line_height() * abs(vspace)
		return add(_make_spacing(Vector2(0,vspace)))

	## Add an empty control
	func add_blank() -> ConsoleWriter:
		var part := Control.new()
		part.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return add(part)

	## Add indented container into the console.
	func add_indented_container(indent: int) -> ConsoleWriter:
		var node := MarginContainer.new()
		node.add_theme_constant_override(&"margin_left", indent)
		node.add_theme_constant_override(&"margin_right", 0)
		node.add_theme_constant_override(&"margin_top", 0)
		node.add_theme_constant_override(&"margin_bottom", 0)
		return add_container(node)
	
	## Print indented block of text into the console.
	func add_indented_block(s: String, indent: float) -> ConsoleWriter:
		var root := VBoxContainer.new()
		root.theme_type_variation = "Console_VBox"
		var container: VBoxContainer
		var spl = s.split("\n")
		var indent_depth: int = -1
		for line in spl:
			var sz: int = line.length()
			line = line.lstrip("\t")
			sz -= line.length()
			if sz != indent_depth:
				container = VBoxContainer.new()
				var margin := MarginContainer.new()
				margin.add_child(container)
				margin.add_theme_constant_override(&"margin_left", ceili(indent * sz))
				margin.add_theme_constant_override(&"margin_top", 0)
				margin.add_theme_constant_override(&"margin_right", 0)
				margin.add_theme_constant_override(&"margin_bottom", 0)
				indent_depth = sz
				root.add_child(margin)

			container.add_child(ConsoleLabel.make_text(line, ""))
		return add(root)

	## Print json into the console.
	func add_json(json: Variant, indent: int, dictionary_key: Variant = null) -> ConsoleWriter:
		var prepend_str: String = "\"%s\": " % dictionary_key if dictionary_key != null else ""
		if json is Array:
			if json.size():
				var folder_writer := add_foldable_container(prepend_str + "[")
				var vbox_writer := folder_writer.add_indented_container(indent).add_vbox_container()
				(vbox_writer.target as VBoxContainer).theme_type_variation = "Console_VBox"
				for v: Variant in json:
					vbox_writer.add_json(v, indent)
				var folder := folder_writer.target as ConsoleFoldableContainer
				folder.add_tail("]", true)
				folder.show_text = " (Expand)"
				folder.hide_text = " (Collapse)"
				folder.fold(false)
			else:
				add_text(prepend_str + "[]")
		elif json is Dictionary:
			if json.size():
				var folder_writer := add_foldable_container(prepend_str + "{")
				var vbox_writer := folder_writer.add_indented_container(indent).add_vbox_container()
				(vbox_writer.target as VBoxContainer).theme_type_variation = "Console_VBox"
				for k: String in json.keys():
					vbox_writer.add_json(json[k], indent, k)
				var folder := folder_writer.target as ConsoleFoldableContainer
				folder.add_tail("}", true)
				folder.show_text = " (Expand)"
				folder.hide_text = " (Collapse)"
				folder.fold(false)
			else:
				add_text(prepend_str + "{}")
		else:
			add_text(prepend_str + str(json))
		return self

	## Add foldable container into the console. Returns new ConsoleWriter with container as the new target.
	func add_foldable_container(text: String, ttip := "", color := AP.ComplexColor.NIL) -> ConsoleWriter:
		return add_container(ConsoleFoldableContainer.make(text, ttip, color))

	## Add flowbox container into the console. Returns new ConsoleWriter with container as the new target.
	func add_text_container() -> ConsoleWriter:
		return add_container(ConsoleHFlow.new())

	## Add grid container into the console. Returns new ConsoleWriter with container as the new target.
	func add_grid_container(columns: int, separation: int = -1) -> ConsoleWriter:
		var grid: GridContainer = GridContainer.new()
		grid.columns = columns
		if separation >= 0:
			grid.add_theme_constant_override(&"h_separation", separation)
		return add_container(grid)

	## Add vbox container into the console. Returns new ConsoleWriter with container as the new target.
	func add_vbox_container() -> ConsoleWriter:
		return add_container(VBoxContainer.new())

	## Set to make bold text
	func push_bold(val: bool = true, single: bool = true) -> ConsoleWriter:
		bold = val
		_connect_apply_fn(_apply_bold, val, single)
		return self
	## Overridible - Apply bold to node
	func _apply_bold(node: Control) -> void:
		if node is ConsoleLabel:
			node.bold = true
	## Set to make italic text
	func push_italic(val: bool = true, single: bool = true) -> ConsoleWriter:
		italic = val
		_connect_apply_fn(_apply_italic, val, single)
		return self
	## Overridible - Apply italic to node
	func _apply_italic(node: Control) -> void:
		if node is ConsoleLabel:
			node.italic = true
	## Set to make underline text
	func push_underline(val: bool = true, single: bool = true) -> ConsoleWriter:
		underline = val
		_connect_apply_fn(_apply_underline, val, single)
		return self
	## Overridible - Apply underline to node
	func _apply_underline(_node: Control) -> void:
		pass
	
	func _connect_apply_fn(fn: Callable, val: bool, single: bool) -> void:
		if val:
			node_added.connect(fn, CONNECT_REFERENCE_COUNTED | (CONNECT_ONE_SHOT if single else 0))
		elif node_added.is_connected(fn):
			node_added.disconnect(fn)

	## Do extra steps when done building a text container. Override `_finalize` to control what is done here.
	func finalize() -> ConsoleWriter:
		_finalize()
		return self

	## Overridible - Get the text of the last part added.
	func _get_last_label_text() -> String:
		if target is ConsoleHFlow:
			return target.last_text
		if last_label:
			return last_label.text
		return ""

	## Overridible - Actions done when finalized is called.
	func _finalize() -> void:
		if target and target.get_child_count() == 0:
			target.queue_free()

## Create a console writer for a container, or the console itself if null.
func make_console_writer(target: Control = null) -> ConsoleWriter:
	return ConsoleWriter.make(self, target)

func pop_dropdown(target: Control) -> VBoxContainer:
	var parent_window := get_window()
	var window := Window.new()
	window.min_size = Vector2.ZERO
	window.reset_size()
	window.transient = true
	window.exclusive = true
	window.unresizable = true
	window.borderless = true
	window.popup_window = true
	window.visible = false
	window.focus_exited.connect(window.queue_free)
	window.close_requested.connect(window.queue_free)
	parent_window.close_requested.connect(window.queue_free)
	var vbox := VBoxContainer.new()
	var resize_window: Callable = func():
		var hb := target.get_rect()
		window.size.x = roundi(hb.size.x)
		window.size.y = ceili(vbox.size.y)
		var vbwid := ceili(vbox.size.x)
		var diff := 0
		if window.size.x < vbwid:
			diff = vbwid - window.size.x
			window.size.x = vbwid
		window.position.x = roundi(global_position.x + hb.position.x)
		window.position.y = roundi(global_position.y + hb.position.y + hb.size.y)
		if diff:
			if window.position.x > parent_window.size.x / 2.0:
				window.position.x = max(0, window.position.x - diff)
			if window.position.x + window.size.x > parent_window.size.x:
				var diff2 = (window.position.x + window.size.x) - parent_window.size.x
				window.position.x = max(0, window.position.x - diff2)

		if not window.visible: window.visible = true
	target.resized.connect(resize_window)
	window.add_child(vbox)
	window.ready.connect(resize_window)
	window.tree_exiting.connect(target.resized.disconnect.bind(resize_window))
	add_child.call_deferred(window) # Defer adding it, to allow caller to add things to the vbox
	vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	return vbox

func add(part: Control) -> Control:
	if not part: return
	parts_cont.add_child(part)
	if max_parts > 0:
		# Remove excess elements
		var num_to_queue_free: int = parts_cont.get_child_count() - max_parts
		if num_to_queue_free > 0:
			for i: int in range(num_to_queue_free):
				parts_cont.get_child(i).queue_free()
	queue_redraw()
	return part

func get_line_height() -> float:
	var font_size: int = get_theme_font_size(&"font_size", "ConsoleLabel")
	var fonts: Array[Font]
	fonts.append(console_label_fonts.base_font)
	fonts.append(console_label_fonts.bold_font)
	fonts.append(console_label_fonts.italic_font)
	fonts.append(console_label_fonts.bold_italic_font)
	var h := 0.0
	for f in fonts:
		h = maxf(h,f.get_height(font_size))
	return h

var is_max_scroll := false

func _ready():
	theme_changed.connect(queue_redraw)
	if Engine.is_editor_hint():
		writer.add_text("Test Font\n")
		writer.push_bold().add_text("Bold Font\n")
		writer.push_italic().add_text("Italic Font\n")
		writer.push_bold().push_italic().add_text("BoldItalic Font\n")
		return
	if parts_cont:
		parts_cont.child_entered_tree.connect(_on_new_message)
	resized.connect(_resize_scroll_to_bottom)

func _on_new_message(_node: Node) -> void:
	if scroll_to_bottom_on_new_message:
		_resize_scroll_to_bottom()
		
func _resize_scroll_to_bottom() -> void:
	# Check if at max scroll before size changes
	var bar := scroll_cont.get_v_scroll_bar()
	if bar.value < bar.max_value - scroll_cont.size.y:
		return
	# There's a lot of size calculation happening here so wait a frame
	var process_frame := get_tree().process_frame
	if not process_frame.is_connected(scroll_bottom):
		process_frame.connect(scroll_bottom, CONNECT_ONE_SHOT)

func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		if not console_label_fonts:
			console_label_fonts = FontStorage.new(get_theme_font(&"font", "ConsoleLabel"))
		else:
			console_label_fonts.populate(get_theme_font(&"font", "ConsoleLabel"))

func _get_mouse_pos() -> Vector2:
	return get_viewport().get_mouse_position() - global_position + Util.MOUSE_OFFSET

func scroll_bottom() -> void:
	var bar := scroll_cont.get_v_scroll_bar()
	bar.value = bar.max_value
func scroll_top() -> void:
	scroll_cont.scroll_vertical = 0
func scroll_by_abs(amnt: float) -> void:
	scroll_cont.scroll_vertical += roundi(amnt)
func _gui_input(event):
	if Engine.is_editor_hint(): return
	if event is InputEventKey:
		if event.pressed:
			match event.keycode:
				KEY_HOME:
					scroll_top()
				KEY_END:
					scroll_bottom()
				KEY_UP:
					scroll_by_abs(-get_line_height())
				KEY_DOWN:
					scroll_by_abs(get_line_height())
				KEY_PAGEUP:
					scroll_by_abs(-size.y)
				KEY_PAGEDOWN:
					scroll_by_abs(size.y)
				_:
					return
			accept_event()

func queue_locked_redraw() -> void:
	is_max_scroll = false
	queue_redraw()

func close() -> void:
	if Engine.is_editor_hint(): return
	var p = self
	while p and not p is ConsoleWindowContainer:
		p = p.get_parent()
	if p:
		p.close()

func clear() -> void:
	for part in parts_cont.get_children():
		part.queue_free()
	queue_redraw()

func printjson_command(json: Dictionary) -> String:
	var s := ""
	var output_data := false
	var pre_space := false
	var post_space := false
	var text_writer := writer.add_text_container()
	match json.get("type"):
		"Chat":
			var msg = json.get("message","")
			text_writer.add_player(json["slot"])
			text_writer.append_text(": ")
			var name_part := text_writer.last_text
			if not msg.is_empty():
				text_writer.add_text(msg)
				s += name_part + msg
		"CommandResult", "AdminCommandResult", "Goal", "Release", "Collect", "Tutorial":
			pre_space = true
			post_space = true
			output_data = true
		"Countdown":
			if int(json["countdown"]) == 0:
				post_space = true
			output_data = true
		"ItemSend", "ItemCheat":
			if not Archipelago.AP_HIDE_NONLOCAL_ITEMSENDS:
				output_data = true
			elif int(json["receiving"]) == Archipelago.conn.player_id:
				output_data = true
			else:
				var ni := NetworkItem.from(json["item"], true)
				if ni.src_player_id == Archipelago.conn.player_id:
					output_data = true
		"Hint":
			if int(json["receiving"]) == Archipelago.conn.player_id:
				output_data = true
			else:
				var ni := NetworkItem.from(json["item"], true)
				if ni.src_player_id == Archipelago.conn.player_id:
					output_data = true
		"Join", "Part":
			var data: Array = json["data"]
			var elem: Dictionary = data.pop_front()
			var plyr: NetworkPlayer = Archipelago.conn.get_player(json["slot"])
			var spl := (elem["text"] as String).split(plyr.get_name(), true, 1)
			if spl.size() == 2:
				elem["text"] = spl[0]
				s += printjson_out([elem], text_writer)
				text_writer.add_player_from_network_player(plyr)
				s += text_writer.last_text
				elem["text"] = spl[1]
				s += printjson_out([elem], text_writer)
				s += printjson_out(data, text_writer)
			else: output_data = true
		_:
			output_data = true
	text_writer.finalize()
	if pre_space and output_data:
		writer.add_header_spacing()
	if output_data:
		text_writer = writer.add_text_container()
		s += printjson_out(json["data"], text_writer)
		text_writer.finalize()
	if post_space and output_data:
		writer.add_header_spacing()
	return s


func printjson_out(elems: Array, target_writer: ConsoleWriter) -> String:
	var s := ""
	for elem in elems:
		var txt: String = elem["text"]
		if txt.is_empty():
			continue
		match elem.get("type", "text"):
			"hint_status":
				var stat = elem["hint_status"] as NetworkHint.Status
				var stat_name: String = NetworkHint.status_names.get(stat, "(unknown)")
				var color: AP.RichColor = NetworkHint.status_colors.get(stat, AP.RichColor.RED)

				target_writer.add_text(txt, stat_name, AP.ComplexColor.as_rich(color))
			"player_name":
				target_writer.add_text(txt, "Arbitrary Player Name", AP.ComplexColor.as_special(AP.SpecialColor.ANY_PLAYER))
			"item_name":
				target_writer.add_text(txt, "Arbitrary Item Name", AP.ComplexColor.as_special(AP.SpecialColor.ITEM))
			"location_name":
				target_writer.add_text(txt, "Arbitrary Location Name", AP.ComplexColor.as_special(AP.SpecialColor.LOCATION))
			"entrance_name":
				target_writer.add_text(txt, "Arbitrary Entrance Name", AP.ComplexColor.as_special(AP.SpecialColor.LOCATION))
			"player_id":
				var plyr_id = int(txt)
				target_writer.add_player(plyr_id)
			"item_id":
				var item_id = int(txt)
				var plyr_id = int(elem["player"])
				var data: DataCache = Archipelago.conn.get_gamedata_for_player(plyr_id)
				var flags := int(elem["flags"])
				target_writer.add_item(item_id, flags, data)
			"location_id":
				var loc_id = int(txt)
				var plyr_id = int(elem["player"])
				var data: DataCache = Archipelago.conn.get_gamedata_for_player(plyr_id)
				target_writer.add_location(loc_id, data)
			"text":
				target_writer.add_text(txt)
			"color":
				var col_str: String = elem["color"]
				if col_str.ends_with("_bg"): # no handling for bg colors, just convert to fg
					col_str = col_str.substr(0,col_str.length()-3)
				var col: String
				match col_str:
					"bold":
						target_writer.push_bold()
					"underline":
						target_writer.push_underline()
					_:
						col = col_str
				target_writer.add_text(txt, "", AP.ComplexColor.as_plain_str(col))
		s += target_writer.last_text
	return s

static func printjson_out_str(elems: Array) -> String:
	var s := ""
	for elem in elems:
		var txt: String = elem["text"]
		if txt.is_empty():
			continue
		match elem.get("type", "text"):
			"player_id":
				var plyr_id = int(txt)
				txt = Archipelago.conn.get_player(plyr_id).name
			"item_id":
				var item_id = int(txt)
				var plyr_id = int(elem["player"])
				var data: DataCache = Archipelago.conn.get_gamedata_for_player(plyr_id)
				txt = data.get_item_name(item_id)
			"location_id":
				var loc_id = int(txt)
				var plyr_id = int(elem["player"])
				var data: DataCache = Archipelago.conn.get_gamedata_for_player(plyr_id)
				txt = data.get_loc_name(loc_id)
		s += txt
	return s

static func printjson_str(elems: Array) -> String:
	var s := ""
	for elem in elems:
		var txt: String = elem["text"]
		s += txt
	return s
