#+build linux, freebsd, openbsd, netbsd, haiku
#+private
package audio

foreign import pipewire "system:libpipewire-0.3.so"
foreign import spa_wrapper "linux/libspa_wrapper.so"

@(default_calling_convention = "c")
foreign pipewire {
	pw_init :: proc(argc: ^i32, argv: [^]cstring) --- // keep
	pw_deinit :: proc() --- // keep
	pw_thread_loop_new :: proc(name: cstring, props: ^spa_dict) -> ^pw_thread_loop --- // keep
	pw_thread_loop_get_loop :: proc(loop: ^pw_thread_loop) -> ^pw_loop --- // keep
	pw_thread_loop_start :: proc(loop: ^pw_thread_loop) -> i32 --- // keep
	pw_thread_loop_stop :: proc(loop: ^pw_thread_loop) --- // keep
	pw_thread_loop_destroy :: proc(loop: ^pw_thread_loop) --- // keep
	pw_stream_new_simple :: proc(loop: ^pw_loop, name: cstring, props: ^pw_properties, events: ^pw_stream_events, user_data: rawptr) -> ^pw_stream --- // keep
	pw_stream_dequeue_buffer :: proc(stream: ^pw_stream) -> ^pw_buffer --- // keep
	pw_stream_queue_buffer :: proc(stream: ^pw_stream, buffer: ^pw_buffer) -> i32 --- // keep
	pw_stream_destroy :: proc(stream: ^pw_stream) --- // keep
	pw_properties_new :: proc(key1: cstring, value1: cstring, key2: cstring, value2: cstring, key3: cstring, value3: cstring, sentinel: rawptr) -> ^pw_properties --- // keep
}

@(default_calling_convention = "c")
foreign spa_wrapper {
	connect_to_stream :: proc(stream: ^pw_stream, audio_format: u32, channels: u32, rate: u32) -> i32 ---
	parse_format :: proc(param: ^spa_pod, audio_info: rawptr) -> i32 ---
	parse_latency :: proc(param: ^spa_pod, latency: rawptr) -> i32 ---
}

spa_data_type :: enum u32 {
	Invalid,
	MemPtr, // pointer to memory, the data field in struct spa_data is set
	MemFd, // memfd, mmap to get to memory
	DmaBuf, // fd to dmabuf memory
	MemId, // memory is identified with an id
	SyncObj, // a syncobj, usually requires a spa_meta_sync_timeline metadata
	LAST, // not part of ABI
}

spa_meta :: struct {
	type: u32, // metadata type, one of enum spa_meta_type
	size: u32, // size of metadata
	data: rawptr, // pointer to metadata
}

spa_chunk :: struct {
	offset: u32, // offset of valid data
	size:   u32, // size of valid data
	stride: i32, // stride of valid data
	flags:  i32, // chunk flags (NONE = 0, CORRUPTED = 1<<0, EMPTY = 1<<1)
}

spa_data :: struct {
	type:      u32, // memory type, one of enum spa_data_type
	flags:     u32, // data flags (NONE = 0, READABLE = 1<<0, WRITABLE = 1<<1, DYNAMIC = 1<<2, MAPPABLE = 1<<3)
	fd:        i64, // optional fd for data
	mapoffset: u32, // offset to map fd at, page aligned
	maxsize:   u32, // max size of data
	data:      rawptr, // optional data pointer
	chunk:     ^spa_chunk, // valid chunk of memory
}

spa_buffer :: struct {
	n_metas: u32, // number of metadata
	n_datas: u32, // number of data members
	metas:   [^]spa_meta, // array of metadata
	datas:   [^]spa_data, // array of data members
}

spa_pod :: struct {
	size: u32,
	type: u32,
}

spa_audio_info :: struct {
	// From spa/param/audio/format.h
	media_type:    u32,
	media_subtype: u32,
	info:          struct {
		raw: spa_audio_info_raw,
	},
}
spa_audio_info_raw :: struct {
	format:   u32,
	channels: u32,
	rate:     u32,
}
spa_latency_info :: struct {
	direction:   i32,
	min_quantum: f32,
	max_quantum: f32,
	min_rate:    i32,
	max_rate:    i32,
	min_ns:      i64,
	max_ns:      i64,
}

pw_buffer :: struct {
	buffer:    ^spa_buffer,
	user_data: rawptr,
	size:      u64,
	requested: u64,
	time:      u64,
}

spa_pod_object_body :: struct {
	type: u32,
	id:   u32,
}

spa_command_body :: struct {
	body: spa_pod_object_body,
}

spa_command :: struct {
	pod:  spa_pod,
	body: spa_command_body,
}

pw_stream_control :: struct {
	name:       cstring,
	flags:      u32,
	def:        f32,
	min:        f32,
	max:        f32,
	values:     [^]f32,
	n_values:   u32,
	max_values: u32,
}

