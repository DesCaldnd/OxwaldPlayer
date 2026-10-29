// FM training benchmark: 50k samples (12 context nonzeros + 32 dense embedding dims + 1 track bucket),
// rank 16, 5 epochs. Usage: oxw_fm_bench [rows] [epochs]
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <vector>

#include "fm_synth.h"
#include "oxw_native.h"

int main(int argc, char** argv) {
  const int64_t rows = argc > 1 ? std::atoll(argv[1]) : 50000;
  const int32_t epochs = argc > 2 ? std::atoi(argv[2]) : 5;
  const int32_t buckets = 1024;
  const fmsynth::Batch b = fmsynth::make(rows, 42, 0.05, buckets);
  oxw_fm* fm = oxw_fm_create(fmsynth::kCtx + fmsynth::kEmb + buckets, 16, 0.05, 1);
  oxw_fm_set_hyperparams(fm, 0.01, 1e-4, 1e-4, epochs, 1);
  std::vector<double> losses(static_cast<std::size_t>(epochs));
  const auto t0 = std::chrono::steady_clock::now();
  oxw_fm_train(fm, b.rows(), b.row_ptr.data(), b.indices.data(), b.values.data(), b.labels.data(), b.weights.data(),
               losses.data(), epochs);
  const auto t1 = std::chrono::steady_clock::now();
  std::vector<double> p(static_cast<std::size_t>(rows));
  oxw_fm_predict(fm, b.rows(), b.row_ptr.data(), b.indices.data(), b.values.data(), p.data(), rows);
  const auto t2 = std::chrono::steady_clock::now();
  const double train_ms = std::chrono::duration<double, std::milli>(t1 - t0).count();
  const double pred_ms = std::chrono::duration<double, std::milli>(t2 - t1).count();
  std::printf("train %lld rows x %d epochs (nnz/row %.1f, rank 16): %.1f ms; predict %lld rows: %.1f ms\n",
              static_cast<long long>(rows), epochs, static_cast<double>(b.indices.size()) / static_cast<double>(rows),
              train_ms, static_cast<long long>(rows), pred_ms);
  std::printf("loss %.4f -> %.4f, train AUC %.4f\n", losses.front(), losses.back(), fmsynth::auc(p, b.labels));
  oxw_fm_free(fm);
  return 0;
}
