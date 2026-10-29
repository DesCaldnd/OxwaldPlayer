// Log-mel front-end identical to Essentia TensorflowInputMusiCNN (docs/ml/MODELS.md).
#include "mel.h"

#include <cmath>
#include <complex>
#include <cstring>

#include "fft.h"
#include "oxw_native.h"

namespace oxw {

namespace {

constexpr int kFrame = OXW_MEL_FRAME_SIZE;
constexpr int kHop = OXW_MEL_HOP_SIZE;
constexpr int kBands = OXW_MEL_BANDS;
constexpr int kBins = kFrame / 2 + 1;
constexpr double kSampleRate = OXW_MEL_SAMPLE_RATE;
constexpr double kPi = 3.14159265358979323846;

double hz_to_mel_slaney(double hz) {
  const double logstep = std::log(6.4) / 27.0;
  return hz < 1000.0 ? hz * 3.0 / 200.0 : 15.0 + std::log(hz / 1000.0) / logstep;
}

double mel_to_hz_slaney(double mel) {
  const double logstep = std::log(6.4) / 27.0;
  return mel < 15.0 ? mel * 200.0 / 3.0 : 1000.0 * std::exp(logstep * (mel - 15.0));
}

std::vector<MelBand> build_filterbank() {
  // Band edges: kBands + 2 points evenly spaced on the Slaney mel scale (numpy.linspace semantics).
  const double lo_mel = hz_to_mel_slaney(0.0);
  const double hi_mel = hz_to_mel_slaney(kSampleRate / 2);
  const int n_edges = kBands + 2;
  const double step = (hi_mel - lo_mel) / (n_edges - 1);
  std::vector<double> edges(n_edges);
  for (int i = 0; i < n_edges; ++i) {
    edges[i] = mel_to_hz_slaney(i == n_edges - 1 ? hi_mel : lo_mel + i * step);
  }
  const double scale = (kSampleRate / 2) / (kBins - 1);  // 31.25 Hz per bin
  std::vector<MelBand> bands(kBands);
  for (int i = 0; i < kBands; ++i) {
    const double lo = edges[i], c = edges[i + 1], hi = edges[i + 2];
    const int j0 = static_cast<int>(std::ceil(lo / scale));
    const int j1 = std::min(kBins - 1, static_cast<int>(std::floor(hi / scale)));
    const double norm = (hi - lo) / 2.0;  // unit_tri
    bands[i].first_bin = j0;
    for (int j = j0; j <= j1; ++j) {
      const double f = j * scale;
      const double w = f < c ? (f - lo) / (c - lo) : (hi - f) / (hi - c);
      bands[i].weights.push_back(static_cast<float>(w / norm));
    }
  }
  return bands;
}

std::vector<float> build_window() {
  std::vector<float> w(kFrame);
  for (int i = 0; i < kFrame; ++i) w[i] = static_cast<float>(0.5 - 0.5 * std::cos(2.0 * kPi * i / (kFrame - 1)));
  return w;
}

const RealFft& fft512() {
  static const RealFft fft(kFrame);
  return fft;
}

}  // namespace

const std::vector<MelBand>& mel_filterbank() {
  static const std::vector<MelBand> fb = build_filterbank();
  return fb;
}

const std::vector<float>& hann_window() {
  static const std::vector<float> w = build_window();
  return w;
}

}  // namespace oxw

extern "C" {

int32_t oxw_abi_version(void) { return OXW_ABI_VERSION; }

int64_t oxw_mel_num_frames(int64_t n_samples) {
  if (n_samples < 0) return OXW_E_INVALID_ARG;
  if (n_samples > INT64_MAX - 2 * oxw::kHop) return OXW_E_OVERFLOW;
  return (n_samples + oxw::kHop + oxw::kHop - 1) / oxw::kHop;  // ceil((n + 256) / 256)
}

int64_t oxw_mel(const float* samples, int64_t n_samples, float* out, int64_t out_capacity) {
  if (n_samples < 0 || (n_samples > 0 && samples == nullptr)) return OXW_E_INVALID_ARG;
  const int64_t n_frames = oxw_mel_num_frames(n_samples);
  if (n_frames < 0) return n_frames;
  if (n_frames > INT64_MAX / oxw::kBands) return OXW_E_OVERFLOW;
  const int64_t needed = n_frames * oxw::kBands;
  if (out == nullptr || out_capacity < needed) return needed;

  const std::vector<oxw::MelBand>& fb = oxw::mel_filterbank();
  const std::vector<float>& window = oxw::hann_window();
  const oxw::RealFft& fft = oxw::fft512();
  double frame[oxw::kFrame];
  std::complex<double> scratch[oxw::kFrame / 2];
  std::complex<double> spec[oxw::kBins];
  double power[oxw::kBins];

  for (int64_t k = 0; k < n_frames; ++k) {
    // Frame k covers samples [256k - 256, 256k + 256); outside the signal is zero.
    const int64_t start = k * oxw::kHop - oxw::kFrame / 2;
    for (int i = 0; i < oxw::kFrame; ++i) {
      const int64_t s = start + i;
      // Product rounded to float32 like the reference (float32 frame * float32 window).
      frame[i] = (s >= 0 && s < n_samples) ? static_cast<double>(samples[s] * window[i]) : 0.0;
    }
    fft.forward(frame, scratch, spec);
    for (int j = 0; j < oxw::kBins; ++j) power[j] = std::norm(spec[j]);
    float* row = out + k * oxw::kBands;
    for (int b = 0; b < oxw::kBands; ++b) {
      const oxw::MelBand& band = fb[b];
      double acc = 0.0;
      for (std::size_t j = 0; j < band.weights.size(); ++j) acc += band.weights[j] * power[band.first_bin + j];
      row[b] = static_cast<float>(std::log10(1.0 + 10000.0 * acc));
    }
  }
  return needed;
}

int64_t oxw_num_patches(int64_t n_frames, int32_t patch_frames, int32_t hop_frames) {
  if (n_frames < 0 || patch_frames <= 0 || hop_frames <= 0) return OXW_E_INVALID_ARG;
  if (n_frames < patch_frames) return 0;
  return 1 + (n_frames - patch_frames) / hop_frames;
}

int64_t oxw_patches(const float* mel, int64_t n_frames, int32_t patch_frames, int32_t hop_frames, float* out,
                    int64_t out_capacity) {
  const int64_t n_patches = oxw_num_patches(n_frames, patch_frames, hop_frames);
  if (n_patches < 0) return n_patches;
  if (n_patches > 0 && mel == nullptr) return OXW_E_INVALID_ARG;
  const int64_t patch_len = static_cast<int64_t>(patch_frames) * oxw::kBands;
  const int64_t needed = n_patches * patch_len;
  if (out == nullptr || out_capacity < needed) return needed;
  for (int64_t p = 0; p < n_patches; ++p) {
    std::memcpy(out + p * patch_len, mel + p * hop_frames * oxw::kBands, sizeof(float) * patch_len);
  }
  return needed;
}

}  // extern "C"
