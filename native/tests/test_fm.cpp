#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <vector>

#include "fm_synth.h"
#include "oxw_native.h"
#include "test_runner.h"

namespace {

using fmsynth::Batch;

constexpr int32_t kN = fmsynth::kCtx + fmsynth::kEmb;

int32_t train(oxw_fm* fm, const Batch& b, std::vector<double>* losses = nullptr) {
  int32_t epochs = 0;
  oxw_fm_get_hyperparams(fm, nullptr, nullptr, nullptr, &epochs, nullptr);
  std::vector<double> tmp(static_cast<std::size_t>(epochs));
  const int32_t rc = oxw_fm_train(fm, b.rows(), b.row_ptr.data(), b.indices.data(), b.values.data(),
                                  b.labels.data(), b.weights.data(), tmp.data(), epochs);
  if (losses != nullptr) *losses = tmp;
  return rc;
}

std::vector<double> predict(const oxw_fm* fm, const Batch& b) {
  std::vector<double> p(static_cast<std::size_t>(b.rows()));
  CHECK_EQ(oxw_fm_predict(fm, b.rows(), b.row_ptr.data(), b.indices.data(), b.values.data(), p.data(), b.rows()),
           b.rows());
  return p;
}

std::vector<double> params(const oxw_fm* fm) {
  std::vector<double> p(static_cast<std::size_t>(oxw_fm_num_params(fm)));
  CHECK_EQ(oxw_fm_get_params(fm, p.data(), static_cast<int64_t>(p.size())), static_cast<int64_t>(p.size()));
  return p;
}

std::vector<uint8_t> serialize(const oxw_fm* fm) {
  const int64_t need = oxw_fm_serialize(fm, nullptr, 0);
  std::vector<uint8_t> out(static_cast<std::size_t>(need));
  CHECK_EQ(oxw_fm_serialize(fm, out.data(), need), need);
  return out;
}

}  // namespace

TEST(fm_learns_context_embedding_interaction) {
  const Batch train_set = fmsynth::make(20000, 1);
  const Batch test_set = fmsynth::make(5000, 2);
  oxw_fm* fm = oxw_fm_create(kN, 16, 0.05, 7);
  CHECK(fm != nullptr);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0.01, 1e-5, 1e-5, 8, 3), 0);
  std::vector<double> losses;
  CHECK_EQ(train(fm, train_set, &losses), 8);
  const double auc = fmsynth::auc(predict(fm, test_set), test_set.labels);
  std::printf("  fm synthetic: test AUC %.4f, epoch loss %.4f -> %.4f\n", auc, losses.front(), losses.back());
  CHECK(auc > 0.9);
  CHECK(losses.back() < losses.front());
  CHECK(losses.back() < 0.45);
  CHECK_EQ(oxw_fm_trained_rows(fm), 20000);
  oxw_fm_free(fm);
}

TEST(fm_noisy_labels_and_buckets) {
  const Batch train_set = fmsynth::make(20000, 11, 0.1, 50);
  const Batch test_set = fmsynth::make(5000, 12, 0.0, 50);
  oxw_fm* fm = oxw_fm_create(kN + 50, 16, 0.05, 1);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0.01, 1e-4, 1e-4, 6, 2), 0);
  CHECK_EQ(train(fm, train_set), 6);
  const double auc = fmsynth::auc(predict(fm, test_set), test_set.labels);
  std::printf("  fm synthetic (10%% label noise, 50 buckets): clean test AUC %.4f\n", auc);
  CHECK(auc > 0.9);
  oxw_fm_free(fm);
}

