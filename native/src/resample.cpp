// Downmix + band-limited resampling to 16 kHz mono (Kaiser-windowed sinc, polyphase table with
// linear interpolation between phases). Quality: ~80 dB stopband attenuation; for downsampling
// the low-pass cutoff (-6 dB) is 0.92 * 8 kHz = 7.36 kHz, the -80 dB point is ~7.94 kHz (no
// aliasing into the mel range), flat passband below ~6.8 kHz. These parameters were chosen to track
// Essentia's MonoLoader default (Resample quality=1, libsamplerate SINC_MEDIUM): on 10 s of
// synthetic music 44.1 -> 16 kHz the log-mel differs by mean 9e-5, max 0.10 (only the top 2 bands,
// > 7.4 kHz); vs SINC_BEST (quality=0) the top band differs by up to ~0.3.
#include <cmath>
#include <vector>

#include "oxw_native.h"

namespace {

constexpr int kZeroCrossings = 32;      // half-width of the prototype sinc, in zero crossings
constexpr int kPhases = 512;            // table points per zero crossing
constexpr double kRolloff = 0.92;       // cutoff as a fraction of the lower Nyquist frequency
constexpr double kKaiserBeta = 8.6;     // ~80 dB stopband
constexpr double kPi = 3.14159265358979323846;

double bessel_i0(double x) {
  double sum = 1.0, term = 1.0;
  const double q = x * x / 4.0;
  for (int k = 1; k < 200; ++k) {
    term *= q / (static_cast<double>(k) * k);
    sum += term;
    if (term < sum * 1e-17) break;
  }
  return sum;
}

// h(u) = sinc(u) * kaiser(u / Z) sampled at u = i / kPhases, i = 0 .. Z * kPhases (+1 guard).
const std::vector<double>& sinc_table() {
  static const std::vector<double> table = [] {
    const int n = kZeroCrossings * kPhases + 2;
    std::vector<double> t(n, 0.0);
    const double i0b = bessel_i0(kKaiserBeta);
    for (int i = 0; i < n; ++i) {
      const double u = static_cast<double>(i) / kPhases;
      if (u >= kZeroCrossings) break;
      const double r = u / kZeroCrossings;
      const double win = bessel_i0(kKaiserBeta * std::sqrt(1.0 - r * r)) / i0b;
      const double sinc = i == 0 ? 1.0 : std::sin(kPi * u) / (kPi * u);
      t[i] = sinc * win;
    }
    return t;
  }();
  return table;
}

inline double kernel(const std::vector<double>& table, double u) {
  u = std::fabs(u) * kPhases;
  const auto i = static_cast<std::size_t>(u);
  if (i + 1 >= table.size()) return 0.0;
  const double f = u - static_cast<double>(i);
  return table[i] + f * (table[i + 1] - table[i]);
}

}  // namespace

extern "C" {

int64_t oxw_resample_num_out(int64_t n_frames, int32_t in_rate) {
  if (n_frames < 0 || in_rate <= 0) return OXW_E_INVALID_ARG;
  if (n_frames > INT64_MAX / OXW_MEL_SAMPLE_RATE) return OXW_E_OVERFLOW;
  return (n_frames * OXW_MEL_SAMPLE_RATE + in_rate - 1) / in_rate;
}

int64_t oxw_resample_to_16k_mono(const float* interleaved, int64_t n_frames, int32_t channels, int32_t in_rate,
                                 float* out, int64_t out_capacity) {
  if (channels <= 0 || (n_frames > 0 && interleaved == nullptr)) return OXW_E_INVALID_ARG;
  const int64_t needed = oxw_resample_num_out(n_frames, in_rate);
  if (needed < 0 || out == nullptr || out_capacity < needed) return needed;

  // Downmix (mean of channels), in double for the accumulation.
  std::vector<float> mono_buf;
  const float* mono = interleaved;
  if (channels > 1) {
    mono_buf.resize(static_cast<std::size_t>(n_frames));
    for (int64_t i = 0; i < n_frames; ++i) {
      double s = 0.0;
      for (int32_t c = 0; c < channels; ++c) s += interleaved[i * channels + c];
      mono_buf[static_cast<std::size_t>(i)] = static_cast<float>(s / channels);
    }
    mono = mono_buf.data();
  }
  if (in_rate == OXW_MEL_SAMPLE_RATE) {
    for (int64_t i = 0; i < n_frames; ++i) out[i] = mono[i];
    return needed;
  }

  const std::vector<double>& table = sinc_table();
  const double ratio = static_cast<double>(OXW_MEL_SAMPLE_RATE) / in_rate;
  // Cutoff in cycles per input sample; the kernel is evaluated in zero-crossing units u = 2 fc x.
  const double fc = 0.5 * kRolloff * (ratio < 1.0 ? ratio : 1.0);
  const double gain = 2.0 * fc;
  const double half_width = kZeroCrossings / (2.0 * fc);  // in input samples
  for (int64_t i = 0; i < needed; ++i) {
    // Exact position of output sample i on the input time axis: i * in_rate / 16000.
    const int64_t num = i * in_rate;
    const int64_t whole = num / OXW_MEL_SAMPLE_RATE;
    const double t = static_cast<double>(whole) + static_cast<double>(num % OXW_MEL_SAMPLE_RATE) / OXW_MEL_SAMPLE_RATE;
    int64_t j0 = static_cast<int64_t>(std::ceil(t - half_width));
    int64_t j1 = static_cast<int64_t>(std::floor(t + half_width));
    if (j0 < 0) j0 = 0;
    if (j1 > n_frames - 1) j1 = n_frames - 1;
    double acc = 0.0;
    for (int64_t j = j0; j <= j1; ++j) acc += mono[j] * kernel(table, 2.0 * fc * (t - static_cast<double>(j)));
    out[i] = static_cast<float>(acc * gain);
  }
  return needed;
}

}  // extern "C"
