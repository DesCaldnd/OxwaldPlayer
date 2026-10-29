// Internal C++ view of the mel front-end (exposed for native tests).
#ifndef OXW_MEL_H
#define OXW_MEL_H

#include <vector>

namespace oxw {

struct MelBand {
  int first_bin;               // first FFT bin with a non-zero weight
  std::vector<float> weights;  // weights for bins first_bin .. first_bin + size - 1
};

// 96 Slaney / unit_tri mel bands over the 257 bins of a 512-point FFT at 16 kHz.
const std::vector<MelBand>& mel_filterbank();
// Symmetric Hann window of 512 samples (float32 values, as Essentia / the NumPy reference).
const std::vector<float>& hann_window();

}  // namespace oxw

#endif  // OXW_MEL_H