TEST(fm_rank0_is_logistic_regression) {
  // Without factors only linear terms: the interaction rule is not learnable (AUC ~ 0.5) but a linear
  // rule is.
  Batch b = fmsynth::make(5000, 5);
  oxw_fm* fm = oxw_fm_create(kN, 0, 0.05, 1);
  CHECK(fm != nullptr);
  CHECK_EQ(oxw_fm_num_params(fm), 1 + kN);
  CHECK_EQ(train(fm, b), 5);
  CHECK(std::fabs(fmsynth::auc(predict(fm, b), b.labels) - 0.5) < 0.1);
  for (std::size_t r = 0; r < b.labels.size(); ++r) b.labels[r] = b.values[b.row_ptr[r] + 4] > 0 ? 1.0f : 0.0f;
  oxw_fm_free(fm);
  fm = oxw_fm_create(kN, 0, 0.05, 1);
  CHECK_EQ(train(fm, b), 5);
  CHECK(fmsynth::auc(predict(fm, b), b.labels) > 0.95);
  oxw_fm_free(fm);
}

TEST(fm_deterministic_with_seed) {
  const Batch b = fmsynth::make(3000, 3);
  auto run = [&](uint64_t init_seed, uint64_t shuffle_seed) {
    oxw_fm* fm = oxw_fm_create(kN, 8, 0.05, init_seed);
    oxw_fm_set_hyperparams(fm, 0.02, 1e-4, 1e-4, 3, shuffle_seed);
    train(fm, b);
    auto p = params(fm);
    oxw_fm_free(fm);
    return p;
  };
  const auto a = run(1, 2), c = run(1, 2), d = run(1, 3), e = run(4, 2);
  CHECK(a == c);  // bitwise identical
  CHECK(a != d);  // other shuffle
  CHECK(a != e);  // other init
}

TEST(fm_serialization_round_trip_exact) {
  const Batch b = fmsynth::make(2000, 4);
  oxw_fm* fm = oxw_fm_create(kN, 16, 0.05, 9);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0.03, 2e-4, 3e-4, 2, 0xFFFFFFFFFFFFFFF1ULL), 0);
  train(fm, b);
  const auto bytes = serialize(fm);
  CHECK_EQ(static_cast<int64_t>(bytes.size()), OXW_FM_HEADER_BYTES + 8 * (1 + kN + kN * 16));
  CHECK(std::memcmp(bytes.data(), "OXFM", 4) == 0);
  CHECK_EQ(bytes[4], OXW_FM_FORMAT_VERSION);
  // Too small a buffer: nothing written, size still returned.
  std::vector<uint8_t> small(10, 0xAB);
  CHECK_EQ(oxw_fm_serialize(fm, small.data(), 10), static_cast<int64_t>(bytes.size()));
  CHECK_EQ(small[0], 0xAB);

  oxw_fm* copy = oxw_fm_deserialize(bytes.data(), static_cast<int64_t>(bytes.size()));
  CHECK(copy != nullptr);
  CHECK(params(copy) == params(fm));
  CHECK(predict(copy, b) == predict(fm, b));
  CHECK(serialize(copy) == bytes);
  CHECK_EQ(oxw_fm_trained_rows(copy), 2000);
  CHECK_EQ(oxw_fm_n_features(copy), kN);
  CHECK_EQ(oxw_fm_rank(copy), 16);
  double lr = 0, l2w = 0, l2v = 0;
  int32_t epochs = 0;
  uint64_t seed = 0;
  CHECK_EQ(oxw_fm_get_hyperparams(copy, &lr, &l2w, &l2v, &epochs, &seed), 0);
  CHECK(lr == 0.03 && l2w == 2e-4 && l2v == 3e-4 && epochs == 2);
  CHECK(seed == 0xFFFFFFFFFFFFFFF1ULL);
  // Continuing training gives the same result on both.
  train(fm, b);
  train(copy, b);
  CHECK(params(copy) == params(fm));
  oxw_fm_free(copy);

  // Malformed inputs.
  auto bad = bytes;
  CHECK(oxw_fm_deserialize(nullptr, 100) == nullptr);
  CHECK(oxw_fm_deserialize(bytes.data(), 10) == nullptr);
  CHECK(oxw_fm_deserialize(bytes.data(), static_cast<int64_t>(bytes.size()) - 1) == nullptr);
  bad[0] = 'X';
  CHECK(oxw_fm_deserialize(bad.data(), static_cast<int64_t>(bad.size())) == nullptr);
  bad = bytes;
  bad[4] = 2;  // version
  CHECK(oxw_fm_deserialize(bad.data(), static_cast<int64_t>(bad.size())) == nullptr);
  bad = bytes;
  bad[12] = 17;  // rank changes -> size mismatch
  CHECK(oxw_fm_deserialize(bad.data(), static_cast<int64_t>(bad.size())) == nullptr);
  bad = bytes;
  const double nan = std::nan("");
  std::memcpy(bad.data() + 16, &nan, 8);  // lr
  CHECK(oxw_fm_deserialize(bad.data(), static_cast<int64_t>(bad.size())) == nullptr);
  bad = bytes;
  std::memcpy(bad.data() + OXW_FM_HEADER_BYTES + 8, &nan, 8);  // w[0]
  CHECK(oxw_fm_deserialize(bad.data(), static_cast<int64_t>(bad.size())) == nullptr);
  oxw_fm_free(fm);
}

