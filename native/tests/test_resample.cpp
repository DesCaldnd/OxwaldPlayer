#include <cstdint>
#include <vector>

#include "oxw_native.h"
#include "test_runner.h"

namespace {

constexpr double kPi = 3.14159265358979323846;

std::vector<float> resample(const std::vector<float>& x, int channels, int rate) {
  const int64_t frames = static_cast<int64_t>(x.size()) / channels;
  const int64_t need = oxw_resample_to_16k_mono(x.data(), frames, channels, rate, nullptr, 0);
  std::vector<float> out(static_cast<std::size_t>(need));
  CHECK_EQ(oxw_resample_to_16k_mono(x.data(), frames, channels, rate, out.data(), need), need);
  return out;
}

std::vector<float> sine(int rate, double hz, double seconds, double amp = 1.0) {
  std::vector<float> x(static_cast<std::size_t>(rate * seconds));
  for (std::size_t i = 0; i < x.size(); ++i) x[i] = static_cast<float>(amp * std::sin(2 * kPi * hz * i / rate));
  return x;
}

// Max error vs the ideal 16 kHz sine, skipping the edges (filter warm-up), and RMS of the output.
double sine_error(const std::vector<float>& y, double hz, double amp) {
  double err = 0;
  for (std::size_t i = 400; i + 400 < y.size(); ++i) {
    err = std::max(err, std::fabs(y[i] - amp * std::sin(2 * kPi * hz * i / 16000.0)));
  }
  return err;
}

double rms_interior(const std::vector<float>& y) {
  double s = 0;
  std::size_t n = 0;
  for (std::size_t i = 400; i + 400 < y.size(); ++i, ++n) s += double(y[i]) * y[i];
  return std::sqrt(s / double(n));
}

}  // namespace

TEST(resample_num_out) {
  CHECK_EQ(oxw_resample_num_out(44100, 44100), 16000);
  CHECK_EQ(oxw_resample_num_out(1, 44100), 1);
  CHECK_EQ(oxw_resample_num_out(0, 48000), 0);
  CHECK_EQ(oxw_resample_num_out(3, 48000), 1);
  CHECK_EQ(oxw_resample_num_out(4, 48000), 2);
  CHECK_EQ(oxw_resample_num_out(1000, 8000), 2000);
  CHECK_EQ(oxw_resample_num_out(-1, 8000), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_resample_num_out(10, 0), OXW_E_INVALID_ARG);
}

TEST(resample_passthrough_and_downmix) {
  const std::vector<float> stereo = {1.0f, 0.0f, 0.5f, 0.5f, -1.0f, 0.25f};
  const auto y = resample(stereo, 2, 16000);
  CHECK_EQ(y.size(), 3u);
  CHECK_NEAR(y[0], 0.5, 1e-7);
  CHECK_NEAR(y[1], 0.5, 1e-7);
  CHECK_NEAR(y[2], -0.375, 1e-7);
  const auto m = resample({0.1f, 0.2f, 0.3f}, 1, 16000);
  CHECK_EQ(m[2], 0.3f);
}

TEST(resample_44100_sine_accurate) {
  const auto y = resample(sine(44100, 1000, 1.0, 0.8), 1, 44100);
  CHECK_EQ(y.size(), 16000u);
  CHECK(sine_error(y, 1000, 0.8) < 1e-3);
  const auto y2 = resample(sine(44100, 6500, 1.0, 0.8), 1, 44100);
  CHECK(sine_error(y2, 6500, 0.8) < 2e-3);
}

TEST(resample_48000_stereo_sine) {
  auto mono = sine(48000, 440, 0.5, 0.5);
  std::vector<float> st(mono.size() * 2);
  for (std::size_t i = 0; i < mono.size(); ++i) st[2 * i] = st[2 * i + 1] = mono[i];
  const auto y = resample(st, 2, 48000);
  CHECK_EQ(y.size(), 8000u);
  CHECK(sine_error(y, 440, 0.5) < 1e-3);
}

