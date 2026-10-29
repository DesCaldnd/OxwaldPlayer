// Host micro-benchmark: log-mel of 10 s of 16 kHz audio and 44.1 kHz stereo -> 16 kHz resampling.
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <vector>

#include "oxw_native.h"

template <typename F>
static double median_ms(F f, int runs) {
  f();
  std::vector<double> t;
  for (int i = 0; i < runs; ++i) {
    const auto s = std::chrono::steady_clock::now();
    f();
    t.push_back(std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - s).count());
  }
  std::sort(t.begin(), t.end());
  return t[t.size() / 2];
}

int main() {
  std::vector<float> x(160000);
  for (std::size_t i = 0; i < x.size(); ++i) x[i] = static_cast<float>(0.3 * std::sin(i * 0.0864) + 0.01 * std::sin(i * 1.7));
  std::vector<float> mel(static_cast<std::size_t>(oxw_mel(x.data(), 160000, nullptr, 0)));
  const double ms = median_ms([&] { oxw_mel(x.data(), 160000, mel.data(), static_cast<int64_t>(mel.size())); }, 50);
  std::vector<float> pcm(441000 * 2, 0.1f);
  std::vector<float> out(static_cast<std::size_t>(oxw_resample_num_out(441000, 44100)));
  const double rs = median_ms(
      [&] { oxw_resample_to_16k_mono(pcm.data(), 441000, 2, 44100, out.data(), static_cast<int64_t>(out.size())); }, 5);
  std::printf("oxw_mel 10 s (626 frames): %.2f ms; resample 10 s 44.1 kHz stereo: %.1f ms\n", ms, rs);
  return 0;
}
