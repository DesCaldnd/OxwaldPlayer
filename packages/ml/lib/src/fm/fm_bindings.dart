// Hand-written dart:ffi bindings for the `oxw_fm_*` part of native/include/oxw_native.h.
import 'dart:ffi';

/// Opaque `oxw_fm` model handle.
final class OxwFm extends Opaque {}

/// Raw `oxw_fm_*` C ABI. Looked up separately from the mel bindings, so an older library without the FM
/// symbols still loads for the mel front-end (lookup then throws and [NativeFm.tryLoadBindings] returns `null`).
final class FmNativeBindings {
  FmNativeBindings(DynamicLibrary lib)
    : create = lib
          .lookupFunction<
            Pointer<OxwFm> Function(Int32, Int32, Double, Uint64),
            Pointer<OxwFm> Function(int, int, double, int)
          >('oxw_fm_create'),
      freePtr = lib.lookup<NativeFunction<Void Function(Pointer<OxwFm>)>>('oxw_fm_free'),
      free = lib.lookupFunction<Void Function(Pointer<OxwFm>), void Function(Pointer<OxwFm>)>('oxw_fm_free'),
      nFeatures = lib.lookupFunction<Int32 Function(Pointer<OxwFm>), int Function(Pointer<OxwFm>)>('oxw_fm_n_features'),
      rank = lib.lookupFunction<Int32 Function(Pointer<OxwFm>), int Function(Pointer<OxwFm>)>('oxw_fm_rank'),
      trainedRows = lib.lookupFunction<Int64 Function(Pointer<OxwFm>), int Function(Pointer<OxwFm>)>(
        'oxw_fm_trained_rows',
      ),
      setHyperparams = lib
          .lookupFunction<
            Int32 Function(Pointer<OxwFm>, Double, Double, Double, Int32, Uint64),
            int Function(Pointer<OxwFm>, double, double, double, int, int)
          >('oxw_fm_set_hyperparams'),
      getHyperparams = lib
          .lookupFunction<
            Int32 Function(
              Pointer<OxwFm>,
              Pointer<Double>,
              Pointer<Double>,
              Pointer<Double>,
              Pointer<Int32>,
              Pointer<Uint64>,
            ),
            int Function(
              Pointer<OxwFm>,
              Pointer<Double>,
              Pointer<Double>,
              Pointer<Double>,
              Pointer<Int32>,
              Pointer<Uint64>,
            )
          >('oxw_fm_get_hyperparams'),
      train = lib
          .lookupFunction<
            Int32 Function(
              Pointer<OxwFm>,
              Int64,
              Pointer<Int64>,
              Pointer<Int32>,
              Pointer<Float>,
              Pointer<Float>,
              Pointer<Float>,
              Pointer<Double>,
              Int64,
            ),
            int Function(
              Pointer<OxwFm>,
              int,
              Pointer<Int64>,
              Pointer<Int32>,
              Pointer<Float>,
              Pointer<Float>,
              Pointer<Float>,
              Pointer<Double>,
              int,
            )
          >('oxw_fm_train'),
      predict = lib
          .lookupFunction<
            Int64 Function(
              Pointer<OxwFm>,
              Int64,
              Pointer<Int64>,
              Pointer<Int32>,
              Pointer<Float>,
              Pointer<Double>,
              Int64,
            ),
            int Function(Pointer<OxwFm>, int, Pointer<Int64>, Pointer<Int32>, Pointer<Float>, Pointer<Double>, int)
          >('oxw_fm_predict'),
      logit = lib
          .lookupFunction<
            Int32 Function(Pointer<OxwFm>, Int64, Pointer<Int32>, Pointer<Float>, Pointer<Double>),
            int Function(Pointer<OxwFm>, int, Pointer<Int32>, Pointer<Float>, Pointer<Double>)
          >('oxw_fm_logit'),
      numParams = lib.lookupFunction<Int64 Function(Pointer<OxwFm>), int Function(Pointer<OxwFm>)>('oxw_fm_num_params'),
      getParams = lib
          .lookupFunction<
            Int64 Function(Pointer<OxwFm>, Pointer<Double>, Int64),
            int Function(Pointer<OxwFm>, Pointer<Double>, int)
          >('oxw_fm_get_params'),
      setParams = lib
          .lookupFunction<
            Int32 Function(Pointer<OxwFm>, Pointer<Double>, Int64),
            int Function(Pointer<OxwFm>, Pointer<Double>, int)
          >('oxw_fm_set_params'),
      serialize = lib
          .lookupFunction<
            Int64 Function(Pointer<OxwFm>, Pointer<Uint8>, Int64),
            int Function(Pointer<OxwFm>, Pointer<Uint8>, int)
          >('oxw_fm_serialize'),
      deserialize = lib
          .lookupFunction<Pointer<OxwFm> Function(Pointer<Uint8>, Int64), Pointer<OxwFm> Function(Pointer<Uint8>, int)>(
            'oxw_fm_deserialize',
          );

  final Pointer<OxwFm> Function(int nFeatures, int rank, double initScale, int seed) create;

  /// `oxw_fm_free` (used as the native finalizer).
  final Pointer<NativeFunction<Void Function(Pointer<OxwFm>)>> freePtr;
  final void Function(Pointer<OxwFm>) free;
  final int Function(Pointer<OxwFm>) nFeatures;
  final int Function(Pointer<OxwFm>) rank;
  final int Function(Pointer<OxwFm>) trainedRows;
  final int Function(Pointer<OxwFm>, double lr, double l2W, double l2V, int epochs, int seed) setHyperparams;
  final int Function(Pointer<OxwFm>, Pointer<Double>, Pointer<Double>, Pointer<Double>, Pointer<Int32>, Pointer<Uint64>)
  getHyperparams;
  final int Function(
    Pointer<OxwFm>,
    int nRows,
    Pointer<Int64> rowPtr,
    Pointer<Int32> indices,
    Pointer<Float> values,
    Pointer<Float> labels,
    Pointer<Float> weights,
    Pointer<Double> outLoss,
    int capacity,
  )
  train;
  final int Function(Pointer<OxwFm>, int, Pointer<Int64>, Pointer<Int32>, Pointer<Float>, Pointer<Double>, int) predict;
  final int Function(Pointer<OxwFm>, int nnz, Pointer<Int32>, Pointer<Float>, Pointer<Double>) logit;
  final int Function(Pointer<OxwFm>) numParams;
  final int Function(Pointer<OxwFm>, Pointer<Double>, int) getParams;
  final int Function(Pointer<OxwFm>, Pointer<Double>, int) setParams;
  final int Function(Pointer<OxwFm>, Pointer<Uint8>, int) serialize;
  final Pointer<OxwFm> Function(Pointer<Uint8>, int) deserialize;
}
