// Factorization machine (degree 2) with SGD on the weighted logistic loss. See oxw_native.h for the
// exact math; packages/ml/lib/src/fm/dart_fm.dart mirrors it operation by operation (keep in sync).
#include <cmath>
#include <cstring>
#include <new>
#include <vector>

#include "oxw_native.h"

struct oxw_fm {
  int32_t n = 0;
  int32_t k = 0;
  double lr = 0.01;
  double l2_w = 1e-4;
  double l2_v = 1e-4;
  int32_t epochs = 5;
  uint64_t seed = 0;
  int64_t trained_rows = 0;
  // [w0, w[n], V[n][k]]
  std::vector<double> params;

  double* w() { return params.data() + 1; }
  const double* w() const { return params.data() + 1; }
  double* v() { return params.data() + 1 + n; }
  const double* v() const { return params.data() + 1 + n; }
};

namespace {

constexpr char kMagic[4] = {'O', 'X', 'F', 'M'};

struct SplitMix64 {
  uint64_t state;
  uint64_t next() {
    uint64_t z = (state += 0x9E3779B97F4A7C15ULL);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    return z ^ (z >> 31);
  }
  // Uniform in [0, 1) with 53 random bits (exact in double).
  double uniform() { return static_cast<double>(next() >> 11) * (1.0 / 9007199254740992.0); }
};

double sigmoid(double y) {
  if (y >= 0) return 1.0 / (1.0 + std::exp(-y));
  const double e = std::exp(y);
  return e / (1.0 + e);
}

// log(1 + x) for x >= 0, accurate for tiny x (Goldberg); written out (instead of std::log1p) so the
// Dart reference can reproduce it exactly.
double log1p_acc(double x) {
  const double u = 1.0 + x;
  if (u == 1.0) return x;
  return std::log(u) * x / (u - 1.0);
}

// Log-loss of logit y for a (possibly soft) label t: max(y, 0) - t*y + log(1 + exp(-|y|)).
double log_loss(double y, double t) { return (y > 0 ? y : 0.0) - t * y + log1p_acc(std::exp(-std::fabs(y))); }

bool is_finite(double x) { return std::isfinite(x); }

bool valid_params(int32_t n, int32_t k) {
  if (n < 1 || n > OXW_FM_MAX_FEATURES || k < 0 || k > OXW_FM_MAX_RANK) return false;
  return (1LL + k) * n + 1 <= OXW_FM_MAX_PARAMS;
}

bool valid_hyper(double lr, double l2_w, double l2_v, int32_t epochs) {
  return is_finite(lr) && lr > 0 && is_finite(l2_w) && l2_w >= 0 && is_finite(l2_v) && l2_v >= 0 && epochs >= 0 &&
         epochs <= 10000;
}

// Validates CSR rows (and labels/weights when given). Returns 0 or OXW_E_INVALID_ARG.
int32_t check_rows(const oxw_fm* fm, int64_t n_rows, const int64_t* row_ptr, const int32_t* indices,
                   const float* values, const float* labels, const float* weights, bool need_labels) {
  if (fm == nullptr || n_rows < 0) return OXW_E_INVALID_ARG;
  if (n_rows == 0) return 0;
  if (row_ptr == nullptr || row_ptr[0] != 0) return OXW_E_INVALID_ARG;
  for (int64_t r = 0; r < n_rows; ++r) {
    if (row_ptr[r + 1] < row_ptr[r]) return OXW_E_INVALID_ARG;
  }
  const int64_t nnz = row_ptr[n_rows];
  if (nnz > 0 && (indices == nullptr || values == nullptr)) return OXW_E_INVALID_ARG;
  for (int64_t j = 0; j < nnz; ++j) {
    if (indices[j] < 0 || indices[j] >= fm->n || !is_finite(values[j])) return OXW_E_INVALID_ARG;
  }
  if (need_labels) {
    if (labels == nullptr) return OXW_E_INVALID_ARG;
    for (int64_t r = 0; r < n_rows; ++r) {
      if (!(labels[r] >= 0.0f && labels[r] <= 1.0f)) return OXW_E_INVALID_ARG;
      if (weights != nullptr && !(is_finite(weights[r]) && weights[r] >= 0.0f)) return OXW_E_INVALID_ARG;
    }
  }
  return 0;
}

// y(x) of one row; fills sums[f] = S_f when sums != nullptr. Per factor f, S_f and the sum of squares
// accumulate over the nonzeros in row order; the interaction term then sums (S_f^2 - Q_f) over f in order
// (DartFm uses the same order, so results agree to the last bit up to libm differences in exp/log).
double logit(const oxw_fm* fm, int64_t nnz, const int32_t* idx, const float* val, double* sums) {
  const int32_t k = fm->k;
  const double* w = fm->w();
  const double* v = fm->v();
  double s[OXW_FM_MAX_RANK];
  double q[OXW_FM_MAX_RANK];
  for (int32_t f = 0; f < k; ++f) s[f] = q[f] = 0.0;
  double y = fm->params[0];
  for (int64_t j = 0; j < nnz; ++j) {
    const double x = static_cast<double>(val[j]);
    y += w[idx[j]] * x;
    const double* vi = v + static_cast<int64_t>(idx[j]) * k;
    for (int32_t f = 0; f < k; ++f) {
      const double t = vi[f] * x;
      s[f] += t;
      q[f] += t * t;
    }
  }
  double inter = 0.0;
  for (int32_t f = 0; f < k; ++f) inter += s[f] * s[f] - q[f];
  if (sums != nullptr) {
    for (int32_t f = 0; f < k; ++f) sums[f] = s[f];
  }
  return y + 0.5 * inter;
}

template <typename T>
void put(uint8_t* out, int64_t& pos, T x) {
  std::memcpy(out + pos, &x, sizeof(T));
  pos += static_cast<int64_t>(sizeof(T));
}

template <typename T>
T get(const uint8_t* in, int64_t& pos) {
  T x;
  std::memcpy(&x, in + pos, sizeof(T));
  pos += static_cast<int64_t>(sizeof(T));
  return x;
}

}  // namespace

