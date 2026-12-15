extends Node
## Thin JSON-over-WebSocket client for the Cinder City relay (works in browsers and on desktop).
signal message(m: Dictionary)
signal closed(reason: String)

var ws := WebSocketPeer.new()
var active := false
var was_open := false

func connect_to(url: String) -> int:
    close()
    ws = WebSocketPeer.new()
    ws.inbound_buffer_size = 1 << 20
    ws.outbound_buffer_size = 1 << 20
    var err := ws.connect_to_url(url)
    active = err == OK
    was_open = false
    return err

func close() -> void:
    if active:
        ws.close()
    active = false

func is_open() -> bool:
    return active and ws.get_ready_state() == WebSocketPeer.STATE_OPEN

func _process(_d: float) -> void:
    if not active:
        return
    ws.poll()
    var s := ws.get_ready_state()
    if s == WebSocketPeer.STATE_OPEN:
        was_open = true
        while ws.get_available_packet_count() > 0:
            var txt := ws.get_packet().get_string_from_utf8()
            var m = JSON.parse_string(txt)
            if m is Dictionary:
                message.emit(m)
    elif s == WebSocketPeer.STATE_CLOSED:
        active = false
        var why := ws.get_close_reason()
        if why == "":
            why = "connection closed" if was_open else "could not reach the co-op server"
        closed.emit(why)

func send(d: Dictionary) -> void:
    if is_open():
        ws.send_text(JSON.stringify(d))
