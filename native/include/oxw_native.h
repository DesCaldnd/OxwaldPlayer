/*
 * OxwaldPlayer native library (liboxw_native) — plain C ABI for dart:ffi.
 *
 * Conventions:
 *  - No C++ types cross this boundary; all sizes are int64_t element counts (not bytes).
 *  - Memory is owned by the caller: functions take an output buffer + its capacity (in elements)
 *    and return the number of elements they need. If the capacity is too small (or the buffer is
 *    NULL) nothing is written and the needed size is still returned, so a caller can query with
 *    (NULL, 0) first. Negative return values are errors (OXW_E_*).
 *  - All functions are thread-safe and re-entrant (internal tables are immutable after a
 *    thread-safe lazy init).
 *
 * Mel front-end: exactly Essentia TensorflowInputMusiCNN (see docs/ml/MODELS.md "Препроцессинг"):
 * 16 kHz mono float, frames of 512 with hop 256, first frame centred on sample 0 (256 zeros of left
 * padding, zero-padded tail), symmetric non-normalized Hann, |FFT_512|^2, 96 Slaney mel bands
 * 0..8000 Hz with unit_tri normalization, log10(1 + 10000 * band).
 */
#ifndef OXW_NATIVE_H
#define OXW_NATIVE_H

#include <stdint.h>

#if defined(_WIN32)
#define OXW_API __declspec(dllexport)
#else
#define OXW_API __attribute__((visibility("default")))
#endif