extern "C" {

oxw_fm* oxw_fm_create(int32_t n_features, int32_t rank, double init_scale, uint64_t seed) {
  if (!valid_params(n_features, rank) || !is_finite(init_scale) || init_scale < 0) return nullptr;
  oxw_fm* fm = new (std::nothrow) oxw_fm();
  if (fm == nullptr) return nullptr;
  fm->n = n_features;
  fm->k = rank;
  fm->seed = seed;
  fm->params.assign(static_cast<std::size_t>(1 + n_features + static_cast<int64_t>(n_features) * rank), 0.0);
  SplitMix64 rng{seed};
  double* v = fm->v();
  const int64_t nv = static_cast<int64_t>(n_features) * rank;
  for (int64_t i = 0; i < nv; ++i) v[i] = (2.0 * rng.uniform() - 1.0) * init_scale;
  return fm;
}

void oxw_fm_free(oxw_fm* fm) { delete fm; }

int32_t oxw_fm_n_features(const oxw_fm* fm) { return fm == nullptr ? OXW_E_INVALID_ARG : fm->n; }

int32_t oxw_fm_rank(const oxw_fm* fm) { return fm == nullptr ? OXW_E_INVALID_ARG : fm->k; }

int64_t oxw_fm_trained_rows(const oxw_fm* fm) { return fm == nullptr ? OXW_E_INVALID_ARG : fm->trained_rows; }

int32_t oxw_fm_set_hyperparams(oxw_fm* fm, double lr, double l2_w, double l2_v, int32_t epochs, uint64_t seed) {
  if (fm == nullptr || !valid_hyper(lr, l2_w, l2_v, epochs)) return OXW_E_INVALID_ARG;
  fm->lr = lr;
  fm->l2_w = l2_w;
  fm->l2_v = l2_v;
  fm->epochs = epochs;
  fm->seed = seed;
  return 0;
}

int32_t oxw_fm_get_hyperparams(const oxw_fm* fm, double* lr, double* l2_w, double* l2_v, int32_t* epochs,
                               uint64_t* seed) {
  if (fm == nullptr) return OXW_E_INVALID_ARG;
  if (lr != nullptr) *lr = fm->lr;
  if (l2_w != nullptr) *l2_w = fm->l2_w;
  if (l2_v != nullptr) *l2_v = fm->l2_v;
  if (epochs != nullptr) *epochs = fm->epochs;
  if (seed != nullptr) *seed = fm->seed;
  return 0;
}

int32_t oxw_fm_train(oxw_fm* fm, int64_t n_rows, const int64_t* row_ptr, const int32_t* indices,
                     const float* values, const float* labels, const float* weights, double* out_epoch_loss,
                     int64_t out_capacity) {
  const int32_t rc = check_rows(fm, n_rows, row_ptr, indices, values, labels, weights, true);
  if (rc != 0) return rc;
  const int32_t epochs = fm->epochs;
  if (out_epoch_loss != nullptr && out_capacity < epochs) return OXW_E_INVALID_ARG;
  const int32_t k = fm->k;
  const double lr = fm->lr, l2_w = fm->l2_w, l2_v = fm->l2_v;
  double* w = fm->w();
  double* v = fm->v();
  std::vector<int64_t> order(static_cast<std::size_t>(n_rows));
  for (int64_t r = 0; r < n_rows; ++r) order[static_cast<std::size_t>(r)] = r;
  std::vector<double> sums(static_cast<std::size_t>(k > 0 ? k : 1));
  const std::vector<double> backup = fm->params;
  std::vector<double> losses(static_cast<std::size_t>(epochs));
  SplitMix64 rng{fm->seed};
  for (int32_t e = 0; e < epochs; ++e) {
    for (int64_t i = n_rows - 1; i > 0; --i) {
      const int64_t j = static_cast<int64_t>((rng.next() >> 11) % static_cast<uint64_t>(i + 1));
      const int64_t t = order[static_cast<std::size_t>(i)];
      order[static_cast<std::size_t>(i)] = order[static_cast<std::size_t>(j)];
      order[static_cast<std::size_t>(j)] = t;
    }
    double loss = 0.0, total = 0.0;
    for (int64_t q = 0; q < n_rows; ++q) {
      const int64_t r = order[static_cast<std::size_t>(q)];
      const int64_t b = row_ptr[r], nnz = row_ptr[r + 1] - b;
      const int32_t* idx = indices + b;
      const float* val = values + b;
      const double s = weights == nullptr ? 1.0 : static_cast<double>(weights[r]);
      const double t = static_cast<double>(labels[r]);
      const double y = logit(fm, nnz, idx, val, sums.data());
      loss += s * log_loss(y, t);
      total += s;
      const double g = s * (sigmoid(y) - t);
      fm->params[0] -= lr * g;
      for (int64_t j = 0; j < nnz; ++j) {
        const int64_t i = idx[j];
        const double x = static_cast<double>(val[j]);
        const double gx = g * x;
        w[i] -= lr * (gx + s * l2_w * w[i]);
        double* vi = v + i * k;
        for (int32_t f = 0; f < k; ++f) {
          const double vf = vi[f];
          vi[f] = vf - lr * (gx * (sums[static_cast<std::size_t>(f)] - vf * x) + s * l2_v * vf);
        }
      }
    }
    losses[static_cast<std::size_t>(e)] = total > 0 ? loss / total : 0.0;
  }
  for (double p : fm->params) {
    if (!is_finite(p)) {
      fm->params = backup;
      return OXW_E_DIVERGED;
    }
  }
  if (out_epoch_loss != nullptr && epochs > 0) {
    std::memcpy(out_epoch_loss, losses.data(), sizeof(double) * losses.size());
  }
  fm->trained_rows += n_rows;
  return epochs;
}

int64_t oxw_fm_predict(const oxw_fm* fm, int64_t n_rows, const int64_t* row_ptr, const int32_t* indices,
                       const float* values, double* out, int64_t out_capacity) {
  const int32_t rc = check_rows(fm, n_rows, row_ptr, indices, values, nullptr, nullptr, false);
  if (rc != 0) return rc;
  if (out == nullptr || out_capacity < n_rows) return n_rows;
  for (int64_t r = 0; r < n_rows; ++r) {
    const int64_t b = row_ptr[r];
    out[r] = sigmoid(logit(fm, row_ptr[r + 1] - b, indices + b, values + b, nullptr));
  }
  return n_rows;
}

int32_t oxw_fm_logit(const oxw_fm* fm, int64_t nnz, const int32_t* indices, const float* values, double* out) {
  if (out == nullptr || nnz < 0) return OXW_E_INVALID_ARG;
  const int64_t row_ptr[2] = {0, nnz};
  const int32_t rc = check_rows(fm, 1, row_ptr, indices, values, nullptr, nullptr, false);
  if (rc != 0) return rc;
  *out = logit(fm, nnz, indices, values, nullptr);
  return 0;
}

int64_t oxw_fm_num_params(const oxw_fm* fm) {
  return fm == nullptr ? OXW_E_INVALID_ARG : static_cast<int64_t>(fm->params.size());
}

int64_t oxw_fm_get_params(const oxw_fm* fm, double* out, int64_t out_capacity) {
  if (fm == nullptr) return OXW_E_INVALID_ARG;
  const int64_t need = static_cast<int64_t>(fm->params.size());
  if (out != nullptr && out_capacity >= need) std::memcpy(out, fm->params.data(), sizeof(double) * fm->params.size());
  return need;
}

int32_t oxw_fm_set_params(oxw_fm* fm, const double* params, int64_t n_params) {
  if (fm == nullptr || params == nullptr || n_params != static_cast<int64_t>(fm->params.size())) {
    return OXW_E_INVALID_ARG;
  }
  for (int64_t i = 0; i < n_params; ++i) {
    if (!is_finite(params[i])) return OXW_E_INVALID_ARG;
  }
  std::memcpy(fm->params.data(), params, sizeof(double) * fm->params.size());
  return 0;
}

int64_t oxw_fm_serialize(const oxw_fm* fm, uint8_t* out, int64_t out_capacity) {
  if (fm == nullptr) return OXW_E_INVALID_ARG;
  const int64_t need = OXW_FM_HEADER_BYTES + static_cast<int64_t>(sizeof(double) * fm->params.size());
  if (out == nullptr || out_capacity < need) return need;
  int64_t pos = 0;
  std::memcpy(out, kMagic, 4);
  pos = 4;
  put<uint32_t>(out, pos, OXW_FM_FORMAT_VERSION);
  put<int32_t>(out, pos, fm->n);
  put<int32_t>(out, pos, fm->k);
  put<double>(out, pos, fm->lr);
  put<double>(out, pos, fm->l2_w);
  put<double>(out, pos, fm->l2_v);
  put<int32_t>(out, pos, fm->epochs);
  put<uint32_t>(out, pos, 0);
  put<uint64_t>(out, pos, fm->seed);
  put<uint64_t>(out, pos, static_cast<uint64_t>(fm->trained_rows));
  std::memcpy(out + pos, fm->params.data(), sizeof(double) * fm->params.size());
  return need;
}

oxw_fm* oxw_fm_deserialize(const uint8_t* data, int64_t size) {
  if (data == nullptr || size < OXW_FM_HEADER_BYTES || std::memcmp(data, kMagic, 4) != 0) return nullptr;
  int64_t pos = 4;
  if (get<uint32_t>(data, pos) != OXW_FM_FORMAT_VERSION) return nullptr;
  const int32_t n = get<int32_t>(data, pos);
  const int32_t k = get<int32_t>(data, pos);
  const double lr = get<double>(data, pos);
  const double l2_w = get<double>(data, pos);
  const double l2_v = get<double>(data, pos);
  const int32_t epochs = get<int32_t>(data, pos);
  pos += 4;  // reserved
  const uint64_t seed = get<uint64_t>(data, pos);
  const uint64_t trained = get<uint64_t>(data, pos);
  if (!valid_params(n, k) || !valid_hyper(lr, l2_w, l2_v, epochs) || trained > (1ULL << 62)) return nullptr;
  const int64_t n_params = 1 + n + static_cast<int64_t>(n) * k;
  if (size != OXW_FM_HEADER_BYTES + n_params * static_cast<int64_t>(sizeof(double))) return nullptr;
  oxw_fm* fm = oxw_fm_create(n, k, 0.0, seed);
  if (fm == nullptr) return nullptr;
  std::memcpy(fm->params.data(), data + OXW_FM_HEADER_BYTES, sizeof(double) * static_cast<std::size_t>(n_params));
  for (double p : fm->params) {
    if (!is_finite(p)) {
      delete fm;
      return nullptr;
    }
  }
  fm->lr = lr;
  fm->l2_w = l2_w;
  fm->l2_v = l2_v;
  fm->epochs = epochs;
  fm->trained_rows = static_cast<int64_t>(trained);
  return fm;
}

}  // extern "C"
