package audio

import "base:intrinsics"
import "base:runtime"
import "core:mem"
import "core:os"
import "core:simd"
import "core:slice"
import "core:strings"

import rl "vendor:raylib"

Init_Error :: union #shared_nil {
	Recorder_Error,
	os.Error,
}

PlaybackError :: enum {
	NotExistingSound,
}

RecordingError :: enum {
	AlreadyRecording,
	NotRecording,
}

SoundAsset :: enum {
	beep_soft,
	beep_accent,
}

BUFFER_SIZE :: 1024 // f32 * 1024 => 4 Kb
RECORDING_BUFFER_ARENA_SIZE :: 10 * 1024 * 1024 // 40 Mb

Module :: struct {
	loaded_sounds:    [len(SoundAsset)]rl.Sound,
	recorder:         ^Recorder,
	recording_buffer: GrowableRecordingBuffer,
	buffer_used:      uint,
}

Module_init :: proc(assets: []string) -> (self: Module, err: Init_Error) {
	// PipeWire config (default)
	pipewire_config := Recorder_Config {
		sample_rate   = 16000,
		channels      = 1,
		sample_format = 259, // SPA_AUDIO_FORMAT_S16_LE
	}
	recording_buffer := GrowableRecordingBuffer_init(RECORDING_BUFFER_ARENA_SIZE) or_return

	// FIXME is sending an stack allocated object here
	user_data := rawptr(&self)
	recorder := Recorder_init(pipewire_config, audioCallback, user_data) or_return

	loaded_sounds: [len(SoundAsset)]rl.Sound
	for asset, i in assets {
		loaded_sounds[i] = rl.LoadSound(strings.clone_to_cstring(asset))
	}

	self = Module {
		recording_buffer = recording_buffer,
		loaded_sounds    = loaded_sounds,
		buffer_used      = 0,
		recorder         = recorder,
	}
	return self, nil
}

Module_deinit :: proc(self: Module) {
	for sound in self.loaded_sounds {
		rl.UnloadSound(sound)
	}
	Recorder_deinit(self.recorder)
}

start_recording :: proc(self: ^Module) -> Recorder_Error {
	if !self.recorder.is_recording {
		return Recorder_start(self.recorder)
	}
	return nil
}

stop_recording :: proc(self: ^Module) {
	if self.recorder.is_recording {
		Recorder_stop(self.recorder)
	}
}

play_sound :: proc(self: ^Module, sound_asset: SoundAsset) {
	rl.PlaySound(self.loaded_sounds[sound_asset])
}

on_audio_input :: proc(self: ^Module, buffer: []i16) {
	div_factor := f32(32768.0)

	when ODIN_ARCH == .amd64 && intrinsics.has_target_feature("avx2") {
		VECTOR_SIZE :: 16 // 256-bit, 16 i16 samples
		i16x16 :: simd.i16x16
		f32x16 :: simd.f32x16
		vec_div := f32x16{div_factor} // SIMD division vector

		m := len(buffer) - (len(buffer) % VECTOR_SIZE)
		for i := 0; i < m; i += VECTOR_SIZE {
			samples_i16 := simd.from_slice(i16x16, buffer[i:i + VECTOR_SIZE])
			samples_f32 := cast(f32x16)samples_i16
			normalized := intrinsics.simd_div(samples_f32, vec_div)

			for j := 0; j < VECTOR_SIZE; j += 1 {
				err := GrowableRecordingBuffer_write_buffer(&self.recording_buffer, normalized[j])
				if err != nil {
					stop_recording(self)
					return
				}
			}
		}
		// Scalar fallback for remaining samples
		for i := len(buffer) - (len(buffer) % VECTOR_SIZE); i < len(buffer); i += 1 {
			err := GrowableRecordingBuffer_write_buffer(
				&self.recording_buffer,
				f32(buffer[i]) / div_factor,
			)
			if err != nil {
				stop_recording(self)
				return
			}
		}
	} else when ODIN_ARCH == .arm64 && intrinsics.has_target_feature("neon") {
		VECTOR_SIZE :: 8 // 128-bit, 8 i16 samples
		i16x8 :: simd.i16x8
		f32x8 :: simd.f32x8
		vec_div := f32x8{div_factor} // SIMD division vector

		m := len(buffer) - (len(buffer) % VECTOR_SIZE)
		for i := 0; i < m; i += VECTOR_SIZE {
			samples_i16 := simd.from_slice(i16x8, buffer[i:i + VECTOR_SIZE])
			samples_f32 := cast(f32x8)samples_i16
			normalized := intrinsics.simd_div(samples_f32, vec_div)

			for j := 0; j < VECTOR_SIZE; j += 1 {
				err := GrowableRecordingBuffer_write_buffer(&self.recording_buffer, normalized[j])
				if err != nil {
					stop_recording(self)
					return
				}
			}
		}
		// Scalar fallback for remaining samples
		for i := len(buffer) - (len(buffer) % VECTOR_SIZE); i < len(buffer); i += 1 {
			err := GrowableRecordingBuffer_write_buffer(
				&self.recording_buffer,
				f32(buffer[i]) / div_factor,
			)
			if err != nil {
				stop_recording(self)
				return
			}
		}
	} else {
		// no SIMD just process it one by one like a dummy
		for sample in buffer {
			err := GrowableRecordingBuffer_write(&self.recording_buffer, f32(sample) / 32768.0)
			if err != nil {
				stop_recording(self)
			}
		}
		return
	}

}

audioCallback :: proc "c" (buffer: rawptr, n_samples: i32, user_data: rawptr) {
	context = runtime.default_context()
	self := (^Module)(user_data)
	buf_slice := slice.from_ptr((^i16)(buffer), int(n_samples))
	on_audio_input(self, buf_slice)
}