#ifdef __cplusplus
extern "C" {
#endif

#define OXW_MEL_SAMPLE_RATE 16000
#define OXW_MEL_FRAME_SIZE 512
#define OXW_MEL_HOP_SIZE 256
#define OXW_MEL_BANDS 96

#define OXW_EFFNET_PATCH_FRAMES 128
#define OXW_EFFNET_PATCH_HOP 62
#define OXW_MUSICNN_PATCH_FRAMES 187
#define OXW_MUSICNN_PATCH_HOP 93

#define OXW_FRAGMENT_MS 10000

/* Error codes (always negative). */
#define OXW_E_INVALID_ARG (-1)
#define OXW_E_OVERFLOW (-2)
#define OXW_E_DIVERGED (-3) /* FM training produced non-finite parameters (lr too high) */

/* ABI version of this header; bump on any incompatible change. */
#define OXW_ABI_VERSION 1
OXW_API int32_t oxw_abi_version(void);

/* ---- Mel spectrogram ------------------------------------------------------------------------ */

/* Number of frames for n_samples of 16 kHz audio: ceil((n + 256) / 256). n = 0 gives 1 frame. */
OXW_API int64_t oxw_mel_num_frames(int64_t n_samples);

/*
 * Log-mel spectrogram of n_samples of 16 kHz mono audio, row-major [frames][96] float32.
 * Returns frames * 96 (elements needed); writes only if out != NULL and out_capacity >= that.
 */
OXW_API int64_t oxw_mel(const float* samples, int64_t n_samples, float* out, int64_t out_capacity);

/* ---- Patches ---------------------------------------------------------------------------------- */

/* Number of full patches: 1 + floor((n_frames - patch) / hop), 0 if n_frames < patch. */
OXW_API int64_t oxw_num_patches(int64_t n_frames, int32_t patch_frames, int32_t hop_frames);

/*
 * Splits a [n_frames][96] mel into [n_patches][patch_frames][96] (last partial patch dropped).
 * Returns n_patches * patch_frames * 96 (elements needed).
 */
OXW_API int64_t oxw_patches(const float* mel, int64_t n_frames, int32_t patch_frames, int32_t hop_frames,
                            float* out, int64_t out_capacity);

/* ---- Downmix + resample to 16 kHz mono ------------------------------------------------------- */

/* Output length for n_frames input frames at in_rate: ceil(n_frames * 16000 / in_rate). */
OXW_API int64_t oxw_resample_num_out(int64_t n_frames, int32_t in_rate);

/*
 * Interleaved float PCM [n_frames][channels] at in_rate Hz -> 16 kHz mono (mean of channels).
 * Kaiser-windowed sinc low-pass (beta 8.6, ~80 dB stopband, cutoff 0.92 * the lower Nyquist,
 * 32 zero crossings), polyphase table of 512 phases per zero crossing with linear interpolation;
 * samples outside the input are treated as zero. in_rate == 16000 is a plain downmix/copy.
 * Matches Essentia MonoLoader's default resampler (libsamplerate SINC_MEDIUM) to a log-mel
 * mean |d| of ~1e-4 (top two bands up to ~0.1).
 * Returns the number of output samples needed (oxw_resample_num_out).
 */
OXW_API int64_t oxw_resample_to_16k_mono(const float* interleaved, int64_t n_frames, int32_t channels,
                                         int32_t in_rate, float* out, int64_t out_capacity);

/* ---- Analysis fragments ----------------------------------------------------------------------- */

/*
 * Analysis fragments for a track of duration_ms: up to 3 fragments of fragment_ms (normally
 * OXW_FRAGMENT_MS) centred at 25 / 50 / 75 % of the track and clamped into [0, duration].
 *   duration >= 3 * fragment : 3 fragments at 25/50/75 % (they may overlap below 4 * fragment);
 *   2 * fragment <= d < 3 * f: 2 fragments centred at 1/4 and 3/4 (no overlap);
 *   fragment <= d < 2 * f    : 1 fragment centred at 1/2;
 *   0 < d < fragment         : 1 fragment covering the whole track [0, d);
 *   d <= 0                   : 0 fragments.
 * Writes pairs (start_ms, length_ms) into out_pairs (capacity counted in pairs).
 * Returns the number of fragments (pairs needed).
 */
OXW_API int32_t oxw_fragment_offsets(int64_t duration_ms, int64_t fragment_ms, int64_t* out_pairs,
                                     int32_t capacity_pairs);

/* ---- Factorization machine (model ctx(c), spec §8.4) ------------------------------------------ */
/*
 * Binary FM (Rendle 2010), degree 2, all pairwise interactions:
 *   y(x) = w0 + sum_i w_i x_i + sum_{i<j} <v_i, v_j> x_i x_j
 *        = w0 + sum_i w_i x_i + 1/2 sum_f [(sum_i v_if x_i)^2 - sum_i v_if^2 x_i^2]   (O(k * nnz))
 *   p(x) = sigmoid(y(x)) = probability that the track is finished in this context.
 *
 * Training: plain SGD on the weighted logistic loss, one pass per epoch over a deterministic
 * Fisher-Yates shuffle (splitmix64 seeded with the hyperparameter seed at every oxw_fm_train call).
 * For a sample (x, t, s) (label t, weight s) with g = s * (p - t), for every nonzero x_i (L2 is
 * applied lazily, only to the parameters of present features, scaled by the sample weight so a
 * weight-0 sample is a no-op; w0 is not regularized):
 *   w0   -= lr * g
 *   w_i  -= lr * (g x_i + s l2_w w_i)
 *   v_if -= lr * (g x_i (S_f - v_if x_i) + s l2_v v_if),   S_f = sum_j v_jf x_j (before the update)
 * Plain SGD needs reasonably scaled inputs: keep |x_i| <~ 1 and sum_i x_i^2 <~ 20 (one-hots, cyclic
 * sin/cos, an embedding with per-dimension std <~ 0.5); with lr * sum x^2 >> 1 it diverges — then
 * the model is restored to its state before the call and OXW_E_DIVERGED is returned.
 * Parameters are double; feature values / labels / weights are float. Sigmoid and log-loss are
 * computed in a numerically stable way (no overflow for any finite y). Compiled with
 * -ffp-contract=off so results are identical across ABIs and to the Dart reference (DartFm).
 *
 * Samples are sparse CSR rows: row r has nonzeros row_ptr[r] .. row_ptr[r+1]-1 of indices (int32,
 * in [0, n_features), should be unique within a row) and values (float, finite); row_ptr has n_rows+1
 * entries with row_ptr[0] == 0, non-decreasing. Labels in [0, 1] (soft labels allowed), sample
 * weights >= 0 (weights == NULL means all 1). All arguments are validated before anything changes.
 *
 * A model handle is not safe for concurrent use from several threads (distinct handles are).
 *
 * Serialized format (little-endian, 64-byte header + parameters):
 *   0  char[4] "OXFM"          4 u32 version (1)       8 i32 n_features     12 i32 rank
 *   16 f64 lr                  24 f64 l2_w             32 f64 l2_v          40 i32 epochs
 *   44 u32 reserved (0)        48 u64 seed             56 u64 trained_rows
 *   64 f64 params[1 + n + n * k] = [w0, w[n], V[n][k] row-major]
 */
typedef struct oxw_fm oxw_fm;

#define OXW_FM_FORMAT_VERSION 1
#define OXW_FM_HEADER_BYTES 64
#define OXW_FM_MAX_FEATURES (1 << 24)
#define OXW_FM_MAX_RANK 256
#define OXW_FM_MAX_PARAMS (1LL << 28)

/*
 * New model: w0 = w = 0, V uniform in [-init_scale, init_scale] from splitmix64(seed).
 * Default hyperparameters: lr 0.01, l2_w 1e-4, l2_v 1e-4, epochs 5, seed = seed.
 * Returns NULL on invalid arguments (n_features in [1, OXW_FM_MAX_FEATURES], rank in
 * [0, OXW_FM_MAX_RANK], (1 + rank) * n_features + 1 <= OXW_FM_MAX_PARAMS, init_scale finite >= 0).
 */
OXW_API oxw_fm* oxw_fm_create(int32_t n_features, int32_t rank, double init_scale, uint64_t seed);
OXW_API void oxw_fm_free(oxw_fm* fm); /* NULL is a no-op */

OXW_API int32_t oxw_fm_n_features(const oxw_fm* fm); /* or OXW_E_INVALID_ARG for NULL */
OXW_API int32_t oxw_fm_rank(const oxw_fm* fm);
/* Total rows passed to successful oxw_fm_train calls (times 1, not times epochs); -1 for NULL. */
OXW_API int64_t oxw_fm_trained_rows(const oxw_fm* fm);

/* lr finite > 0, l2_w / l2_v finite >= 0, epochs in [0, 10000]. Returns 0 or OXW_E_INVALID_ARG. */
OXW_API int32_t oxw_fm_set_hyperparams(oxw_fm* fm, double lr, double l2_w, double l2_v, int32_t epochs,
                                       uint64_t seed);
/* Reads the hyperparameters (any output pointer may be NULL). Returns 0 or OXW_E_INVALID_ARG. */
OXW_API int32_t oxw_fm_get_hyperparams(const oxw_fm* fm, double* lr, double* l2_w, double* l2_v,
                                       int32_t* epochs, uint64_t* seed);

/*
 * Trains epochs passes over the batch. If out_epoch_loss != NULL it must have capacity >= epochs
 * and receives the weighted mean log-loss of every epoch (progressive: each sample's loss is taken
 * just before its update; 0 when the total weight is 0). Returns epochs, or a negative error (then
 * the model is unchanged, including OXW_E_DIVERGED). n_rows == 0 is valid (nothing changes, losses 0).
 */
OXW_API int32_t oxw_fm_train(oxw_fm* fm, int64_t n_rows, const int64_t* row_ptr, const int32_t* indices,
                             const float* values, const float* labels, const float* weights,
                             double* out_epoch_loss, int64_t out_capacity);

/* Probabilities for n_rows CSR rows into out (capacity >= n_rows). Returns n_rows (needed) or error. */
OXW_API int64_t oxw_fm_predict(const oxw_fm* fm, int64_t n_rows, const int64_t* row_ptr,
                               const int32_t* indices, const float* values, double* out,
                               int64_t out_capacity);

/* Raw score y(x) (logit) of one row with nnz entries into *out; 0 or error. */
OXW_API int32_t oxw_fm_logit(const oxw_fm* fm, int64_t nnz, const int32_t* indices, const float* values,
                             double* out);

/* Parameters [w0, w[n], V[n][k]]: get returns the count needed (1 + n + n*k), set takes exactly it. */
OXW_API int64_t oxw_fm_num_params(const oxw_fm* fm);
OXW_API int64_t oxw_fm_get_params(const oxw_fm* fm, double* out, int64_t out_capacity);
OXW_API int32_t oxw_fm_set_params(oxw_fm* fm, const double* params, int64_t n_params); /* finite */

/* Serializes into out (bytes); returns the number of bytes needed (writes only if it fits). */
OXW_API int64_t oxw_fm_serialize(const oxw_fm* fm, uint8_t* out, int64_t out_capacity);
/* New model from serialized bytes; NULL if malformed (magic, version, sizes, non-finite values). */
OXW_API oxw_fm* oxw_fm_deserialize(const uint8_t* data, int64_t size);

#ifdef __cplusplus
}
#endif

#endif /* OXW_NATIVE_H */
