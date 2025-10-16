package ui

import "core:fmt"
import "core:math"
import "core:mem"
import "core:strings"

//import rg "vendor:raygui"
import rl "vendor:raylib"

import app "../app"

target_rates := []f32{160, 1600, 2000, 5000, 16000, 160000}
target_rates_relation := [6][6]f32 {
	{1, 10, 12.5, 31.25, 100, 1000},
	{0.1, 1, 1.25, 3.125, 10, 100},
	{0.08, 0.8, 1, 2.5, 8, 80},
	{0.032, 0.32, 0.4, 1, 3.2, 32},
	{0.01, 0.1, 0.125, 0.3125, 1, 10},
	{0.001, 0.01, 0.0125, 0.03125, 0.1, 1},
}

render :: proc(state: ^app.State, delta_time: f32) {
	waveform_viewport_rect := rl.Rectangle {
		x      = 0,
		y      = 0,
		width  = f32(app.WINDOW_WIDTH),
		height = app.WAVEFORM_HEIGHT,
	}
	mouse_pos := rl.GetMousePosition()
	mouse_at_sample := (mouse_pos.x + state.camera.target.x) * state.samples_per_pixel
	mouse_in_viewport := rl.CheckCollisionPointRec(mouse_pos, waveform_viewport_rect)

	if mouse_in_viewport {
		if rl.IsMouseButtonPressed(.LEFT) {
			// add mark
		} else if rl.IsMouseButtonDown(.LEFT) {
			delta := state.previous_mouse_pos - mouse_pos
			state.camera.target.x += delta.x / state.camera.zoom
			if state.camera.target.x < 0 {state.camera.target.x = 0}
			state.previous_mouse_pos = mouse_pos
			state.waveform_updated = true
		}
		state.previous_mouse_pos = mouse_pos
		wheel_move := rl.GetMouseWheelMove()
		if wheel_move != 0 {
			wheel_delta := i8(wheel_move)
			current_target_rate_index := state.target_rate_index
			new_index := max(
				0,
				min(len(target_rates) - 1, int(state.target_rate_index) + int(wheel_delta)),
			)
			if int(current_target_rate_index) != new_index {
				state.target_rate_index = uint(new_index)
				target_rate := target_rates[state.target_rate_index]
				state.samples_per_pixel = f32(state.sample_rate) / target_rate
				relation :=
					target_rates_relation[current_target_rate_index][state.target_rate_index]
				new_mouse_at_sample :=
					(mouse_pos.x + state.camera.target.x) * state.samples_per_pixel
				new_x_pos := (mouse_at_sample - new_mouse_at_sample) / state.samples_per_pixel
				state.camera.target.x += new_x_pos
				if state.camera.target.x < 0 {state.camera.target.x = 0}
				state.waveform_updated = true
			}
		}
	}

	if app.is_recording(state) {
		renderable_points := make([]rl.Vector2, (app.WINDOW_WIDTH * 2) + 2, context.temp_allocator)
		renderable_points_size: uint = 0
		lower_bound, upper_bound := calculate_bounds(
			state.audio.recording_buffer.curr_buffer.used,
			app.WINDOW_WIDTH,
			state.camera.target.x,
			state.samples_per_pixel,
		)
		renderable_points_size = write_renderable_points(
			renderable_points,
			state.audio.recording_buffer.curr_buffer.buffer[lower_bound:upper_bound],
			app.WAVEFORM_HEIGHT,
			u32(app.WINDOW_WIDTH),
			state.camera.target.x,
			state.samples_per_pixel,
		)
		rl.BeginDrawing()
		defer rl.EndDrawing()

		rl.ClearBackground(rl.RAYWHITE)
		rl.DrawLine(
			0,
			i32(app.WAVEFORM_HEIGHT / 2),
			app.WINDOW_WIDTH,
			i32(app.WAVEFORM_HEIGHT / 2),
			rl.GREEN,
		)

		rl.BeginScissorMode(
			i32(waveform_viewport_rect.x),
			i32(waveform_viewport_rect.y),
			i32(waveform_viewport_rect.width),
			i32(waveform_viewport_rect.height),
		)
		rl.BeginMode2D(state.camera)

		if state.samples_per_pixel == 1 {
			for i in 0 ..< renderable_points_size {
				rl.DrawLineBezier(renderable_points[i], renderable_points[i + 1], 1, rl.BLUE)
			}
		} else if state.samples_per_pixel < 1 {
			point_index: uint = 0
			for point_index < renderable_points_size {
				rl.DrawLineStrip(&renderable_points[point_index], 2, rl.BLUE)
				point_index += 2
			}
		} else {
			rl.DrawLineStrip(&renderable_points[0], i32(renderable_points_size), rl.BLUE)
		}

		rl.EndMode2D()
		rl.EndScissorMode()

		if mouse_in_viewport {
			buf: [256]u8
			str := fmt.bprintf(
				buf[:],
				"sample %f target_rate %f",
				mouse_at_sample,
				target_rates[state.target_rate_index],
			)
			rl.DrawText(cstring(raw_data(str)), 0, i32(app.WAVEFORM_HEIGHT + 10), 20, rl.BLACK)
		}

		rl.DrawLine(0, 0, app.WINDOW_WIDTH, 0, rl.BLACK)
		rl.DrawLine(
			0,
			i32(app.WAVEFORM_HEIGHT),
			app.WINDOW_WIDTH,
			i32(app.WAVEFORM_HEIGHT),
			rl.BLACK,
		)
	} else if len(state.waveform) != 0 {
		renderable_points := make([]rl.Vector2, (app.WINDOW_WIDTH * 2) + 2, context.temp_allocator)
		renderable_points_size: uint = 0
		if state.waveform_updated {
			lower_bound, upper_bound := calculate_bounds(
				len(state.waveform),
				app.WINDOW_WIDTH,
				state.camera.target.x,
				state.samples_per_pixel,
			)
			drawable_waveform := state.waveform[lower_bound:upper_bound]
			renderable_points_size = write_renderable_points(
				renderable_points,
				drawable_waveform,
				app.WAVEFORM_HEIGHT,
				u32(app.WINDOW_WIDTH),
				state.camera.target.x,
				state.samples_per_pixel,
			)
			state.waveform_updated = false
		}

		rl.BeginDrawing()
		defer rl.EndDrawing()

		rl.ClearBackground(rl.RAYWHITE)
		rl.DrawLine(
			0,
			i32(app.WAVEFORM_HEIGHT / 2),
			app.WINDOW_WIDTH,
			i32(app.WAVEFORM_HEIGHT / 2),
			rl.GREEN,
		)

		rl.BeginScissorMode(
			i32(waveform_viewport_rect.x),
			i32(waveform_viewport_rect.y),
			i32(waveform_viewport_rect.width),
			i32(waveform_viewport_rect.height),
		)
		rl.BeginMode2D(state.camera)

		if state.samples_per_pixel == 1 {
			for i in 0 ..< renderable_points_size {
				rl.DrawLineBezier(renderable_points[i], renderable_points[i + 1], 1, rl.BLUE)
			}
		} else if state.samples_per_pixel < 1 {
			point_index: uint = 0
			for point_index < renderable_points_size {
				rl.DrawLineStrip(&renderable_points[point_index], 2, rl.BLUE)
				point_index += 2
			}
		} else {
			rl.DrawLineStrip(&renderable_points[0], i32(renderable_points_size), rl.BLUE)
		}

		rl.EndMode2D()
		rl.EndScissorMode()

		if mouse_in_viewport {
			buf: [256]u8
			str := fmt.bprintf(
				buf[:],
				"sample %f target_rate %f",
				mouse_at_sample,
				target_rates[state.target_rate_index],
			)
			rl.DrawText(cstring(raw_data(str)), 0, i32(app.WAVEFORM_HEIGHT + 10), 20, rl.BLACK)
		}

		rl.DrawLine(0, 0, app.WINDOW_WIDTH, 0, rl.BLACK)
		rl.DrawLine(
			0,
			i32(app.WAVEFORM_HEIGHT),
			app.WINDOW_WIDTH,
			i32(app.WAVEFORM_HEIGHT),
			rl.BLACK,
		)
	}

	button_text := "Rec"
	if app.is_recording(state) {button_text = "Stop"}
	audio_rec_button_bounds := rl.Rectangle {
		x      = f32(app.WINDOW_WIDTH / 2 - 100),
		y      = app.WAVEFORM_HEIGHT + 50,
		width  = 100,
		height = 50,
	}
	if rl.GuiButton(audio_rec_button_bounds, strings.unsafe_string_to_cstring(button_text)) {
		err := app.start_stop_recording(state)
		if err != nil {
			fmt.println("failed to start/stop recording")
		}
	}

	// metronome_text := "play metronome"
	// if state.is_playing_metronome {metronome_text = "stop metronome"}
	// bpm_button_bounds := rl.Rectangle {
	// 	x      = f32(app.WINDOW_WIDTH / 2 + 100),
	// 	y      = app.WAVEFORM_HEIGHT + 50,
	// 	width  = 100,
	// 	height = 50,
	// }
	// if rl.GuiButton(bpm_button_bounds, strings.unsafe_string_to_cstring(metronome_text)) {
	//     app.State_toggle_playing_metronome(state)
	// }
}