pw_stream_events :: struct {
	version:       u32, // PW_VERSION_STREAM_EVENTS = 2
	destroy:       proc "c" (data: rawptr),
	state_changed: proc "c" (
		data: rawptr,
		old: pw_stream_state,
		state: pw_stream_state,
		error: cstring,
	),
	control_info:  proc "c" (data: rawptr, id: u32, control: ^pw_stream_control),
	io_changed:    proc "c" (data: rawptr, id: u32, area: rawptr, size: u32),
	param_changed: proc "c" (data: rawptr, id: u32, param: ^spa_pod),
	add_buffer:    proc "c" (data: rawptr, buffer: ^pw_buffer),
	remove_buffer: proc "c" (data: rawptr, buffer: ^pw_buffer),
	process:       proc "c" (data: rawptr),
	drained:       proc "c" (data: rawptr),
	command:       proc "c" (data: rawptr, command: ^spa_command),
	trigger_done:  proc "c" (data: rawptr),
}

spa_interface :: struct {
	type:    cstring,
	version: u32,
	cb:      spa_callbacks,
}

spa_system :: struct {
	iface: spa_interface,
}

spa_loop :: struct {
	iface: spa_interface,
}

spa_loop_control :: struct {
	iface: spa_interface,
}

spa_loop_utils :: struct {
	iface: spa_interface,
}

pw_loop :: struct {
	system:  ^spa_system,
	loop:    ^spa_loop,
	control: ^spa_loop_control,
	utils:   ^spa_loop_utils,
	name:    cstring,
}

spa_list :: struct {
	next: ^spa_list,
	prev: ^spa_list,
}

spa_hook_list :: struct {
	list: spa_list,
}

pthread_t :: u64

spa_callbacks :: struct {
	funcs: rawptr,
	data:  rawptr,
}

spa_hook :: struct {
	link:    spa_list,
	cb:      spa_callbacks,
	/** callback and data for the hook list, private to the
	  * hook_list implementor */
	removed: proc "c" (hook: ^spa_hook),
	priv:    rawptr,
}

pw_thread_loop :: struct {
	pw_loop:       ^pw_loop,
	listener_list: ^spa_hook_list,
	thread:        pthread_t,
	hook:          spa_hook,
	created:       u32,
	running:       u32,
	start_signal:  u32,
}

pw_protocol_marshal :: struct {
	type:             cstring,
	version:          u32,
	flags:            u32,
	n_client_methods: u32,
	n_server_methods: u32,
	client_marshal:   rawptr,
	server_demarshal: rawptr,
	server_marshal:   rawptr,
	client_demarshal: rawptr,
}

pw_proxy :: struct {
	impl:                 spa_interface,
	core:                 ^pw_core,
	id:                   u32,
	type:                 cstring,
	version:              u32,
	bound_id:             u32,
	refcount:             i32,
	zombie:               u32,
	removed:              u32,
	destroyed:            u32,
	in_map:               u32,
	listener_list:        spa_hook_list,
	object_listener_list: spa_hook_list,
	marshal:              ^pw_protocol_marshal,
	user_data:            rawptr,
}

spa_dict_item :: struct {
	key:   cstring,
	value: cstring,
}

spa_dict :: struct {
	flags:   u32,
	n_items: u32,
	items:   [^]spa_dict_item,
}

pw_properties :: struct {
	dict:  spa_dict,
	flags: u32,
}

pw_mempool :: struct {
	props: ^pw_properties,
}

pw_array :: struct {
	data:   rawptr, // pointer to array data
	size:   uint, // length of array in bytes
	alloc:  uint, // number of allocated memory in data
	extend: uint, // number of bytes to extend with, 0 when data should not expand
}

pw_map :: struct {
	items:     pw_array,
	free_list: u32,
}

pw_permission_func_t :: #type proc "c" (
	global: ^pw_global, // global object
	client: ^pw_impl_client, // client
	data: rawptr, // user data
) -> u32

pw_client_info :: struct {
	id:          u32,
	change_mask: u64,
	props:       [^]spa_dict,
}

pw_resource :: struct {
	impl:                 spa_interface,
	c_context:            rawptr, // struct pw_context *
	global:               ^pw_global,
	link:                 spa_list,
	client:               ^pw_impl_client,
	id:                   u32,
	permissions:          u32,
	type:                 cstring,
	version:              u32,
	bound_id:             u32,
	refcount:             i32,
	removed:              u32,
	destroyed:            u32,
	listener_list:        spa_hook_list,
	object_listener_list: spa_hook_list,
	marshal:              ^pw_protocol_marshal,
	user_data:            rawptr,
}

ucred :: struct {
	pid: i32, // Process ID of the sending process
	uid: u32, // User ID of the sending process
	gid: u32, // Group ID of the sending process
}

pw_impl_client :: struct {
	core:            ^pw_impl_core,
	c_context:       rawptr, // struct pw_context *
	link:            spa_list,
	global:          ^pw_global,
	global_listener: spa_hook,
	permission_func: pw_permission_func_t,
	permission_data: rawptr,
	properties:      ^pw_properties,
	info:            pw_client_info,
	pool:            ^pw_mempool,
	core_resource:   ^pw_resource,
	client_resource: ^pw_resource,
	objects:         pw_map,
	listener_list:   spa_hook_list,
	protocol:        ^pw_protocol,
	recv_seq:        i32,
	send_seq:        i32,
	recv_generation: u64,
	sent_generation: u64,
	user_data:       rawptr,
	ucred:           ucred,
	registered:      u32,
	ucred_valid:     u32,
	busy:            u32,
	destroyed:       u32,
	refcount:        i32,
}

