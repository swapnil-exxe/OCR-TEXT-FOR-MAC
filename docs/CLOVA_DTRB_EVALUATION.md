# Clova `deep-text-recognition-benchmark` Evaluation for SniperHAT

**Reference repository**: `https://github.com/clovaai/deep-text-recognition-benchmark`  
**Decision**: **Do not integrate Clova DTRB into SniperHAT.** Keep **Apple Vision** as the built-in default OCR engine (with optional local **Tesseract** for additional languages).

---

## 1. Model & Architecture Assessment

Clova `deep-text-recognition-benchmark` (DTRB) is a 4-stage **single-word Scene Text Recognition (STR)** framework (`Transformation → FeatureExtraction → SequenceModeling → Prediction`). It is **not** a full-page or multi-line OCR pipeline: it has no text-region detector, no layout/reading-order analyzer, and no space/newline/table reconstruction.

- **Best candidate for screen text**: `TPS-ResNet-BiLSTM-Attn` (`TRBA`) with `--sensitive` (94 printable ASCII characters, `string.printable[:-6]`).
- **Standard (non-sensitive) variant**: 36 characters (`0-9`, `a-z` lowercase only) — unsuitable for mixed-case UI text, URLs, emails, or punctuation.

## 2. Input, Output, and Preprocessing Requirements

From `demo.py`, `dataset.py`, `model.py`, and `modules/prediction.py`:
- **Input**: Single-word grayscale (`input_channel=1`) crop resized to `32 × 100` (`imgH=32, imgW=100`, bicubic) and normalized to `[-1, 1]` via `(x - 0.5) / 0.5`.
- **Sequence limit**: `batch_max_length = 25` characters per word crop.
- **Output decoding**: Autoregressive `Attention` (`AttnLabelConverter`) terminating at `[s]` EOS token, with word confidence computed as `cumprod` of per-step `softmax` max probabilities.
- **Language scope**: English/ASCII only for pretrained weights.

## 3. License & Pretrained Weights Compliance

- **Code license**: Apache-2.0 (`Copyright (c) 2019-present NAVER Corp.`).
- **Pretrained weights**: Hosted externally (Google Drive, Dropbox, Baidu Netdisk) with no separate weight license file in the repository, and trained on **MJSynth (MJ)** and **SynthText (ST)** synthetic scene-text datasets (which carry academic/non-commercial dataset terms). Bundling or redistributing those weights in a desktop app creates unclear commercial/redistribution licensing.

## 4. Runtime, Conversion & Measured Performance

Measured on Apple Silicon (`arm64`) with PyTorch `2.15.0`:
- **Model parameters (`TRBA --sensitive`, 96 classes)**: `49,629,480` (~49.6M)
- **FP32 weight footprint**: `189.3 MB`
- **Model initialization time**: `315.6 ms`
- **Single-word CPU inference latency**: `85.5 ms` **per word**

### Deployment & Conversion Limitations
1. **Word-by-word bottleneck**: A 40-word screen selection requires ~40 separate word crops and ~3.4 seconds of sequential inference (`40 × 85.5 ms`), excluding text-detection and layout-reconstruction overhead.
2. **Core ML conversion friction**: `TPS_SpatialTransformerNetwork` relies on `F.grid_sample(..., align_corners=True)`, and `Attention` uses a 26-step autoregressive `LSTMCell` loop with `scatter_` and global `device` tensor allocations. `coremltools` is not present in the build environment, and running a Python/PyTorch subprocess per capture violates SniperHAT's low-latency native design.
3. **Domain mismatch**: Trained on curved/distorted natural scene text (billboards, street signs) rather than crisp `10–14pt` macOS UI typography, code, or tables.

## 5. Comparison vs. Apple Vision

| Criterion | Clova DTRB (`TRBA --sensitive`) | Apple Vision (`VNRecognizeTextRequest`) |
| --- | --- | --- |
| **Scope** | Single-word crop (`32×100`, ≤25 chars) | Full-region detection + recognition + layout |
| **Languages** | ASCII / English only | 18+ languages + automatic detection |
| **App Size Overhead** | ~189 MB (FP32) + runtime | 0 MB (built into macOS) |
| **Latency (40-word block)** | ~3.4 s (CPU, word-by-word) | Single-pass on Apple Silicon Neural Engine |
| **License Clarity** | Code Apache-2.0; external weights unclear | Native macOS system framework |

**Conclusion**: Integrating Clova DTRB would add ~189 MB of weights, significant conversion/licensing risk, and worse latency and layout accuracy than Apple Vision. SniperHAT therefore keeps **Apple Vision** as the default local OCR engine and **Tesseract** as the optional local multi-language engine.
