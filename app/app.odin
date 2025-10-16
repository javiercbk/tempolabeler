package app

import "core:mem"
import "core:os"
import "core:slice"

import rl "vendor:raylib"

import "../audio"

default_bpm: f32 : 80.0
WINDOW_WIDTH :: 1200
WINDOW_HEIGHT :: 1000
TARGET_FPS :: 60
TITLE :: "Tempolabeler"
WAVEFORM_HEIGHT :: 200.0

State :: struct {
	audio:                ^audio.Module,
	waveform:             []f32,
	waveform_updated:     bool,
	metronome_bpm:        u8,
	delta_to_hit:         f32,
	marked_samples:       [dynamic]u32,
	delta_accumulator:    f32,
	is_playing_metronome: bool,
	compass_count:        u8,
	waveform_size:        uint,
	// Moved from Renderer
	camera:               rl.Camera2D,
	previous_mouse_pos:   rl.Vector2,
	sample_rate:          u32,
	samples_per_pixel:    f32,
	target_rate_index:    uint,
}

State_init :: proc(audio: ^audio.Module, wav_buffer: []i16) -> (State, os.Error) {
	waveform: []f32
	waveform_size: uint = 0
	marked_samples: [dynamic]u32
	waveform_updated := false
	if len(wav_buffer) > 0 {
		waveform = make([]f32, len(wav_buffer))
		for sample, i in wav_buffer {
			waveform[i] = f32(sample) / 32768.0
		}
		waveform_size = len(wav_buffer)
		marked_samples = make([dynamic]u32, 0, max(1, (waveform_size / 16000) * 2))
		waveform_updated = true
	} else {
		waveform = make([]f32, 16000 * 120)
		marked_samples = make([dynamic]u32)
	}

	return State {
			metronome_bpm = u8(default_bpm),
			delta_to_hit = 60 / default_bpm,
			delta_accumulator = 0.0,
			is_playing_metronome = false,
			compass_count = 0,
			marked_samples = marked_samples,
			audio = audio,
			waveform = waveform,
			waveform_size = waveform_size,
			waveform_updated = waveform_updated,
			// Renderer state
			camera = rl.Camera2D {
				target = rl.Vector2{0, 0},
				offset = rl.Vector2{0, WAVEFORM_HEIGHT / 2},
				zoom = 1.0,
				rotation = 0,
			},
			previous_mouse_pos = {0, 0},
			sample_rate = 16000,
			samples_per_pixel = 16000 / 100,
			target_rate_index = 1,
		}, nil
}

State_deinit :: proc(self: ^State) {
	delete(self.waveform)
	delete(self.marked_samples)
}

mark_sample :: proc(self: ^State, marked_sample: f32) {
	append(&self.marked_samples, u32(marked_sample))
}

toggle_playing_metronome :: proc(self: ^State) {
	self.is_playing_metronome = !self.is_playing_metronome
}

is_recording :: proc(self: ^State) -> bool {
	return self.audio.recorder.is_recording
}

start_stop_recording :: proc(self: ^State) -> audio.Recorder_Error {
	if is_recording(self) {
		audio.stop_recording(self.audio)
	} else {
		audio.start_recording(self.audio) or_return
	}
	return nil
}

State_update :: proc(self: ^State, delta_time: f32) {
	if self.is_playing_metronome {
		if self.delta_accumulator >= self.delta_to_hit {
			self.delta_accumulator -= self.delta_to_hit
			if self.compass_count == 0 {
				audio.play_sound(self.audio, .beep_accent)
			} else {
				audio.play_sound(self.audio, .beep_soft)
			}
			self.compass_count = (self.compass_count + 1) % 4
		} else {
			self.delta_accumulator += delta_time
		}
	}
	if is_recording(self) {
		self.waveform_updated = true
	} else {
		self.waveform_updated = true
	}
}
