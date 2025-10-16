package audio

import "base:runtime"
import "core:fmt"
import "core:mem"
import "core:os"
import "core:slice"
import "core:strings"

Recorder :: struct {
	loop:         ^pw_thread_loop,
	stream:       ^pw_stream,
	audio_info:   spa_audio_info,
	latency:      spa_latency_info,
	is_recording: bool,
	callback:     proc "c" (buffer: rawptr, n_samples: i32, user_data: rawptr),
	user_data:    rawptr,
}

Recorder_Config :: struct {
	sample_rate:   u32,
	channels:      u32,
	sample_format: u32, // SPA_AUDIO_FORMAT_S16_LE (adjust from header)
}

Recorder_Error :: enum {
	PipeWireInitFailed,
	PipeWireLoopInitFailed,
	PipeWireStreamInitFailed,
	CoreConnectFailed,
	NotInitialized,
	AlreadyRecording,
	NotRecording,
	// ...
}

Recorder_init :: proc(
	config: Recorder_Config,
	callback: proc "c" (buffer: rawptr, n_samples: i32, user_data: rawptr),
	user_data: rawptr,
) -> (
	^Recorder,
	Recorder_Error,
) {
	pw_init(nil, nil)
	recorder := new(Recorder)
	loop := pw_thread_loop_new("audio-capture", nil)
	if loop == nil {return nil, .PipeWireLoopInitFailed}

	recorder^ = Recorder {
		loop         = loop,
		stream       = nil,
		audio_info   = {},
		latency      = {},
		is_recording = false,
		callback     = callback,
		user_data    = user_data,
	}
	// PW_KEY_MEDIA_TYPE :: "media.type"
	// PW_KEY_MEDIA_CATEGORY :: "media.category"
	// PW_KEY_MEDIA_ROLE :: "media.role"
	props := pw_properties_new(
		"media.type", // strings.clone_to_cstring("media.type", context.temp_allocator),
		"Audio", // strings.clone_to_cstring("Audio", context.temp_allocator),
		"media.category", // strings.clone_to_cstring("media.category", context.temp_allocator),
		"Capture", // strings.clone_to_cstring("Capture", context.temp_allocator),
		"media.role", // strings.clone_to_cstring("media.role", context.temp_allocator),
		"Music", // strings.clone_to_cstring("Music", context.temp_allocator),
		nil,
	)
	if props == nil {return nil, .PipeWireStreamInitFailed}


	// we never delete this but honestly we never have to. Leave the os to clean this up
	events := new(pw_stream_events)

	events.version = 2
	events.destroy = on_destroy
	events.state_changed = on_state_changed
	events.control_info = on_control_info
	events.io_changed = on_io_changed
	events.param_changed = on_param_changed
	events.add_buffer = on_add_buffer
	events.remove_buffer = on_remove_buffer
	events.process = on_process
	events.drained = on_drained
	events.command = on_command
	events.trigger_done = on_trigger_done
	recorder.stream = pw_stream_new_simple(
		pw_thread_loop_get_loop(loop),
		"audio-capture",
		props,
		events,
		recorder,
	)
	if recorder.stream == nil {return nil, .PipeWireStreamInitFailed}

	recorder.audio_info.info.raw = {
		format   = config.sample_format,
		channels = config.channels,
		rate     = config.sample_rate,
	}

	connect_err := connect_to_stream(
		recorder.stream,
		config.sample_format,
		config.channels,
		config.sample_rate,
	)
	if connect_err != 0 {
		fmt.eprintf("Failed to connect stream: %d\n", connect_err)
		return nil, .CoreConnectFailed
	}

	return recorder, nil
}

Recorder_deinit :: proc(self: ^Recorder) {
	if self.stream != nil {pw_stream_destroy(self.stream)}
	pw_thread_loop_destroy(self.loop)
	pw_deinit()
	free(self)
}

Recorder_start :: proc(self: ^Recorder) -> Recorder_Error {
	if self.stream == nil {return .NotInitialized}
	if self.is_recording {return .AlreadyRecording}
	self.is_recording = true
	has_error := pw_thread_loop_start(self.loop)
	if has_error != 0 {
		fmt.printf("failed to start thread loop %d\n", has_error)
	} else {
		fmt.println("Started loop")
	}
	return nil
}

Recorder_stop :: proc(self: ^Recorder) {
	self.is_recording = false
	pw_thread_loop_stop(self.loop)
	fmt.println("Finished stopping loop")
}

on_process :: proc "c" (user_data: rawptr) {
	context = runtime.default_context()
	recorder := (^Recorder)(user_data)
	buffer := pw_stream_dequeue_buffer(recorder.stream)
	if buffer == nil {return}

	data := (^(pw_buffer))(buffer).buffer
	if data.n_datas == 0 {
		pw_stream_queue_buffer(recorder.stream, buffer)
		return
	}

	samples := slice.from_ptr(
		(^i16)(data.datas[0].data),
		int(data.datas[0].chunk.size / size_of(i16)),
	)

	if recorder.callback != nil {
		recorder.callback(raw_data(samples), i32(len(samples)), recorder.user_data)
	}
	pw_stream_queue_buffer(recorder.stream, buffer)
}

on_param_changed :: proc "c" (user_data: rawptr, id: u32, param: ^spa_pod) {
	context = runtime.default_context()
	recorder := (^Recorder)(user_data)
	if id == 9 && param != nil { 	// SPA_PARAM_Format
		err := parse_format(param, &recorder.audio_info)
		if err < 0 {
			fmt.eprintf("Failed to parse format: %d\n", err)
		} else {
			fmt.printf(
				"Capturing rate: %d, channels %d\n",
				recorder.audio_info.info.raw.rate,
				recorder.audio_info.info.raw.channels,
			)
		}
	} else if id == 10 && param != nil { 	// SPA_PARAM_Latency
		err := parse_latency(param, &recorder.latency)
		if err < 0 {
			fmt.eprintf("Failed to parse latency: %d\n", err)
		} else {
			fmt.printf(
				"Latency: direction %d, min_quantum %f ...\n",
				recorder.latency.direction,
				recorder.latency.min_quantum,
			)
		}
	}
}

on_destroy :: proc "c" (data: rawptr) {
	context = runtime.default_context()
	fmt.println("on_destroyed called")
}

on_state_changed :: proc "c" (
	data: rawptr,
	old: pw_stream_state,
	state: pw_stream_state,
	error: cstring,
) {
	context = runtime.default_context()
	fmt.println("on_state_changed called")
}

on_control_info :: proc "c" (data: rawptr, id: u32, control: ^pw_stream_control) {
	context = runtime.default_context()
	fmt.println("on_control_info called")
}

on_io_changed :: proc "c" (data: rawptr, id: u32, area: rawptr, size: u32) {
	context = runtime.default_context()
	fmt.println("on_io_changed called")
}

on_add_buffer :: proc "c" (data: rawptr, buffer: ^pw_buffer) {
	context = runtime.default_context()
	fmt.println("on_add_buffer called")
}

on_remove_buffer :: proc "c" (data: rawptr, buffer: ^pw_buffer) {
	context = runtime.default_context()
	fmt.println("on_remove_buffer called")
}

on_drained :: proc "c" (data: rawptr) {
	context = runtime.default_context()
	fmt.println("on_drained called")
}

on_command :: proc "c" (data: rawptr, command: ^spa_command) {
	context = runtime.default_context()
	fmt.println("on_command called")
}

on_trigger_done :: proc "c" (data: rawptr) {
	context = runtime.default_context()
	fmt.println("on_trigger_done called")
}
