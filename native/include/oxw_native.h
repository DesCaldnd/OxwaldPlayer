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

#ifdef __cplusplus
}
#endif

#endif /* OXW_NATIVE_H */
