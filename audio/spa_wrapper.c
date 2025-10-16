// spa_wrapper.c
#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>
#include <pipewire/pipewire.h>
#include <pipewire/loop.h>
#include <spa/pod/builder.h>
#include <spa/pod/pod.h>
#include <spa/pod/parser.h>
#include <spa/param/audio/format.h>
#include <spa/param/audio/format-utils.h>
#include <spa/param/latency.h>
#include <spa/param/latency-utils.h>
#include <spa/param/props.h>


int iterate_loop(struct pw_loop *loop) {
    // Enter the loop
    pw_loop_enter(loop);

    // Main event loop
    printf("Running PipeWire loop...\n");
    while (1) {
        int ret = pw_loop_iterate(loop, -1); // -1 infinite timeout
        if (ret < 0) {
            fprintf(stderr, "pw_loop_iterate failed: %d\n", ret);
            return -1;
        }
        if (ret == 0) {
            /* No events processed, continue */
            continue;
        }
        printf("events processed\n");
    }

    // Cleanup
    pw_loop_leave(loop);
    return 0;
}

int connect_to_stream(struct pw_stream *stream, uint32_t audio_format, uint32_t channels, uint32_t rate) {
    uint8_t buffer[1024];
    struct spa_pod_builder b = SPA_POD_BUILDER_INIT(buffer, sizeof(buffer));
    const struct spa_pod *params[1];
    // might be allocating something that we need to deallocate
    params[0] = spa_format_audio_raw_build(&b, SPA_PARAM_EnumFormat,
                        &SPA_AUDIO_INFO_RAW_INIT(
                            .format = audio_format,
                            .channels = channels,
                            .rate = rate ));
    return pw_stream_connect(stream,
                          PW_DIRECTION_INPUT,
                          PW_ID_ANY,
                          PW_STREAM_FLAG_AUTOCONNECT |
                          PW_STREAM_FLAG_MAP_BUFFERS |
                          PW_STREAM_FLAG_RT_PROCESS,
                          params, 1);
}

int parse_latency(const struct spa_pod *param, struct spa_latency_info *latency) {
    uint32_t pod_type;

    // Check if the pod is an Object of type SPA_TYPE_OBJECT_ParamLatency
    if (spa_pod_is_object(param) &&
        SPA_POD_OBJECT_TYPE(param) == SPA_TYPE_OBJECT_ParamLatency) {
        // Parse the object properties
        if (spa_pod_parse_object(param,
                                 SPA_TYPE_OBJECT_ParamLatency, &pod_type,
                                 SPA_PARAM_LATENCY_direction, SPA_POD_OPT_Int(&latency->direction),
                                 SPA_PARAM_LATENCY_minQuantum, SPA_POD_OPT_Float(&latency->min_quantum),
                                 SPA_PARAM_LATENCY_maxQuantum, SPA_POD_OPT_Float(&latency->max_quantum),
                                 SPA_PARAM_LATENCY_minRate, SPA_POD_OPT_Int(&latency->min_rate),
                                 SPA_PARAM_LATENCY_maxRate, SPA_POD_OPT_Int(&latency->max_rate),
                                 SPA_PARAM_LATENCY_minNs, SPA_POD_OPT_Long(&latency->min_ns),
                                 SPA_PARAM_LATENCY_maxNs, SPA_POD_OPT_Long(&latency->max_ns),
                                 0) < 0) {
            return -1;
        }
    } else {
        return -2;
    }
    return 0;
}

int parse_format(const struct spa_pod *param, struct spa_audio_info *audio_info) {
    if (spa_format_parse(param, &audio_info->media_type, &audio_info->media_subtype) < 0)
        return -1;

    /* only accept raw audio */
    if (audio_info->media_type != SPA_MEDIA_TYPE_audio ||
        audio_info->media_subtype != SPA_MEDIA_SUBTYPE_raw)
        return -2;

    /* call a helper function to parse the format for us. */
    return spa_format_audio_raw_parse(param, &audio_info->info.raw);
}
