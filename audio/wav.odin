package audio

import "core:encoding/endian"
import "core:fmt"
import "core:mem"
import "core:os"
import "core:slice"

WavError :: enum {
	InvalidWavFile,
	UnsupportedFormat,
}

Wav_Error :: union #shared_nil {
	WavError,
	os.Error,
}

RiffHeader :: struct {
	magic:  [4]u8,
	size:   u32,
	format: [4]u8,
}

WaveChunk :: struct {
	chunk_id:   [4]u8,
	chunk_size: u32,
}

WaveFormatType :: enum u16 {
	Unknown,
	PCM,
	MS_ADPCM,
	IEEEFloatingPoint,
	ALAW = 6,
	MULAW,
	IMA_ADPCM = 0x11,
	GSM610 = 0x31,
	MPEG = 0x50,
	MPEGLAYER3 = 0x55,
}

WaveFormat :: struct {
	format_tag:        WaveFormatType,
	channels:          u16,
	samples_per_sec:   u32,
	avg_bytes_per_sec: u32,
	block_align:       u16,
	bits_per_sample:   u16,
}

read_pcm_i16_wav_file :: proc(
	path: string,
	allocator := context.allocator,
) -> (
	samples: []i16,
	err: Wav_Error,
) {
	file := os.open(path) or_return
	defer os.close(file)

	header: RiffHeader
	n, read_err := os.read(file, header.magic[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	if header.magic != "RIFF" {
		return nil, .InvalidWavFile
	}

	size_buf: [4]u8
	n, read_err = os.read(file, size_buf[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	header.size = endian.get_u32(size_buf[:], endian.Byte_Order.Little) or_else 0

	n, read_err = os.read(file, header.format[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	if header.format != "WAVE" {return nil, .InvalidWavFile}

	chunk: WaveChunk
	n, read_err = os.read(file, chunk.chunk_id[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	if chunk.chunk_id != "fmt " {return nil, .InvalidWavFile}

	chunk_size_buf: [4]u8
	n, read_err = os.read(file, chunk_size_buf[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	chunk.chunk_size = endian.get_u32(chunk_size_buf[:], endian.Byte_Order.Little) or_else 0
	if chunk.chunk_size == 0 {return nil, .InvalidWavFile}

	format: WaveFormat
	format_buf: [2]u8
	n, read_err = os.read(file, format_buf[:])
	if read_err != nil || n != 2 {return nil, .InvalidWavFile}
	format_tag_raw := endian.get_u16(format_buf[:], endian.Byte_Order.Little) or_else 0
	format.format_tag = WaveFormatType(format_tag_raw)
	if format.format_tag != .PCM {return nil, .UnsupportedFormat}

	n, read_err = os.read(file, format_buf[:])
	if read_err != nil || n != 2 {return nil, .InvalidWavFile}
	format.channels = endian.get_u16(format_buf[:], endian.Byte_Order.Little) or_else 0
	if format.channels != 1 {return nil, .UnsupportedFormat}

	samples_per_sec_buf: [4]u8
	n, read_err = os.read(file, samples_per_sec_buf[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	format.samples_per_sec =
		endian.get_u32(samples_per_sec_buf[:], endian.Byte_Order.Little) or_else 0
	if format.samples_per_sec != 16000 {return nil, .UnsupportedFormat}

	avg_bytes_buf: [4]u8
	n, read_err = os.read(file, avg_bytes_buf[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	format.avg_bytes_per_sec = endian.get_u32(avg_bytes_buf[:], endian.Byte_Order.Little) or_else 0

	block_align_buf: [2]u8
	n, read_err = os.read(file, block_align_buf[:])
	if read_err != nil || n != 2 {return nil, .InvalidWavFile}
	format.block_align = endian.get_u16(block_align_buf[:], endian.Byte_Order.Little) or_else 0

	bits_per_sample_buf: [2]u8
	n, read_err = os.read(file, bits_per_sample_buf[:])
	if read_err != nil || n != 2 {return nil, .InvalidWavFile}
	format.bits_per_sample =
		endian.get_u16(bits_per_sample_buf[:], endian.Byte_Order.Little) or_else 0
	if format.bits_per_sample != 16 {return nil, .UnsupportedFormat}

	n, read_err = os.read(file, chunk.chunk_id[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	if chunk.chunk_id != "data" {return nil, .InvalidWavFile}

	data_size_buf: [4]u8
	n, read_err = os.read(file, data_size_buf[:])
	if read_err != nil || n != 4 {return nil, .InvalidWavFile}
	chunk.chunk_size = endian.get_u32(data_size_buf[:], endian.Byte_Order.Little) or_else 0
	if chunk.chunk_size == 0 {return nil, .InvalidWavFile}

	raw_data := make([]u8, chunk.chunk_size)
	defer delete(raw_data, allocator)
	n, read_err = os.read(file, raw_data)
	if read_err != nil || u32(n) != chunk.chunk_size {return nil, .InvalidWavFile}

	samples = make([]i16, chunk.chunk_size / size_of(i16))
	for i := 0; i < len(raw_data); i += 2 {
		samples[i / 2] = endian.get_i16(raw_data[i:], endian.Byte_Order.Little) or_else 0
	}

	return samples, nil
}

