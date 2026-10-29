// Synthetic FM datasets shared by the FM unit tests and the benchmark.
#ifndef OXW_FM_SYNTH_H
#define OXW_FM_SYNTH_H

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <utility>
#include <vector>

namespace fmsynth {

struct Batch {
  std::vector<int64_t> row_ptr{0};
  std::vector<int32_t> indices;
  std::vector<float> values;
  std::vector<float> labels;
  std::vector<float> weights;
  int64_t rows() const { return static_cast<int64_t>(labels.size()); }
};

struct Lcg {
  uint64_t s;
  double uniform() {
    s = s * 6364136223846793005ULL + 1442695040888963407ULL;
    return static_cast<double>(s >> 11) * (1.0 / 9007199254740992.0);
  }
  double gauss() {
    const double u = uniform() + 1e-12, v = uniform();
    return std::sqrt(-2.0 * std::log(u)) * std::cos(6.283185307179586 * v);
  }
};

constexpr int32_t kCtx = 44;
constexpr int32_t kEmb = 32;

// Context: dayPart one-hot (0..3) + hour sin/cos (4, 5) + place one-hot (32..38); embedding: 32 dense
// N(0, 0.5^2) dims at 44.. ; optional track bucket at 76 + id % buckets. Label: finished iff
// (dayPart in {day, evening} ? e0 : -e0) + hour_sin * e1 > 0 — pure context × embedding interactions,
// no linear signal (a rank-0 model stays at AUC ~0.5). noise > 0 flips labels with that probability.
inline Batch make(int64_t n, uint64_t seed, double noise = 0.0, int32_t buckets = 0) {
  Batch b;
  Lcg rng{seed};
  for (int64_t r = 0; r < n; ++r) {
    const int32_t part = static_cast<int32_t>(rng.uniform() * 4);
    const int32_t place = 32 + static_cast<int32_t>(rng.uniform() * 7);
    const double hour = rng.uniform() * 24;
    std::vector<std::pair<int32_t, float>> row = {
        {part, 1.0f},
        {4, static_cast<float>(std::sin(6.283185307179586 * hour / 24))},
        {5, static_cast<float>(std::cos(6.283185307179586 * hour / 24))},
        {place, 1.0f}};
    double e0 = 0, e1 = 0;
    for (int32_t d = 0; d < kEmb; ++d) {
      const double x = 0.5 * rng.gauss();
      if (d == 0) e0 = x;
      if (d == 1) e1 = x;
      row.push_back({kCtx + d, static_cast<float>(x)});
    }
    if (buckets > 0) row.push_back({kCtx + kEmb + static_cast<int32_t>(rng.uniform() * buckets), 1.0f});
    std::sort(row.begin(), row.end());
    for (auto& [i, x] : row) {
      b.indices.push_back(i);
      b.values.push_back(x);
    }
    b.row_ptr.push_back(static_cast<int64_t>(b.indices.size()));
    double z = (part >= 2 ? e0 : -e0) + std::sin(6.283185307179586 * hour / 24) * e1;
    bool label = z > 0;
    if (noise > 0 && rng.uniform() < noise) label = !label;
    b.labels.push_back(label ? 1.0f : 0.0f);
    b.weights.push_back(1.0f);
  }
  return b;
}

// ROC AUC with ties counted as 1/2.
inline double auc(const std::vector<double>& scores, const std::vector<float>& labels) {
  std::vector<std::size_t> o(scores.size());
  for (std::size_t i = 0; i < o.size(); ++i) o[i] = i;
  std::sort(o.begin(), o.end(), [&](std::size_t a, std::size_t c) { return scores[a] < scores[c]; });
  double rank_sum = 0, pos = 0;
  std::size_t i = 0;
  while (i < o.size()) {
    std::size_t j = i;
    while (j < o.size() && scores[o[j]] == scores[o[i]]) ++j;
    const double avg = 0.5 * static_cast<double>(i + j + 1);  // 1-based average rank
    for (std::size_t q = i; q < j; ++q) {
      if (labels[o[q]] > 0.5f) {
        rank_sum += avg;
        pos += 1;
      }
    }
    i = j;
  }
  const double neg = static_cast<double>(o.size()) - pos;
  if (pos == 0 || neg == 0) return 0.5;
  return (rank_sum - pos * (pos + 1) / 2) / (pos * neg);
}

}  // namespace fmsynth

#endif  // OXW_FM_SYNTH_H