TEST(fm_params_get_set_and_math) {
  // n = 3, k = 2: check y(x) against the naive O(n^2) formula.
  oxw_fm* fm = oxw_fm_create(3, 2, 0.1, 5);
  std::vector<double> p = {0.1, 0.2, -0.3, 0.4, 0.5, -0.6, 0.7, 0.8, -0.9, 1.0};
  CHECK_EQ(oxw_fm_set_params(fm, p.data(), 10), 0);
  CHECK(params(fm) == p);
  const int32_t idx[3] = {0, 1, 2};
  const float val[3] = {1.0f, 2.0f, -0.5f};
  double y = 0;
  CHECK_EQ(oxw_fm_logit(fm, 3, idx, val, &y), 0);
  double naive = p[0];
  for (int i = 0; i < 3; ++i) naive += p[1 + i] * val[i];
  for (int i = 0; i < 3; ++i) {
    for (int j = i + 1; j < 3; ++j) {
      naive += (p[4 + 2 * i] * p[4 + 2 * j] + p[5 + 2 * i] * p[5 + 2 * j]) * val[i] * val[j];
    }
  }
  CHECK_NEAR(y, naive, 1e-12);
  const int64_t rp[2] = {0, 3};
  double prob = 0;
  CHECK_EQ(oxw_fm_predict(fm, 1, rp, idx, val, &prob, 1), 1);
  CHECK_NEAR(prob, 1 / (1 + std::exp(-naive)), 1e-12);
  // Empty row = bias only.
  CHECK_EQ(oxw_fm_logit(fm, 0, nullptr, nullptr, &y), 0);
  CHECK(y == 0.1);
  // Extreme logits: stable sigmoid, finite loss, no NaN.
  std::vector<double> big = p;
  big[0] = 800;
  CHECK_EQ(oxw_fm_set_params(fm, big.data(), 10), 0);
  CHECK_EQ(oxw_fm_predict(fm, 1, rp, idx, val, &prob, 1), 1);
  CHECK(prob == 1.0);
  big[0] = -800;
  CHECK_EQ(oxw_fm_set_params(fm, big.data(), 10), 0);
  CHECK_EQ(oxw_fm_predict(fm, 1, rp, idx, val, &prob, 1), 1);
  CHECK(prob >= 0.0 && prob < 1e-300);
  const float label = 1.0f;
  double loss = 0;
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 1e-6, 0, 0, 1, 1), 0);
  CHECK_EQ(oxw_fm_train(fm, 1, rp, idx, val, &label, nullptr, &loss, 1), 1);
  CHECK(std::isfinite(loss) && loss > 790);
  // Bad set_params.
  CHECK_EQ(oxw_fm_set_params(fm, p.data(), 9), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_set_params(fm, nullptr, 10), OXW_E_INVALID_ARG);
  p[3] = INFINITY;
  CHECK_EQ(oxw_fm_set_params(fm, p.data(), 10), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_get_params(fm, nullptr, 0), 10);
  oxw_fm_free(fm);
}