TEST(resample_rejects_aliases) {
  // Tones above the 8 kHz output Nyquist must vanish (~80 dB down).
  for (double hz : {8200.0, 12000.0, 20000.0}) {
    const auto y = resample(sine(48000, hz, 0.5), 1, 48000);
    CHECK(rms_interior(y) < 1e-4 * 0.7071 * 10);
    const auto y2 = resample(sine(44100, hz, 0.5), 1, 44100);
    CHECK(rms_interior(y2) < 1e-3);
  }
}

TEST(resample_upsample_8000) {
  const auto y = resample(sine(8000, 1000, 0.5, 0.9), 1, 8000);
  CHECK_EQ(y.size(), 8000u);
  CHECK(sine_error(y, 1000, 0.9) < 1e-3);
}

TEST(resample_odd_rate) {
  const auto y = resample(sine(44056, 300, 0.5, 0.7), 1, 44056);
  CHECK_EQ(static_cast<int64_t>(y.size()), oxw_resample_num_out(22028, 44056));
  CHECK(sine_error(y, 300, 0.7) < 1e-3);
}

TEST(resample_invalid_and_capacity) {
  std::vector<float> x(100, 1.0f), out(100, -3.0f);
  CHECK_EQ(oxw_resample_to_16k_mono(x.data(), 100, 0, 44100, out.data(), 100), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_resample_to_16k_mono(nullptr, 100, 1, 44100, out.data(), 100), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_resample_to_16k_mono(x.data(), 100, 1, 0, out.data(), 100), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_resample_to_16k_mono(x.data(), 100, 1, 8000, out.data(), 199), 200);
  for (float v : out) CHECK_EQ(v, -3.0f);
  CHECK_EQ(oxw_resample_to_16k_mono(nullptr, 0, 1, 44100, nullptr, 0), 0);
}

TEST(resample_high_rates_and_channels_are_finite_and_accurate) {
  // Hi-res FLAC rates and layouts (mono / stereo / 5.1) must give finite, accurate output (device NaN report).
  for (int rate : {22050, 32000, 44100, 48000, 88200, 96000, 176400, 192000}) {
    for (int ch : {1, 2, 6}) {
      const auto mono = sine(rate, 1000, 0.5, 0.8);
      std::vector<float> x(mono.size() * ch);
      for (std::size_t i = 0; i < mono.size(); ++i) {
        for (int c = 0; c < ch; ++c) x[i * ch + c] = mono[i];
      }
      const auto y = resample(x, ch, rate);
      CHECK_EQ(static_cast<int64_t>(y.size()), oxw_resample_num_out(static_cast<int64_t>(mono.size()), rate));
      bool finite = true;
      for (float v : y) finite = finite && std::isfinite(v);
      CHECK(finite);
      CHECK(sine_error(y, 1000, 0.8) < 2e-3);
    }
  }
}

TEST(resample_silence_and_clipped_input_stay_finite) {
  for (int rate : {44100, 96000, 192000}) {
    const auto z = resample(std::vector<float>(static_cast<std::size_t>(rate), 0.0f), 1, rate);
    for (float v : z) CHECK_EQ(v, 0.0f);
    const auto c = resample(std::vector<float>(static_cast<std::size_t>(rate), 1.0f), 1, rate);
    for (float v : c) CHECK(std::isfinite(v) && std::fabs(v) < 1.2f);
  }
}

TEST(resample_sanitizes_non_finite_input) {
  // NaN / Inf samples must not poison the neighbourhood: they are treated as silence, others clamp to [-1, 1].
  std::vector<float> x = sine(48000, 440, 0.5, 0.5);
  x[1000] = NAN;
  x[2000] = INFINITY;
  x[3000] = -INFINITY;
  x[4000] = 50.0f;
  const auto y = resample(x, 1, 48000);
  for (float v : y) CHECK(std::isfinite(v) && std::fabs(v) < 1.5f);
}
