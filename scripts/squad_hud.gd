extends Control

## 5 VS 5 team HUD (screen space, base 2560x1440 coordinates):
##  - two continuous survival bars growing left/right from the top centre;
##    BLUE #1E88E5 left, RED #D93D48 right, 240 px full / 48 px per aircraft,
##    36 px centre gap, 16 px tall;
##  - queued kill lines below: "killer model → victim model", each 2 seconds,
##    model names colored by their team, white arrow fixed at screen centre,
##    killer right-aligned to arrow-left and victim left-aligned to arrow-right;
##  - after the human dies: YOU WERE SHOT DOWN / SPECTATING BLUE n.

const TEAM_SIZE := 5
const BLUE_COLOR := Color(30.0 / 255.0, 136.0 / 255.0, 229.0 / 255.0, 1.0)
const RED_COLOR := Color(217.0 / 255.0, 61.0 / 255.0, 72.0 / 255.0, 1.0)
const WHITE := Color(1.0, 1.0, 1.0, 1.0)
const BAR_FULL_WIDTH := 240.0
const BAR_HEIGHT := 16.0
const BAR_GAP := 36.0
const BAR_TOP := 66.0
const KILL_DURATION := 2.0
const KILL_TEXT_SCALE := 3.25
const KILL_SIDE_GAP := 18.0
const SPECTATOR_TEXT_Y := 150.0
const SPECTATOR_TEXT_SCALE := 3.0
const SPECTATOR_LINE_GAP := 38.0

var controller: Node
var _kill_queue: Array[Dictionary] = []
var _current_kill_elapsed: float = 0.0


func setup(squad_controller: Node) -> void:
	controller = squad_controller
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	set_process(true)
	queue_redraw()


func queue_kill(killer_model: String, killer_team: String, victim_model: String, victim_team: String) -> void:
	_queue_feed_entry({
		"kind": "kill",
		"killer": killer_model,
		"killer_team": killer_team,
		"victim": victim_model,
		"victim_team": victim_team,
	})


## Uncredited destruction (boundary crash, deep stall, etc.): one team-colored
## model name followed by the white word "crashed". Shares the kill FIFO/timing.
func queue_crash(model: String, team: String) -> void:
	_queue_feed_entry({
		"kind": "crash",
		"killer": "",
		"killer_team": "",
		"victim": model,
		"victim_team": team,
	})


func _queue_feed_entry(entry: Dictionary) -> void:
	if _kill_queue.is_empty():
		_current_kill_elapsed = 0.0
	_kill_queue.append(entry)
	queue_redraw()


func _process(delta: float) -> void:
	if _kill_queue.is_empty():
		return
	_current_kill_elapsed += delta
	if _current_kill_elapsed >= KILL_DURATION:
		_kill_queue.pop_front()
		_current_kill_elapsed = 0.0
		queue_redraw()


func get_pending_kill_count() -> int:
	return _kill_queue.size()


func _team_color(team: String) -> Color:
	return BLUE_COLOR if team == "blue" else RED_COLOR


func _draw() -> void:
	if controller == null or not is_instance_valid(controller):
		return
	var counts: Dictionary = controller.call("get_team_alive_counts")
	var blue_alive := int(counts.get("blue", 0))
	var red_alive := int(counts.get("red", 0))
	var center_x := size.x * 0.5
	var y := BAR_TOP
	if blue_alive > 0:
		var blue_width := BAR_FULL_WIDTH * float(blue_alive) / float(TEAM_SIZE)
		var blue_right := center_x - BAR_GAP * 0.5
		draw_rect(Rect2(blue_right - blue_width, y, blue_width, BAR_HEIGHT), BLUE_COLOR)
	if red_alive > 0:
		var red_width := BAR_FULL_WIDTH * float(red_alive) / float(TEAM_SIZE)
		var red_left := center_x + BAR_GAP * 0.5
		draw_rect(Rect2(red_left, y, red_width, BAR_HEIGHT), RED_COLOR)
	if not _kill_queue.is_empty():
		_draw_kill_line(_kill_queue[0], center_x, y + BAR_HEIGHT + 8.0)
	var spectator_lines: Array = controller.call("get_spectating_text")
	for i in range(spectator_lines.size()):
		var text := str(spectator_lines[i])
		var width := UiFont.text_width(text, SPECTATOR_TEXT_SCALE)
		UiFont.draw_top_left(
			self,
			text,
			Vector2(center_x - width * 0.5, SPECTATOR_TEXT_Y + float(i) * SPECTATOR_LINE_GAP),
			SPECTATOR_TEXT_SCALE,
			WHITE
		)


func _draw_kill_line(entry: Dictionary, center_x: float, top_y: float) -> void:
	if str(entry.get("kind", "kill")) == "crash":
		_draw_crash_line(entry, center_x, top_y)
		return
	var arrow := "→"
	var arrow_width := UiFont.text_width(arrow, KILL_TEXT_SCALE)
	UiFont.draw_top_left(
		self,
		arrow,
		Vector2(center_x - arrow_width * 0.5, top_y),
		KILL_TEXT_SCALE,
		WHITE
	)
	var killer := str(entry.get("killer", ""))
	var killer_width := UiFont.text_width(killer, KILL_TEXT_SCALE)
	UiFont.draw_top_left(
		self,
		killer,
		Vector2(center_x - arrow_width * 0.5 - KILL_SIDE_GAP - killer_width, top_y),
		KILL_TEXT_SCALE,
		_team_color(str(entry.get("killer_team", "")))
	)
	var victim := str(entry.get("victim", ""))
	UiFont.draw_top_left(
		self,
		victim,
		Vector2(center_x + arrow_width * 0.5 + KILL_SIDE_GAP, top_y),
		KILL_TEXT_SCALE,
		_team_color(str(entry.get("victim_team", "")))
	)


func _draw_crash_line(entry: Dictionary, center_x: float, top_y: float) -> void:
	var victim := str(entry.get("victim", ""))
	var crashed := "crashed"
	var victim_width := UiFont.text_width(victim, KILL_TEXT_SCALE)
	var space_width := UiFont.text_width(" ", KILL_TEXT_SCALE)
	var crashed_width := UiFont.text_width(crashed, KILL_TEXT_SCALE)
	var left := center_x - (victim_width + space_width + crashed_width) * 0.5
	UiFont.draw_top_left(
		self,
		victim,
		Vector2(left, top_y),
		KILL_TEXT_SCALE,
		_team_color(str(entry.get("victim_team", "")))
	)
	UiFont.draw_top_left(
		self,
		crashed,
		Vector2(left + victim_width + space_width, top_y),
		KILL_TEXT_SCALE,
		WHITE
	)