TEST(fm_sample_weights) {
  // Weight 0 rows do not change the model; weight 2 equals the row twice in one SGD step's gradient.
  Batch b = fmsynth::make(500, 8);
  oxw_fm* a = oxw_fm_create(kN, 4, 0.05, 1);
  oxw_fm* c = oxw_fm_create(kN, 4, 0.05, 1);
  const auto before = params(a);
  for (auto& w : b.weights) w = 0.0f;
  std::vector<double> losses;
  CHECK_EQ(train(a, b, &losses), 5);
  CHECK(params(a) == before);
  CHECK(losses[0] == 0.0);
  // Soft labels are accepted.
  for (auto& w : b.weights) w = 1.0f;
  for (auto& l : b.labels) l = 0.25f;
  CHECK_EQ(train(c, b), 5);
  const auto pred = predict(c, b);
  double mean = 0;
  for (double x : pred) mean += x;
  CHECK_NEAR(mean / static_cast<double>(pred.size()), 0.25, 0.05);
  oxw_fm_free(a);
  oxw_fm_free(c);
}

TEST(fm_divergence_restores_model) {
  const Batch b = fmsynth::make(2000, 21);
  oxw_fm* fm = oxw_fm_create(kN, 16, 0.5, 1);
  const auto before = params(fm);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 5, 0, 0, 20, 1), 0);
  std::vector<double> losses(20, -1);
  CHECK_EQ(oxw_fm_train(fm, b.rows(), b.row_ptr.data(), b.indices.data(), b.values.data(), b.labels.data(), nullptr,
                        losses.data(), 20),
           OXW_E_DIVERGED);
  CHECK(params(fm) == before);
  CHECK(losses[0] == -1);
  CHECK_EQ(oxw_fm_trained_rows(fm), 0);
  oxw_fm_free(fm);
}

