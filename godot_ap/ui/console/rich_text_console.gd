@tool class_name RichTextConsole extends BaseConsole

## Number of lines to delete at a time
@export var old_line_delete_chunk_size:int = 100:
	set(val):
		if old_line_delete_chunk_size == val: return
		old_line_delete_chunk_size = max(1, val)

func printjson_command(json: Dictionary) -> String:
	var s := ""
	var output_data := false
	var pre_space := false
	var post_space := false
	var console_label: ConsoleRichTextLabel = _current_console_rich_text_label
	if not console_label or not is_instance_valid(console_label):
		console_label = ConsoleRichTextLabel.make()
		add(console_label)
	else:
		console_label.add_line()
	match json.get("type"):
		"Chat":
			var msg = json.get("message","")
			var name_part: ConsoleRichTextLabel.Part = console_label.add_player(json["slot"])
			name_part.text += ": "
			if not msg.is_empty():
				console_label.add_part(msg)
				s += name_part.text + msg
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
				s += console_label.printjson_out([elem])
				var plyr_part := console_label.add_player(plyr.slot)
				s += plyr_part.text
				elem["text"] = spl[1]
				s += console_label.printjson_out([elem])
				s += console_label.printjson_out(data)
			else: output_data = true
		_:
			output_data = true
	if not console_label.finished.is_connected(_on_new_message):
		console_label.finished.connect(_on_new_message.bind(console_label), CONNECT_ONE_SHOT)
	if pre_space and output_data:
		add_header_spacing()
		console_label = ConsoleRichTextLabel.make()
		add(console_label)
		if not console_label.finished.is_connected(_on_new_message):
			console_label.finished.connect(_on_new_message.bind(console_label), CONNECT_ONE_SHOT)
	if output_data:
		s += console_label.printjson_out(json["data"])
	if post_space and output_data:
		add_header_spacing()
	limit_parts.call_deferred()
	return s

var _current_console_rich_text_label:ConsoleRichTextLabel
func add(part: Control) -> Control:
	super(part)
	if not part: return
	if part is ConsoleRichTextLabel:
		_current_console_rich_text_label = part
		# Return to console when trying to change focus
		var path: NodePath = part.get_path_to(self)
		part.focus_neighbor_bottom = path
		part.focus_neighbor_left = path
		part.focus_neighbor_right = path
		part.focus_neighbor_top = path
		part.focus_next = path
		part.focus_previous = path
	else:
		_current_console_rich_text_label = null
	return part

## Enforce the max part limit on both controls and individual lines in rich text label
func limit_parts() -> void:
	if max_parts > 0:
		# Remove excess elements
		var num_to_queue_free: int = -max_parts
		for node: Node in parts_cont.get_children():
			if node is ConsoleRichTextLabel:
				num_to_queue_free += node.lines.size()
			else:
				num_to_queue_free += 1
		for node: Node in parts_cont.get_children():
			if num_to_queue_free <= 0:
				return
			if node is ConsoleRichTextLabel:
				while num_to_queue_free > 0 and node.lines.size():
					node.remove_oldest_line(old_line_delete_chunk_size)
					num_to_queue_free -= old_line_delete_chunk_size
			else:
				node.queue_free()
				num_to_queue_free -= 1