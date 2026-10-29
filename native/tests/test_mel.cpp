#include <complex>
#include <cstdint>
#include <random>
#include <vector>

#include "fft.h"
#include "mel.h"
#include "oxw_native.h"
#include "test_runner.h"

namespace {

constexpr double kPi = 3.14159265358979323846;

std::vector<float> run_mel(const std::vector<float>& x) {
  const int64_t need = oxw_mel(x.data(), static_cast<int64_t>(x.size()), nullptr, 0);
  std::vector<float> out(static_cast<std::size_t>(need));
  CHECK_EQ(oxw_mel(x.data(), static_cast<int64_t>(x.size()), out.data(), need), need);
  return out;
}

// Independent slow reference: direct DFT in double + same filterbank.
std::vector<float> slow_mel(const std::vector<float>& x) {
  const int64_t n = static_cast<int64_t>(x.size());
  const int64_t frames = oxw_mel_num_frames(n);
  const auto& w = oxw::hann_window();
  const auto& fb = oxw::mel_filterbank();
  std::vector<float> out(static_cast<std::size_t>(frames * 96));
  for (int64_t k = 0; k < frames; ++k) {
    double fr[512];
    for (int i = 0; i < 512; ++i) {
      const int64_t s = k * 256 - 256 + i;
      fr[i] = (s >= 0 && s < n) ? static_cast<double>(x[s] * w[i]) : 0.0;
    }
    double p[257];
    for (int j = 0; j < 257; ++j) {
      std::complex<double> acc = 0;
      for (int i = 0; i < 512; ++i) acc += fr[i] * std::polar(1.0, -2 * kPi * j * i / 512.0);
      p[j] = std::norm(acc);
    }
    for (int b = 0; b < 96; ++b) {
      double acc = 0;
      for (std::size_t j = 0; j < fb[b].weights.size(); ++j) acc += fb[b].weights[j] * p[fb[b].first_bin + j];
      out[k * 96 + b] = static_cast<float>(std::log10(1 + 1e4 * acc));
    }
  }
  return out;
}

}  // namespace

TEST(abi_version) { CHECK_EQ(oxw_abi_version(), OXW_ABI_VERSION); }

TEST(num_frames) {
  CHECK_EQ(oxw_mel_num_frames(0), 1);
  CHECK_EQ(oxw_mel_num_frames(1), 2);
  CHECK_EQ(oxw_mel_num_frames(256), 2);
  CHECK_EQ(oxw_mel_num_frames(257), 3);
  CHECK_EQ(oxw_mel_num_frames(160000), 626);
  CHECK_EQ(oxw_mel_num_frames(-1), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_mel_num_frames(INT64_MAX), OXW_E_OVERFLOW);
  CHECK_EQ(oxw_mel(nullptr, INT64_MAX / 2, nullptr, 0), OXW_E_INVALID_ARG);
}

TEST(complex_fft_matches_dft) {
  std::mt19937 rng(7);
  std::normal_distribution<double> nd;
  for (std::size_t n : {4u, 16u, 256u}) {
    oxw::ComplexFft fft(n);
    std::vector<std::complex<double>> x(n), y;
    for (auto& v : x) v = {nd(rng), nd(rng)};
    y = x;
    fft.forward(y.data());
    double err = 0;
    for (std::size_t k = 0; k < n; ++k) {
      std::complex<double> acc = 0;
      for (std::size_t i = 0; i < n; ++i) acc += x[i] * std::polar(1.0, -2 * kPi * double(k * i) / double(n));
      err = std::max(err, std::abs(acc - y[k]));
    }
    CHECK(err < 1e-10);
  }
}

TEST(real_fft_matches_dft) {
  std::mt19937 rng(3);
  std::normal_distribution<double> nd;
  const std::size_t n = 512;
  oxw::RealFft fft(n);
  std::vector<double> x(n);
  for (auto& v : x) v = nd(rng);
  std::vector<std::complex<double>> scratch(n / 2), out(n / 2 + 1);
  fft.forward(x.data(), scratch.data(), out.data());
  double err = 0;
  for (std::size_t k = 0; k <= n / 2; ++k) {
    std::complex<double> acc = 0;
    for (std::size_t i = 0; i < n; ++i) acc += x[i] * std::polar(1.0, -2 * kPi * double(k * i) / double(n));
    err = std::max(err, std::abs(acc - out[k]));
  }
  CHECK(err < 1e-10);
}

TEST(window_symmetric_hann) {
  const auto& w = oxw::hann_window();
  CHECK_EQ(w.size(), 512u);
  CHECK_EQ(w[0], 0.0f);
  CHECK_EQ(w[511], 0.0f);
  for (int i = 0; i < 256; ++i) CHECK_EQ(w[i], w[511 - i]);
  CHECK_NEAR(w[255], 0.5 - 0.5 * std::cos(2 * kPi * 255 / 511), 1e-7);
}

