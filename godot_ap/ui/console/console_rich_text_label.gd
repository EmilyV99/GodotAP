class_name ConsoleRichTextLabel extends RichTextLabel

var lines:Array[ConsoleRichTextLabelLine] = []
var columns:int = 0:
	set(val):
		columns = val
		if val > 1:
			threaded = true
var is_table: bool:
	get:
		return columns > 1
			

static var _scene: PackedScene = null:
	get():
		if _scene == null:
			_scene = load((ConsoleRichTextLabel as GDScript).resource_path.replace(".gd", ".tscn"))
		return _scene

## Make labels selectable. This is disabled on mobile by default.
static var MAKE_SELECTABLE: bool = not (OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios"))

func _ready() -> void:
	text = ""
	if MAKE_SELECTABLE:
		selection_enabled = true
		focus_mode = FOCUS_CLICK # Enabling selection sets focus mode to all, so immediately change it back
	else:
		selection_enabled = false
		focus_mode = FOCUS_NONE
	bbcode_enabled = false # Do not enable this for externally-sourced text

func _notification(what: int) -> void:
	match what:
		NOTIFICATION_THEME_CHANGED:
			refresh()

static func make() -> ConsoleRichTextLabel:
	return _scene.instantiate() as ConsoleRichTextLabel

## Add a part to last line (creating it if needed) and then queue render
func add(part: ConsoleRichTextLabelPart) -> ConsoleRichTextLabelPart:
	get_or_make_last_line().add_part(part)
	queue_render()
	return part

## Create and add a text part
func add_part(txt: String, ttip := "", col := AP.ComplexColor.NIL) -> ConsoleRichTextLabelPart:
	return add(ConsoleRichTextLabelPart.make_text(txt, ttip, col))

## Make a player part to add later
static func make_player(id: int) -> ConsoleRichTextLabelPart:
	var player: NetworkPlayer = Archipelago.conn.get_player(id)
	var ttip = "Game: %s" % Archipelago.conn.get_slot(id).game
	if not player.alias.is_empty():
		ttip += "\nSlot: %s" % player.name
	var color := (AP.SpecialColor.OWN_PLAYER if id == Archipelago.conn.player_id else
		AP.SpecialColor.ANY_PLAYER)
	return ConsoleRichTextLabelPart.make_text(player.name, ttip, AP.ComplexColor.as_special(color))

## Create and add a player part
func add_player(id: int) -> ConsoleRichTextLabelPart:
	return add(make_player(id))

## Create a location part to add later
static func make_location(id: int, data: DataCache) -> ConsoleRichTextLabelPart:
	return ConsoleRichTextLabelPart.make_text(data.get_loc_name(id), "", AP.ComplexColor.as_special(AP.SpecialColor.LOCATION))

## Create an item part to add later
static func make_item(id: int, flags: int, data: DataCache) -> ConsoleRichTextLabelPart:
	var ttip = "Type: %s" % AP.get_item_classification(flags)
	var color := AP.ComplexColor.as_special(AP.get_item_class_color(flags))
	return ConsoleRichTextLabelPart.make_text(data.get_item_name(id), ttip, color)

## Add a new line
func add_line() -> ConsoleRichTextLabelLine:
	var line := connect_line_signals(ConsoleRichTextLabelLine.new())
	lines.append(line)
	return line

## Add a line before the last
func add_line_before_last() -> ConsoleRichTextLabelLine:
	if not lines.size():
		return add_line()
	var line := connect_line_signals(ConsoleRichTextLabelLine.new())

	lines.insert(lines.size() - 1, line)
	return line

## Delete empty lines from the end
func trim_lines() -> void:
	var lines_to_delete: Array[ConsoleRichTextLabelLine] = []
	for i: int in range(lines.size() -1, -1, -1):
		if lines[i].parts.is_empty():
			lines_to_delete.append(lines[i])
		else:
			break

	for line in lines_to_delete:
		line.delete()

## Get the last line, creating it automatically if it doesn't exist
func get_or_make_last_line() -> ConsoleRichTextLabelLine:
	if not lines.size():
		return add_line()
	return lines.back() as ConsoleRichTextLabelLine

## Connect signals for created lines
func connect_line_signals(line: ConsoleRichTextLabelLine) -> ConsoleRichTextLabelLine:
	if is_table:
		# Remove tables in their entirety
		line.removal_requested.connect(queue_free)
	else:
		line.removal_requested.connect(_on_line_removal_requested.bind(line), CONNECT_ONE_SHOT)
	return line

## Remove a line and then queue a render or queue free if empty
func _on_line_removal_requested(line_to_remove: ConsoleRichTextLabelLine) -> void:
	var found_line: ConsoleRichTextLabelLine = null
	var paragraph_offset: int = 0
	for i: int in range(lines.size()):
		var line := lines[i]
		line.paragraph += paragraph_offset
		if line == line_to_remove:
			found_line = line_to_remove
			if line == lines.back():
				remove_paragraph_and_all_after(line.paragraph)
			else:
				paragraph_offset = -remove_paragraph_until(line.paragraph, lines[i+1].paragraph)

	if found_line:
		lines.erase(found_line)
		if lines.size():
			queue_render()
		else:
			queue_free()

## Remove number of oldest lines
func remove_oldest_line(num: int = 1) -> void:
	if lines.size() and num > 0:
		var lines_to_delete: Array[ConsoleRichTextLabelLine] = lines.duplicate()
		if num < lines.size():
			lines_to_delete.resize(min(num, lines.size()))
		for line in lines_to_delete:
			line.delete()

## Removes all paragraphs from index and after
func remove_paragraph_and_all_after(paragraph: int = 1) -> void:
	# get_paragraph_count won't go below 1, so start at 1 to not infinite loop
	if paragraph >= 1:
		var removed: bool = false
		while get_paragraph_count() > paragraph:
			removed = true
			remove_paragraph(paragraph, true)
		if removed:
			queue_reset_size()

## Remove paragraphs and return number that is removed
func remove_paragraph_until(paragraph: int, until: int) -> int:
	var num_removed: int = 0
	# Start at 1 because get_paragraph_count starts at 1
	if paragraph >= 0 and paragraph <= until:
		for i: int in range(paragraph, until):
			remove_paragraph(paragraph, true)
			num_removed += 1
		queue_reset_size()
	return num_removed

var _render_is_queued := false
## Queue a render, only doing it once idle
func queue_render() -> void:
	if not _render_is_queued:
		_render_is_queued = true
		_do_render.call_deferred()

## Render this console label with its bbcode
func _do_render(is_refresh: bool = false) -> void:
	_render_is_queued = false
	if is_table:
		_render_table(is_refresh)
	else:
		_render_lines(is_refresh)

func _render_lines(is_refresh: bool = false) -> void:
	var force_render_lines := is_refresh
	if is_refresh:
		text = ""
	for line in lines:
		if line.needs_render and not force_render_lines:
			remove_paragraph_and_all_after(line.paragraph)
			force_render_lines = true
		if force_render_lines:
			line.set_paragraph(0 if line == lines.front() else get_paragraph_count())
			push_paragraph(HORIZONTAL_ALIGNMENT_LEFT)
			_render_line(line)
			add_text("\n") # Make this look better when copying and pasting
			pop() # End paragraph

func _render_table(_is_refresh: bool = false) -> void:
	# Tables get rendered in their entirety
	text = ""
	push_table(columns)
	var col:int = 0
	for line in lines:
		push_cell()
		_render_line(line)
		# Make this look better when copying and pasting
		if col == columns - 1:
			col = 0
			add_text("\n")
		else:
			col += 1
			add_text("\t")
		pop() # End cell
	pop() # End table

func _render_line(line: ConsoleRichTextLabelLine) -> void:
	for part in line.parts:
		var pop_fns: Array[Callable] = []
		if part.color != AP.ComplexColor.NIL:
			push_color(part.calculate_color(self))
			pop_fns.append(pop)
		if part.tooltip:
			push_hint(part.tooltip)
			pop_fns.append(pop)
		add_text(part.text)
		while pop_fns.size():
			pop_fns.pop_back().call()
	line.needs_render = false

## Do a full re-render
func refresh() -> void:
	_do_render(true)

var _reset_size_is_queued := false
## Queue a render, only doing it once idle
func queue_reset_size() -> void:
	if not _reset_size_is_queued:
		_reset_size_is_queued = true
		_do_reset_size.call_deferred()

## Reset the size and unqueue
func _do_reset_size() -> void:
	_reset_size_is_queued = false
	reset_size()

class ConsoleRichTextLabelPart:
	var text: String
	var tooltip: String
	var color: AP.ComplexColor = AP.ComplexColor.NIL

	## Create a text part
	static func make_text(txt: String, ttip := "", col := AP.ComplexColor.NIL) -> ConsoleRichTextLabelPart:
		var part := ConsoleRichTextLabelPart.new()
		part.text = txt
		part.tooltip = ttip
		part.color = col
		return part

	func calculate_color(node: Control) -> Color:
		return color.calculate(node)
		
class ConsoleRichTextLabelLine:
	## Signal to be called when line should be removed
	signal removal_requested()
	## Does this and subsequent lines need to be re-rendered?
	var needs_render: bool = true
	var parts: Array[ConsoleRichTextLabelPart] = []
	## The paragraph index of line
	var paragraph: int = 0

	## Add a part to this line
	func add_part(part: ConsoleRichTextLabelPart) -> void:
		parts.append(part)
		needs_render = true

	## Set the paragraph index of line
	func set_paragraph(index: int) -> ConsoleRichTextLabelLine:
		paragraph = index
		return self

	## Request this line to be deleted
	func delete() -> void:
		removal_requested.emit()

