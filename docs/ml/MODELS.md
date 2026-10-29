# Модели настроения (спецификация §7)

Все модели — готовые модели Essentia (Music Technology Group, Universitat Pompeu Fabra),
каталог <https://essentia.upf.edu/models/>. Скачиваются и готовятся скриптом
`tool/fetch_models.sh` в `app/assets/models/` (вместе с `manifest.json`). Хеши sha256
исходных файлов закреплены в скрипте (сверены 2026-10-29).

**Лицензия: CC BY-NC-SA 4.0** (<https://essentia.upf.edu/models/LICENSE>) — только
некоммерческое использование, с указанием авторства, производные — под той же лицензией.
В «О приложении» нужна строка: «Модели анализа музыки: Essentia, MTG-UPF, CC BY-NC-SA 4.0».

## Состав

| id | файл в APK | источник | вход → выход | классы | размер в APK |
|---|---|---|---|---|---|
| effnet (бэкбон) | `discogs-effnet-bsdynamic-1.onnx` | [feature-extractors/discogs-effnet/discogs-effnet-bsdynamic-1.onnx](https://essentia.upf.edu/models/feature-extractors/discogs-effnet/discogs-effnet-bsdynamic-1.onnx) (18 027 718 Б) | `melspectrogram [n,128,96]` → `embeddings [n,1280]`, `activations [n,400]` | 400 стилей Discogs (sigmoid) | 9 045 636 Б |
| musicnn (бэкбон для A/V) | `msd-musicnn-1.onnx` | [feature-extractors/musicnn/msd-musicnn-1.onnx](https://essentia.upf.edu/models/feature-extractors/musicnn/msd-musicnn-1.onnx) (3 168 334 Б) | `melspectrogram [n,187,96]` → `embeddings [n,200]`, `activations [n,50]` | 50 тегов MSD | 1 598 866 Б |
| mood_happy | `mood_happy-discogs-effnet-1.onnx` | classification-heads/mood_happy/ (514 097 Б) | `embeddings [n,1280]` → `activations [n,2]` softmax | happy, non_happy | 257 860 Б |
| mood_sad | `mood_sad-discogs-effnet-1.onnx` | classification-heads/mood_sad/ | то же | **non_sad, sad** | 257 856 Б |
| mood_relaxed | `mood_relaxed-discogs-effnet-1.onnx` | classification-heads/mood_relaxed/ | то же | **non_relaxed, relaxed** | 257 864 Б |
| mood_aggressive | `mood_aggressive-discogs-effnet-1.onnx` | classification-heads/mood_aggressive/ | то же | aggressive, not_aggressive | 257 870 Б |
| mood_party | `mood_party-discogs-effnet-1.onnx` | classification-heads/mood_party/ | то же | **non_party, party** | 257 860 Б |
| danceability | `danceability-discogs-effnet-1.onnx` | classification-heads/danceability/ | то же | danceable, not_danceable | 257 864 Б |
| mood_acoustic | `mood_acoustic-discogs-effnet-1.onnx` | classification-heads/mood_acoustic/ | то же | acoustic, non_acoustic | 257 866 Б |
| mood_electronic | `mood_electronic-discogs-effnet-1.onnx` | classification-heads/mood_electronic/ | то же | electronic, non_electronic | 257 870 Б |
| voice_instrumental | `voice_instrumental-discogs-effnet-1.onnx` | classification-heads/voice_instrumental/ | то же | instrumental, voice | 257 877 Б |
| mtg_jamendo_moodtheme | `mtg_jamendo_moodtheme-discogs-effnet-1.onnx` | classification-heads/mtg_jamendo_moodtheme/ (2 739 322 Б) | `embeddings [n,1280]` → `activations [n,56]` sigmoid (multilabel) | 56 тегов (action … uplifting) | 1 370 581 Б |
| arousal_valence_deam (основная) | `deam-msd-musicnn-2.onnx` | classification-heads/deam/ (82 032 Б) | `model/Placeholder:0 [n,200]` → `model/Identity:0 [n,2]` регрессия | **valence, arousal** (шкала 1…9) | 41 795 Б |
| arousal_valence_emomusic (запасная) | `emomusic-msd-musicnn-2.onnx` | classification-heads/emomusic/ (82 012 Б) | `embeddings [n,200]` → `activations [n,2]` регрессия | valence, arousal (1…9) | 41 775 Б |

Итого ONNX в APK: **14.42 МБ** (+ `manifest.json` 32 КБ). Без сжатия было бы 28.7 МБ.

Внимание:
- **Порядок классов у бинарных голов разный** (у sad/relaxed/party положительный класс второй) —
  брать индекс только по имени из `manifest.json`, никогда не хардкодить `[0]`.
- **Arousal/valence для Discogs-EffNet у Essentia не опубликованы** (DEAM/emoMusic/MuSe есть
  только для MusiCNN и VGGish). Поэтому добавлен второй, маленький бэкбон MusiCNN (1.6 МБ);
  у него тот же мел-фронтенд, отличаются только размер патча (187) и шаг (93), т. е. один
  расчёт мел-спектрограммы кормит оба бэкбона. DEAM выбран основным (1802 трека против 744
  у emoMusic); метрики: DEAM — Pearson arousal 0.773 / valence 0.738; emoMusic — 0.821 / 0.736.
- Имена тензоров в ONNX **отличаются от JSON-метаданных Essentia** (там указаны TF-имена
  `serving_default_melspectrogram`, `PartitionedCall:1`, `model/Placeholder`, `model/Softmax`).
  Верные — из самих .onnx, они и записаны в `manifest.json`. В ONNX-бэкбоне нет оси канала:
  вход `[n,128,96]`, а не `[n,1,128,96]`.
- Все .onnx опубликованы самой MTG; конвертация tf2onnx из `.pb` **не понадобилась**
  (головы для effnet лежат и в .pb, и в .onnx). Исправление метаданных 2025-10-28
  (1200 → 1280 во входе голов) касалось только JSON; реальный вход .onnx — 1280.

## Препроцессинг (точно как Essentia `TensorflowInputMusiCNN`)

Сверено с исходниками Essentia (`src/algorithms/spectral/tensorflowinputmusicnn.cpp`,
`melbands.cpp`, `triangularbands.cpp`, `windowing.cpp`, `machinelearning/tensorflowpredicteffnetdiscogs.*`)
и численно с `essentia` 2.1b6 из pip: эталон на NumPy (`tool/ml/bench_models.py::log_mel`)
совпадает с Essentia до max |Δ| = 5.7e-5 (значения 0.28…5.7) на 10 с сигнала.

1. Аудио → моно (среднее каналов) → **16 000 Гц**.
2. Кадры: **512** отсчётов, шаг **256** (FrameCutter по умолчанию): первый кадр центрирован
   на отсчёте 0 (слева 256 нулей), кадр k покрывает [256k − 256, 256k + 256), кадры идут
   пока начало < n, хвост добивается нулями. `n_frames = ceil((n + 256) / 256)`;
   для 10 с (160 000 отсчётов) — 626 кадров.
3. Окно Ханна, симметричное, **без нормализации**: `w[i] = 0.5 − 0.5·cos(2πi/511)`.
   (Essentia делает zero-phase поворот, на модуль спектра он не влияет.)
4. FFT 512, модуль `|X[k]|`, 257 бинов, без деления на N.
5. 96 мел-полос, 0…8000 Гц, шкала **Slaney** (линейно 3/200 мел/Гц до 1 кГц, выше
   `15 + ln(f/1000)/(ln 6.4/27)`), 98 граничных частот равномерно по мел; треугольники
   строятся в Гц (weighting=linear), бин j (частота j·31.25 Гц) входит при
   `ceil(f_i/31.25) ≤ j ≤ floor(f_{i+2}/31.25)`; нормировка **unit_tri** — делить на
   `(f_{i+2} − f_i)/2` (как `librosa.filters.mel(sr=16000, n_fft=512, n_mels=96, htk=False, norm='slaney')`).
6. Энергия полосы — по **спектру мощности**: `band_i = Σ_k w_ik · |X[k]|²` (type=power).
7. Компрессия: **`log10(1 + 10000 · band)`** (UnaryOperator shift=1, scale=10000, затем log10).
   Никакой нормализации среднего/дисперсии после.
8. Тензор `[патч, кадр(время), полоса]`, float32.
9. Патчи: **EffNet — 128 кадров, шаг 62** (≈1.008 Гц, `patchHopSize` по умолчанию);
   **MusiCNN — 187 кадров, шаг 93**. Последний неполный патч отбрасывается
   (`lastPatchMode=discard`), т. е. `n_patches = 1 + floor((n_frames − P)/H)`;
   10 с → 9 патчей EffNet, 5 патчей MusiCNN. Фрагмент короче патча (< 2.05 с для EffNet,
   < 3 с для MusiCNN) придётся добивать (repeat или нули).
10. Эмбеддинг фрагмента = **среднее** `embeddings` по патчам (1280-d / 200-d); головы
    применяются к усреднённому вектору (`[1,1280]`/`[1,200]`). Это совпадает с типичным
    использованием в Essentia (усреднение предсказаний голов по патчам даёт близкий, но не
    идентичный результат).

## Сжатие

Хранение весов в **fp16 + Cast→fp32** (`tool/ml/prepare_models.py`): ONNX Runtime сворачивает
Cast при загрузке сессии, вычисления и I/O остаются fp32, fp16-ядра на телефоне не нужны.
Расхождение с оригиналом (случайный вход): effnet embeddings max |Δ| 0.0015,
activations 0.016; musicnn embeddings 0.010; головы ≤ 2e-4.

Отвергнутые варианты (замеры на этом хосте, 9 патчей случайного входа):

| вариант effnet | размер | max |Δ| embeddings | косинус с fp32 |
|---|---|---|---|
| int8 dynamic (все ops, вкл. Conv) | 4.69 МБ | 1.04 | **0.52** — непригодно |
| int8 dynamic (только MatMul/Gemm) | 16.5 МБ | 0 | 1.0 — экономии нет |
| fp16 полный (onnxconverter-common, keep_io_types) | 9.03 МБ | 0.0017 | 0.99996 — но fp16-вычисления |
| **fp16 веса + Cast (выбрано)** | 9.05 МБ | 0.0015 | ≈1.0 |

Для MusiCNN полный int8 даёт 0.84 МБ, но max |Δ| эмбеддинга 0.91; полный fp16 вообще не
грузится (ошибка типов). Статическая int8-квантизация с калибровкой на реальной музыке может
дать ~5 МБ для EffNet, но требует датасета и проверки точности — не делалось.

## Задержка (ONNX Runtime 1.31.1, CPU, хост x86-64, 4 ядра)

Фрагмент 10 с, медиана 50 прогонов, модели из APK:

| шаг | 1 поток | 4 потока |
|---|---|---|
| лог-мел (NumPy, 626×96) | ~8–20 мс | — |
| EffNet, 9 патчей одним батчем | 35 мс (≈4.5 мс/патч) | 11 мс |
| MusiCNN, 5 патчей | 205 мс | 58 мс |
| 12 голов | 0.45 мс | 0.85 мс |
| **итого** | **≈250 мс** | **≈80 мс** |
| создание всех 14 сессий | ≈90–140 мс | ≈230–420 мс |

Хост шумный (разброс между запусками до ×2). На телефоне (ARM64, big.LITTLE, тепловой
троттлинг) ожидать в 3–10 раз медленнее; MusiCNN — самый дорогой шаг, хотя нужен только
для arousal/valence. Для фонового анализа разумно 1–2 потока и батч по всем патчам трека.

## Воспроизведение

```
tool/fetch_models.sh           # скачать, проверить sha256, сжать, написать manifest.json
tool/fetch_models.sh --bench   # + замер задержки и пример выходов голов
```

Сырые файлы кэшируются в `~/.cache/oxwald-models` (`MODELS_CACHE`), venv —
`/opt/sdk/mlvenv` (`ML_VENV`; создаётся с onnx 1.23.2 + onnxruntime 1.31.1, если его нет).
`manifest.json` содержит для каждого файла: версию, URL и sha256 источника, sha256 и размер
файла в APK, имена/формы тензоров, размер и шаг патча, тип выхода (softmax / multilabel_sigmoid /
regression), метки классов (включая 400 стилей Discogs и 50 тегов MSD для activations бэкбонов)
и расхождение после сжатия.
