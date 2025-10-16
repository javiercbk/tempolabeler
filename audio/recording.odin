package audio

import "base:runtime"
import "core:mem"
import "core:os"
import "core:testing"

BufferSingleLinkedList :: struct {
	buffer: []f32,
	used:   int,
	next:   ^BufferSingleLinkedList,
}

BufferSingleLinkedList_init :: proc(size: int) -> (^BufferSingleLinkedList, os.Error) {
	bsll := new(BufferSingleLinkedList)
	buffer := make([]f32, size)
	bsll.buffer = buffer
	bsll.next = nil
	bsll.used = 0
	return bsll, nil
}

BufferSingleLinkedList_deinit :: proc(self: ^BufferSingleLinkedList) {
	current := self
	for current != nil {
		next := current.next
		delete(current.buffer)
		free(current)
		current = next
	}
}

GrowableRecordingBuffer :: struct {
	first_buffer: ^BufferSingleLinkedList,
	curr_buffer:  ^BufferSingleLinkedList,
	buffer_size:  int,
	len:          int,
}

GrowableRecordingBuffer_init :: proc(
	buffer_size: int,
) -> (
	grow_buf: GrowableRecordingBuffer,
	err: os.Error,
) {
	buffer_list := BufferSingleLinkedList_init(buffer_size) or_return
	return GrowableRecordingBuffer {
			buffer_size = buffer_size,
			first_buffer = buffer_list,
			curr_buffer = buffer_list,
		},
		nil
}

GrowableRecordingBuffer_deinit :: proc(self: GrowableRecordingBuffer) {
	BufferSingleLinkedList_deinit(self.first_buffer)
}

grow_buffer :: proc(self: ^GrowableRecordingBuffer) -> os.Error {
	new_current_buffer, err := BufferSingleLinkedList_init(self.buffer_size)
	if err != nil {return err}
	self.curr_buffer.next = new_current_buffer
	self.curr_buffer = new_current_buffer
	return nil
}

GrowableRecordingBuffer_write :: proc(self: ^GrowableRecordingBuffer, sample: f32) -> os.Error {
	if self.curr_buffer.used == len(self.curr_buffer.buffer) {
		grow_buffer(self) or_return
	}
	self.curr_buffer.buffer[self.curr_buffer.used] = sample
	self.curr_buffer.used += 1
	self.len += 1
	return nil
}


GrowableRecordingBuffer_write_buffer :: proc(
	self: ^GrowableRecordingBuffer,
	samples: []f32,
) -> os.Error {
	available := len(self.curr_buffer.buffer) - self.curr_buffer.used
	if available > 0 {
		runtime.mem_copy_non_overlapping(
			raw_data(self.curr_buffer.buffer[self.curr_buffer.used:]),
			raw_data(samples[0:available]),
			available,
		)
		self.curr_buffer.used += available
		self.len += len(samples)
	}
	if available < len(samples) {
		grow_buffer(self) or_return
		return GrowableRecordingBuffer_write_buffer(self, samples[max(0, available):])
	}
	return nil
}

copy_to_buffer :: proc(self: ^GrowableRecordingBuffer, buffer: []f32, from: int) -> int {
	if self.len <= from {return 0}
	from_node := from / self.buffer_size
	node := self.first_buffer
	cur_node: int = 0
	for cur_node < from_node {
		node = node.next
		cur_node += 1
	}
	base_len := from - (self.buffer_size * from_node)
	last_index := min(node.used, len(buffer) + base_len)
	buffer_last_index := min(len(buffer), last_index - base_len)
	mem.copy(
		raw_data(buffer[:buffer_last_index]),
		raw_data(node.buffer[base_len:last_index]),
		buffer_last_index * size_of(f32),
	)
	copied := last_index - base_len
	for len(buffer) > copied && node.used == len(node.buffer) && node.next != nil {
		node = node.next
		last_index = min(len(buffer) - copied, node.used)
		buffer_last_index = min(len(buffer), last_index + copied)
		mem.copy(
			raw_data(buffer[copied:buffer_last_index]),
			raw_data(node.buffer[:last_index]),
			last_index * size_of(f32),
		)
		copied += last_index
	}
	return copied
}

to_buffer :: proc(self: ^GrowableRecordingBuffer) -> []f32 {
	buffer := make([]f32, self.len)
	index: int = 0
	current := self.first_buffer
	for current != nil {
		next := current.next
		last_buffer_index := min(len(buffer), current.used + index)
		mem.copy(
			raw_data(buffer[index:last_buffer_index]),
			raw_data(current.buffer[:current.used]),
			(last_buffer_index - index) * size_of(f32),
		)
		index += len(current.buffer)
		current = next
	}
	return buffer
}

// Test (Odin test syntax)
@(test)
test_growable_recording_buffer :: proc(t: ^testing.T) {
	buffer_size := 4
	grb, err := GrowableRecordingBuffer_init(buffer_size)
	assert(err == nil)
	defer GrowableRecordingBuffer_deinit(grb)

	GrowableRecordingBuffer_write(&grb, 1.0)
	GrowableRecordingBuffer_write(&grb, 2.0)
	GrowableRecordingBuffer_write(&grb, 3.0)
	GrowableRecordingBuffer_write(&grb, 4.0)
	assert(grb.len == 4)

	GrowableRecordingBuffer_write(&grb, 5.0)
	assert(grb.len == 5)

	// More tests similar to Zig...
}