TEST(fm_edge_cases_and_bad_args) {
  CHECK(oxw_fm_create(0, 4, 0.1, 1) == nullptr);
  CHECK(oxw_fm_create(-1, 4, 0.1, 1) == nullptr);
  CHECK(oxw_fm_create(10, -1, 0.1, 1) == nullptr);
  CHECK(oxw_fm_create(10, OXW_FM_MAX_RANK + 1, 0.1, 1) == nullptr);
  CHECK(oxw_fm_create(OXW_FM_MAX_FEATURES + 1, 0, 0.1, 1) == nullptr);
  CHECK(oxw_fm_create(OXW_FM_MAX_FEATURES, 64, 0.1, 1) == nullptr);  // too many parameters
  CHECK(oxw_fm_create(10, 4, -0.1, 1) == nullptr);
  CHECK(oxw_fm_create(10, 4, NAN, 1) == nullptr);
  oxw_fm_free(nullptr);
  CHECK_EQ(oxw_fm_n_features(nullptr), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_rank(nullptr), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_trained_rows(nullptr), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_num_params(nullptr), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_get_params(nullptr, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_serialize(nullptr, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_get_hyperparams(nullptr, nullptr, nullptr, nullptr, nullptr, nullptr), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_set_hyperparams(nullptr, 0.1, 0, 0, 1, 1), OXW_E_INVALID_ARG);

  oxw_fm* fm = oxw_fm_create(4, 2, 0.1, 1);
  const auto before = params(fm);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0, 0, 0, 1, 1), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, INFINITY, 0, 0, 1, 1), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0.1, -1, 0, 1, 1), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0.1, 0, NAN, 1, 1), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0.1, 0, 0, -1, 1), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0.1, 0, 0, 10001, 1), OXW_E_INVALID_ARG);
  double lr = 0;
  int32_t epochs = 0;
  CHECK_EQ(oxw_fm_get_hyperparams(fm, &lr, nullptr, nullptr, &epochs, nullptr), 0);
  CHECK(lr == 0.01 && epochs == 5);  // defaults kept

  // Empty batch: valid, nothing changes, losses 0.
  double losses[5] = {1, 1, 1, 1, 1};
  const int64_t rp0[1] = {0};
  CHECK_EQ(oxw_fm_train(fm, 0, rp0, nullptr, nullptr, nullptr, nullptr, losses, 5), 5);
  CHECK(losses[0] == 0.0 && losses[4] == 0.0);
  CHECK_EQ(oxw_fm_train(fm, 0, nullptr, nullptr, nullptr, nullptr, nullptr, nullptr, 0), 5);
  CHECK_EQ(oxw_fm_predict(fm, 0, nullptr, nullptr, nullptr, nullptr, 0), 0);
  CHECK(params(fm) == before);
  CHECK_EQ(oxw_fm_trained_rows(fm), 0);

  const int64_t rp[3] = {0, 2, 3};
  const int32_t idx[3] = {0, 3, 1};
  const float val[3] = {1, 0.5f, -1};
  const float lab[2] = {1, 0};
  const float wts[2] = {1, 2};
  CHECK_EQ(oxw_fm_train(nullptr, 2, rp, idx, val, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, -1, rp, idx, val, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, nullptr, idx, val, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, rp, nullptr, val, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, nullptr, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, val, nullptr, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, val, lab, wts, losses, 4), OXW_E_INVALID_ARG);  // capacity < epochs
  const int64_t rp_bad0[3] = {1, 2, 3};
  const int64_t rp_dec[3] = {0, 2, 1};
  CHECK_EQ(oxw_fm_train(fm, 2, rp_bad0, idx, val, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, rp_dec, idx, val, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  const int32_t idx_oob[3] = {0, 4, 1};
  const int32_t idx_neg[3] = {0, -1, 1};
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx_oob, val, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx_neg, val, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  const float val_nan[3] = {1, NAN, 1};
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, val_nan, lab, wts, nullptr, 0), OXW_E_INVALID_ARG);
  const float lab_bad[2] = {1, 1.5f};
  const float lab_nan[2] = {NAN, 0};
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, val, lab_bad, wts, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, val, lab_nan, wts, nullptr, 0), OXW_E_INVALID_ARG);
  const float w_neg[2] = {1, -1};
  const float w_inf[2] = {INFINITY, 1};
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, val, lab, w_neg, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, val, lab, w_inf, nullptr, 0), OXW_E_INVALID_ARG);
  CHECK(params(fm) == before);  // nothing changed by any rejected call

  double out[2] = {-1, -1};
  CHECK_EQ(oxw_fm_predict(fm, 2, rp, idx, val, out, 1), 2);  // too small: size only
  CHECK(out[0] == -1);
  CHECK_EQ(oxw_fm_predict(fm, 2, rp, idx, val, nullptr, 0), 2);
  CHECK_EQ(oxw_fm_predict(fm, 2, rp, idx_oob, val, out, 2), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_predict(nullptr, 2, rp, idx, val, out, 2), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_predict(fm, 2, rp, idx, val, out, 2), 2);
  CHECK(out[0] > 0 && out[0] < 1);
  double y = 0;
  CHECK_EQ(oxw_fm_logit(fm, 1, idx_oob + 1, val, &y), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_logit(fm, -1, idx, val, &y), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_logit(fm, 1, idx, val, nullptr), OXW_E_INVALID_ARG);
  CHECK_EQ(oxw_fm_logit(nullptr, 1, idx, val, &y), OXW_E_INVALID_ARG);
  // Training with epochs = 0 only counts rows.
  CHECK_EQ(oxw_fm_set_hyperparams(fm, 0.1, 0, 0, 0, 1), 0);
  CHECK_EQ(oxw_fm_train(fm, 2, rp, idx, val, lab, wts, nullptr, 0), 0);
  CHECK(params(fm) == before);
  CHECK_EQ(oxw_fm_trained_rows(fm), 2);
  oxw_fm_free(fm);
}