TEST(filterbank_unit_tri) {
  const auto& fb = oxw::mel_filterbank();
  CHECK_EQ(fb.size(), 96u);
  for (std::size_t b = 0; b < fb.size(); ++b) {
    CHECK(!fb[b].weights.empty());
    CHECK(fb[b].first_bin + static_cast<int>(fb[b].weights.size()) <= 257);
    double sum = 0;
    for (float v : fb[b].weights) {
      CHECK(v >= 0.0f);
      sum += v;
    }
    // Triangle of area 1 (in Hz) sampled every 31.25 Hz: sum * 31.25 ~ 1 (sampling error < 10 %) for wide bands.
    if (b >= 40) CHECK_NEAR(sum * 31.25, 1.0, 0.1);
  }
  // Band starts are non-decreasing (bands are ordered by frequency).
  for (std::size_t b = 1; b < fb.size(); ++b) CHECK(fb[b].first_bin >= fb[b - 1].first_bin);
}

TEST(silence_is_zero) {
  const std::vector<float> x(4000, 0.0f);
  for (float v : run_mel(x)) CHECK_EQ(v, 0.0f);
  // Empty input -> one all-zero frame.
  const int64_t need = oxw_mel(nullptr, 0, nullptr, 0);
  CHECK_EQ(need, 96);
  std::vector<float> out(96, 1.0f);
  CHECK_EQ(oxw_mel(nullptr, 0, out.data(), 96), 96);
  for (float v : out) CHECK_EQ(v, 0.0f);
}

TEST(sine_peaks_in_right_band) {
  std::vector<float> x(16000);
  for (std::size_t i = 0; i < x.size(); ++i) x[i] = static_cast<float>(0.5 * std::sin(2 * kPi * 1000.0 * i / 16000.0));
  const auto mel = run_mel(x);
  const auto& fb = oxw::mel_filterbank();
  const int frame = 30;
  int best = 0;
  for (int b = 1; b < 96; ++b) if (mel[frame * 96 + b] > mel[frame * 96 + best]) best = b;
  // 1000 Hz = bin 32 must be inside the winning band.
  CHECK(fb[best].first_bin <= 32 && 32 < fb[best].first_bin + static_cast<int>(fb[best].weights.size()));
}

TEST(matches_slow_dft_reference) {
  std::mt19937 rng(11);
  std::uniform_real_distribution<float> ud(-1.0f, 1.0f);
  std::vector<float> x(3001);
  for (auto& v : x) v = ud(rng);
  const auto fast = run_mel(x);
  const auto slow = slow_mel(x);
  CHECK_EQ(fast.size(), slow.size());
  double err = 0;
  for (std::size_t i = 0; i < fast.size(); ++i) err = std::max(err, double(std::fabs(fast[i] - slow[i])));
  CHECK(err < 1e-5);
}

TEST(mel_capacity_contract) {
  std::vector<float> x(1000, 0.25f);
  const int64_t need = oxw_mel(x.data(), 1000, nullptr, 0);
  CHECK_EQ(need, oxw_mel_num_frames(1000) * 96);
  std::vector<float> out(static_cast<std::size_t>(need), -7.0f);
  CHECK_EQ(oxw_mel(x.data(), 1000, out.data(), need - 1), need);
  for (float v : out) CHECK_EQ(v, -7.0f);  // nothing written when too small
  CHECK_EQ(oxw_mel(nullptr, 10, out.data(), need), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_mel(x.data(), -1, out.data(), need), OXW_E_INVALID_ARG);
}

TEST(patches_effnet_musicnn) {
  CHECK_EQ(oxw_num_patches(626, OXW_EFFNET_PATCH_FRAMES, OXW_EFFNET_PATCH_HOP), 9);
  CHECK_EQ(oxw_num_patches(626, OXW_MUSICNN_PATCH_FRAMES, OXW_MUSICNN_PATCH_HOP), 5);
  CHECK_EQ(oxw_num_patches(127, 128, 62), 0);
  CHECK_EQ(oxw_num_patches(128, 128, 62), 1);
  CHECK_EQ(oxw_num_patches(189, 128, 62), 1);
  CHECK_EQ(oxw_num_patches(190, 128, 62), 2);
  CHECK_EQ(oxw_num_patches(-1, 128, 62), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_num_patches(10, 0, 62), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_num_patches(10, 128, 0), OXW_E_INVALID_ARG);

  const int64_t frames = 300;
  std::vector<float> mel(frames * 96);
  for (std::size_t i = 0; i < mel.size(); ++i) mel[i] = static_cast<float>(i);
  const int64_t need = oxw_patches(mel.data(), frames, 128, 62, nullptr, 0);
  CHECK_EQ(need, 3 * 128 * 96);
  std::vector<float> out(static_cast<std::size_t>(need));
  CHECK_EQ(oxw_patches(mel.data(), frames, 128, 62, out.data(), need), need);
  for (int p = 0; p < 3; ++p) {
    for (int f = 0; f < 128; f += 31) {
      for (int b = 0; b < 96; b += 17) CHECK_EQ(out[(p * 128 + f) * 96 + b], mel[(p * 62 + f) * 96 + b]);
    }
  }
  CHECK_EQ(oxw_patches(nullptr, frames, 128, 62, out.data(), need), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_patches(nullptr, 10, 128, 62, nullptr, 0), 0);
}

TEST(mel_silence_is_finite_zero) {
  const std::vector<float> x(16000 * 4, 0.0f);
  const int64_t need = oxw_mel(x.data(), static_cast<int64_t>(x.size()), nullptr, 0);
  std::vector<float> out(static_cast<std::size_t>(need));
  CHECK_EQ(oxw_mel(x.data(), static_cast<int64_t>(x.size()), out.data(), need), need);
  for (float v : out) CHECK_EQ(v, 0.0f);
}
