// Analysis fragment placement (spec §7.1 step 1): 3 x 10 s at 25 / 50 / 75 % of the track.
#include "oxw_native.h"

namespace {

// Start of a fragment of length f centred at num/den of d, clamped into [0, d - f].
int64_t centred_start(int64_t d, int64_t f, int64_t num, int64_t den) {
  int64_t s = d / den * num + (d % den) * num / den - f / 2;
  if (s > d - f) s = d - f;
  if (s < 0) s = 0;
  return s;
}

}  // namespace

extern "C" {

int32_t oxw_fragment_offsets(int64_t duration_ms, int64_t fragment_ms, int64_t* out_pairs, int32_t capacity_pairs) {
  if (fragment_ms <= 0 || capacity_pairs < 0) return OXW_E_INVALID_ARG;
  const int64_t d = duration_ms, f = fragment_ms;
  int64_t starts[3];
  int32_t n = 0;
  int64_t len = f;
  if (d <= 0) {
    n = 0;
  } else if (d < f) {
    n = 1;
    starts[0] = 0;
    len = d;
  } else if (d < 2 * f) {
    n = 1;
    starts[0] = centred_start(d, f, 1, 2);
  } else if (d < 3 * f) {
    n = 2;
    starts[0] = centred_start(d, f, 1, 4);
    starts[1] = centred_start(d, f, 3, 4);
  } else {
    n = 3;
    for (int k = 0; k < 3; ++k) starts[k] = centred_start(d, f, k + 1, 4);
  }
  if (out_pairs != nullptr && capacity_pairs >= n) {
    for (int32_t k = 0; k < n; ++k) {
      out_pairs[2 * k] = starts[k];
      out_pairs[2 * k + 1] = len;
    }
  }
  return n;
}

}  // extern "C"
