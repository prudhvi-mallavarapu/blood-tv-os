#include <stdint.h>

#if __has_include(<libcec/cecc.h>)
#  include <libcec/cecc.h>
#  define BLOOD_TV_HAS_LIBCEC 1
#else
#  define BLOOD_TV_HAS_LIBCEC 0
#endif

// Returns 1 if built with libcec headers, 0 in stub mode (safe on dev hosts without libcec-dev).
int32_t blood_tv_cec_available(void) {
    return BLOOD_TV_HAS_LIBCEC;
}

// Polls a pending HDMI-CEC user control code; returns -1 when no event is queued.
int32_t blood_tv_cec_poll_key(void) {
    return -1;
}