pw_global_bind_func_t :: #type proc "c" (
	object: rawptr, // global object
	client: ^pw_impl_client, // client that binds
	permissions: u32, // permissions for the bind
	version: u32, // client interface version
	id: u32, // client proxy id
) -> i32

pw_global :: struct {
	c_context:       rawptr, // struct pw_context *
	link:            spa_list,
	id:              u32,
	properties:      ^pw_properties,
	listener_list:   spa_hook_list,
	type:            cstring,
	version:         u32,
	permission_mask: u32,
	func:            pw_global_bind_func_t,
	object:          rawptr,
	serial:          u64,
	generation:      u64,
	resource_list:   spa_list,
	registered:      u32,
	destroyed:       u32,
}

pw_core_info :: struct {
	id:          u32,
	cookie:      u32,
	user_name:   cstring,
	host_name:   cstring,
	version:     cstring,
	name:        cstring,
	change_mask: u64,
	props:       [^]spa_dict,
}


pw_impl_core :: struct {
	c_context:       rawptr, // struct pw_context *
	link:            spa_list,
	global:          ^pw_global,
	global_listener: spa_hook,
	properties:      ^pw_properties,
	info:            pw_core_info,
	listener_list:   spa_hook_list,
	user_data:       rawptr,
	registered:      u32,
}

pw_protocol_server :: struct {
	link:        spa_list,
	protocol:    ^pw_protocol,
	core:        ^pw_impl_core,
	client_list: spa_list,
	destroy:     proc "c" (listen: ^pw_protocol_server) -> rawptr,
}


pw_protocol_implementation :: struct {
	version:       u32, // PW_VERSION_PROTOCOL_IMPLEMENTATION = 1
	new_client:    proc "c" (
		protocol: ^pw_protocol,
		core: ^pw_core,
		props: ^spa_dict,
	) -> ^pw_protocol_client,
	add_server:    proc "c" (
		protocol: ^pw_protocol,
		core: ^pw_impl_core,
		props: ^spa_dict,
	) -> ^pw_protocol_server,
	add_fd_server: proc "c" (
		protocol: ^pw_protocol,
		core: ^pw_impl_core,
		listen_fd, close_fd: i32,
		props: ^spa_dict,
	) -> ^pw_protocol_server,
}

pw_protocol :: struct {
	link:           spa_list,
	c_context:      rawptr,
	name:           cstring,
	marshal_list:   spa_list,
	client_list:    spa_list,
	server_list:    spa_list,
	listener_list:  spa_hook_list,
	implementation: ^pw_protocol_implementation,
	extension:      rawptr,
	user_data:      rawptr,
}

pw_protocol_client :: struct {
	link:       spa_list,
	protocol:   ^pw_protocol,
	core:       ^pw_core,
	connect:    proc "c" (
		client: ^pw_protocol_client,
		props: ^spa_dict,
		done_callback: proc "c" (data: rawptr, result: i32),
		data: rawptr,
	) -> i32,
	connect_fd: proc "c" (client: ^pw_protocol_client, fd: i32, close: bool) -> i32,
	steal_fd:   proc "c" (client: ^pw_protocol_client) -> i32,
	disconnect: proc "c" (client: ^pw_protocol_client),
	destroy:    proc "c" (client: ^pw_protocol_client),
	set_paused: proc "c" (client: ^pw_protocol_client, paused: bool) -> i32,
}

pw_core :: struct {
	proxy:               pw_proxy,
	c_context:           rawptr, // struct pw_context * (originally named context)
	link:                spa_list,
	properties:          ^pw_properties,
	pool:                ^pw_mempool,
	core_listener:       spa_hook,
	proxy_core_listener: spa_hook,
	objects:             pw_map,
	client:              rawptr, // struct pw_client *
	stream_list:         spa_list,
	filter_list:         spa_list,
	conn:                ^pw_protocol_client,
	recv_seq:            i32,
	send_seq:            i32,
	recv_generation:     u64,
	removed:             u32,
	destroyed:           u32,
	user_data:           rawptr,
}

pw_stream_state :: enum i32 {
	ERROR       = -1, // the stream is in error
	UNCONNECTED = 0, // unconnected
	CONNECTING  = 1, // connection is in progress
	PAUSED      = 2, // paused
	STREAMING   = 3, // streaming
}

pw_stream :: struct {
	core:             ^pw_core,
	core_listener:    spa_hook,
	link:             spa_list,
	name:             cstring,
	properties:       ^pw_properties,
	node_id:          u32,
	state:            pw_stream_state,
	error:            cstring,
	error_res:        i32,
	listener_list:    spa_hook_list,
	proxy:            ^pw_proxy,
	proxy_listener:   ^spa_hook,
	node:             rawptr, // pw_impl_node
	node_listener:    spa_hook,
	node_rt_listener: spa_hook,
	controls:         spa_list,
}