write_renderable_points :: proc(
	renderable_points: []rl.Vector2,
	drawable_waveform: []f32,
	waveform_height: f32,
	_: u32,
	x_offset: f32,
	samples_per_pixel: f32,
) -> uint {
	renderable_points_size: uint = 0
	mem.set(raw_data(renderable_points), 0, len(renderable_points) * size_of(rl.Vector2))
	current_point_index: uint = 0
	from_index: uint = 0
	if samples_per_pixel == 1.0 {
		for sample, index in drawable_waveform {
			renderable_points[index] = rl.Vector2{f32(index) + x_offset, sample * waveform_height}
		}
		return len(drawable_waveform) - 1
	} else if samples_per_pixel < 1 {
		pixels_between_samples := uint(math.floor(1.0 / samples_per_pixel))
		sample_index: uint = 0
		next_sample := sample_index * pixels_between_samples
		for sample_index < len(drawable_waveform) {
			sample := drawable_waveform[sample_index]
			renderable_points[renderable_points_size] = rl.Vector2 {
				f32(next_sample) + x_offset,
				0.0,
			}
			renderable_points[renderable_points_size + 1] = rl.Vector2 {
				f32(next_sample) + x_offset,
				sample * waveform_height,
			}
			renderable_points_size += 2
			sample_index += 1
			next_sample = sample_index * pixels_between_samples
		}
		return renderable_points_size
	}
	floored_samples_per_pixel := uint(math.floor(samples_per_pixel))
	for from_index < len(drawable_waveform) &&
	    len(renderable_points) > int(renderable_points_size) + 1 {
		next_index := min(uint(len(drawable_waveform)), from_index + floored_samples_per_pixel)
		window := drawable_waveform[from_index:next_index]
		from_index = next_index
		if len(window) > 0 {
			min_val: f32 = 1.0
			max_val: f32 = -1.0
			for sample in window {
				if min_val > sample {min_val = sample}
				if max_val < sample {max_val = sample}
			}
			renderable_points[renderable_points_size] = rl.Vector2 {
				f32(current_point_index) + x_offset,
				min_val * waveform_height,
			}
			renderable_points[renderable_points_size + 1] = rl.Vector2 {
				f32(current_point_index) + x_offset,
				max_val * waveform_height,
			}
			renderable_points_size += 2
			current_point_index += 1
		}
	}
	return renderable_points_size
}

calculate_bounds :: proc(
	total_samples: int,
	drawable_width: u32,
	x_offset: f32,
	samples_per_pixel: f32,
) -> (
	int,
	int,
) {
	lower_bound_in_sample: int
	drawable_length_in_sample: int
	upper_bound_in_sample: int
	if samples_per_pixel < 1 {
		pixels_between_samples := 1.0 / samples_per_pixel
		lower_bound_in_sample = int(x_offset * samples_per_pixel)
		drawable_length_in_sample = int(f32(drawable_width) / pixels_between_samples)
	} else {
		lower_bound_in_sample = int(x_offset * samples_per_pixel)
		drawable_length_in_sample = int(f32(drawable_width) * samples_per_pixel)
	}
	upper_bound_in_sample = drawable_length_in_sample + lower_bound_in_sample
	lower_bound_in_sample = min(lower_bound_in_sample, total_samples)
	upper_bound_in_sample = min(upper_bound_in_sample, total_samples)
	return lower_bound_in_sample, upper_bound_in_sample
}
