// spa_wrapper.h
#ifndef SPA_WRAPPER_H
#define SPA_WRAPPER_H

#include <spa/pod/builder.h>
#include <pipewire/pipewire.h>

int iterate_loop(struct pw_loop *loop);
int connect_to_stream(struct pw_stream *stream, uint32_t audio_format, uint32_t channels, uint32_t rate);
int parse_latency(const struct spa_pod *param, struct spa_latency_info *latency);
int parse_format(const struct spa_pod *param, struct spa_audio_info *audio_info);
#endif