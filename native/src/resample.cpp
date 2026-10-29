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
constexpr int64_t kMaxTableSize = int64_t{1} << 18;  // precomputed polyphase coefficients (doubles)

int64_t gcd64(int64_t a, int64_t b) {
  while (b != 0) {
    const int64_t t = a % b;
    a = b;
    b = t;
  }
  return a;
}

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

inline double sanitize(float v) {
  if (!(v == v) || std::isinf(v)) return 0.0;
  return v > 1.0f ? 1.0 : (v < -1.0f ? -1.0 : static_cast<double>(v));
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

  // Downmix (mean of channels), in double for the accumulation. Non-finite samples count as silence and the rest is
  // clamped to [-1, 1]: a single NaN would otherwise spread through the filter, the FFT and every model.
  std::vector<float> mono_buf(static_cast<std::size_t>(n_frames));
  const float* mono = mono_buf.data();
  for (int64_t i = 0; i < n_frames; ++i) {
    double s = 0.0;
    for (int32_t c = 0; c < channels; ++c) s += sanitize(interleaved[i * channels + c]);
    mono_buf[static_cast<std::size_t>(i)] = static_cast<float>(s / channels);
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
  const int64_t width = static_cast<int64_t>(std::floor(2.0 * half_width)) + 2;

  // Output sample i sits at input time i * in_rate / 16000 = whole + frac, frac = phase * g / 16000.
  // There are only L = 16000 / g distinct fractions, so for common rates (44.1k: L = 160,
  // 48k: L = 1) all coefficients are precomputed once; otherwise they are computed per output
  // sample with exactly the same arithmetic.
  const int64_t g = gcd64(in_rate, OXW_MEL_SAMPLE_RATE);
  const int64_t phases = OXW_MEL_SAMPLE_RATE / g;
  const bool precompute = phases * width <= kMaxTableSize;
  std::vector<double> coefs(static_cast<std::size_t>(precompute ? phases * width : width));
  std::vector<int64_t> kmins(static_cast<std::size_t>(precompute ? phases : 1));
  std::vector<int64_t> counts(kmins.size());
  // Taps k (relative to `whole`) with |frac - k| <= half_width, and their weights.
  auto fill = [&](int64_t rem, double* c, int64_t& kmin, int64_t& count) {
    const double frac = static_cast<double>(rem) / OXW_MEL_SAMPLE_RATE;
    kmin = static_cast<int64_t>(std::ceil(frac - half_width));
    const int64_t kmax = static_cast<int64_t>(std::floor(frac + half_width));
    count = kmax - kmin + 1;
    for (int64_t k = 0; k < count; ++k) c[k] = kernel(table, 2.0 * fc * (frac - static_cast<double>(kmin + k)));
  };
  if (precompute) {
    for (int64_t p = 0; p < phases; ++p) fill(p * g, &coefs[p * width], kmins[p], counts[p]);
  }
  for (int64_t i = 0; i < needed; ++i) {
    const int64_t num = i * in_rate;
    const int64_t whole = num / OXW_MEL_SAMPLE_RATE;
    const int64_t rem = num % OXW_MEL_SAMPLE_RATE;
    const double* c;
    int64_t kmin, count;
    if (precompute) {
      const int64_t p = rem / g;
      c = &coefs[p * width];
      kmin = kmins[p];
      count = counts[p];
    } else {
      fill(rem, coefs.data(), kmin, count);
      c = coefs.data();
    }
    int64_t k0 = 0, k1 = count;  // clip taps to the input (outside is zero)
    if (whole + kmin < 0) k0 = -(whole + kmin);
    if (whole + kmin + k1 > n_frames) k1 = n_frames - whole - kmin;
    const int64_t base = whole + kmin;
    double acc = 0.0;
    for (int64_t k = k0; k < k1; ++k) acc += mono[base + k] * c[k];
    out[i] = static_cast<float>(acc * gain);
  }
  return needed;
}

}  // extern "C"
