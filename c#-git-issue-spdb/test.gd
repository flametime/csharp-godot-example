extends Node

@export var player_prefab:Control;

func _ready():
	SpacetimeDB.Sharp.connected.connect(_on_spacetimedb_connected)
	SpacetimeDB.Sharp.disconnected.connect(_on_spacetimedb_disconnected)
	SpacetimeDB.Sharp.connection_error.connect(_on_spacetimedb_connection_error)
	SpacetimeDB.Sharp.transaction_update_received.connect(_on_transaction_update)

	var options = SpacetimeDBConnectionOptions.new()
	options.compression = SpacetimeDBConnection.CompressionPreference.GZIP

	options.one_time_token = true
	options.debug_mode = false
	SpacetimeDB.Sharp.connect_db(
		"https://flametime.cfd/spacetime",
		"sharp",
		options
	)

func _on_spacetimedb_connected(identity: PackedByteArray, token: String):
	print("Game: Connected to SpacetimeDB!")

	var queries = ["SELECT * FROM user", "SELECT * FROM message"]
	var subscription = SpacetimeDB.Sharp.subscribe(queries)
	if subscription.error:
		printerr("Subscription failed!")
		return
	subscription.applied.connect(
		func():
			#Get all old users
			for i in SpacetimeDB.Sharp.db.user.iter():
				_on_user_inserted_or_updated(i)
				
			SpacetimeDB.Sharp.db.user.on_insert(_on_user_inserted_or_updated)
			SpacetimeDB.Sharp.db.user.on_update(func(old,new): _on_user_inserted_or_updated(new))
	)

func _on_user_inserted_or_updated(value:SharpUser):
	var prefab:Control = $ScrollContainer/VBoxContainer.get_node_or_null(value.Identity.hex_encode());
	var is_exist = true
	
	if prefab == null:
		prefab = player_prefab.duplicate()
		is_exist = false
		
	prefab.name = value.Identity.hex_encode()
	prefab.get_node("name").text = value.Name.unwrap_or("No name")
	prefab.get_node("id").text = value.Identity.hex_encode()
	prefab.get_node("online/state").modulate = Color.RED if value.Online == false else Color.GREEN
	if is_exist == false:
		$ScrollContainer/VBoxContainer.add_child(prefab)
	prefab.visible = true
	pass;
	
func _on_spacetimedb_disconnected():
	print("Game: Disconnected.")

func _on_spacetimedb_connection_error(code, reason):
	printerr("Game: Connection Error (Code: %d): %s" % [code, reason])

func _on_transaction_update(update: TransactionUpdateMessage): 
	# Handle results/errors from reducer calls
	if update.status.status_type == UpdateStatusData.StatusType.FAILED:
		printerr("Reducer call (ReqID: %d) failed: %s" % [update.reducer_call.request_id, update.status.failure_message])
	elif update.status.status_type == UpdateStatusData.StatusType.COMMITTED:
		print("Reducer call (ReqID: %d) committed." % update.reducer_call.request_id)
		# Optionally inspect update.status.committed_update for DB changes

# listening for the game closing/crashing to disconnect cleanly from the server.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_CRASH:
		SpacetimeDB.Sharp.disconnect_db()
