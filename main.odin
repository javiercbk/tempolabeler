package main

import "core:fmt"
import "core:os"
import "core:time"

import rl "vendor:raylib"

import app "app"
import audio "audio"
import ui "ui"

main :: proc() {
	args := os.args[1:]
	wav_file_path: string = ""
	if len(args) > 0 {
		wav_file_path = args[0]
	}

	wav_buffer: []i16
	if wav_file_path != "" {
		err: audio.Wav_Error
		wav_buffer, err = audio.read_pcm_i16_wav_file(wav_file_path)
		if err != nil {
			fmt.println("Error reading WAV file")
			os.exit(1)
		}
	}
	rl.InitWindow(app.WINDOW_WIDTH, app.WINDOW_HEIGHT, app.TITLE)
	defer rl.CloseWindow()

	rl.SetTargetFPS(app.TARGET_FPS)

	rl.InitAudioDevice()
	defer rl.CloseAudioDevice()

	for !rl.IsAudioDeviceReady() {
		rl.TraceLog(.INFO, "Waiting for audio device...")
		time.sleep(5 * time.Millisecond)
	}

	sound_assets := []string{"assets/sounds/click_soft.wav", "assets/sounds/click_accent.wav"}

	audio_module, audio_err := audio.Module_init(sound_assets[:])
	if audio_err != nil {
		fmt.eprintf("Error initializing audio: %v\n", audio_err)
		os.exit(1)
	}
	defer audio.Module_deinit(audio_module)

	state, state_err := app.State_init(&audio_module, wav_buffer)
	if state_err != nil {
		fmt.eprintf("Error initializing app state: %v\n", state_err)
		os.exit(1)
	}
	defer app.State_deinit(&state)

	if len(wav_buffer) > 0 {
		delete(wav_buffer)
	}

	for !rl.WindowShouldClose() {
		delta_time := rl.GetFrameTime()
		app.State_update(&state, delta_time)
		ui.render(&state, delta_time)
		free_all(context.temp_allocator)
	}
	audio.stop_recording(&audio_module)
}
