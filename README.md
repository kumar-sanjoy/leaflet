# Leaflet

Real-time leaf & tree species identification, entirely on-device.

Leaflet is a cross-platform Flutter app that runs the **LeafNet** ONNX model
(MobileNetV3-Large, 18 species) exported by the separate **LeafNet** training
repository. Point the camera at a leaf and the app classifies it several times
per second, smoothing results across frames and only announcing a species once
it is confident.

This repository is self-contained: the model and labels are copied into
`assets/` at export time, so there is no runtime or build-time dependency on the
training repository.

## Features

- **Live camera scanning** on Android, iOS and the web — frames are classified
  roughly every 700 ms with an exponential moving average over softmax scores.
- **Confidence gating**: below the threshold the result is shown as a guess and
  never "locked in"; above it, three consecutive confident frames are required
  before a match is announced (with haptic feedback).
- **Photo mode** for still images, and the fallback on desktop, where the
  `camera` plugin has no implementation.
- **On-device only**: no network calls, no uploads. The 16 MB fp32 graph is
  bundled as an asset.
- **Tunable**: confidence threshold, alternative matches and a manual frame
  rotation override (for devices whose sensor buffers arrive sideways).

## Layout

```
lib/
  main.dart                     app bootstrap
  src/
    app.dart                    startup / model warm-up gate
    core/                       model constants, species metadata, platform caps
    ml/                         ONNX session, sampling, softmax helpers
    state/                      scan session (camera + smoothing) and settings
    theme/                      dark forest palette
    ui/
      screens/scan_page.dart    live scanner
      screens/photo_page.dart   photo picker / desktop home
      widgets/                  scan overlay, result panel, confidence ring
      sheets/settings_sheet.dart
assets/
  models/LeafNet.onnx           16 MB fp32 graph (opset 18, 1x3x224x224)
  data/labels.json              index -> class name, copied from artifacts
tool/sync_artifacts.sh          pulls a fresh model/labels from the training repo
test/                           unit + widget tests (no platform channels)
```

## Model contract

| Item        | Value                                            |
| ----------- | ------------------------------------------------ |
| Input       | `input`, float32, `[1, 3, 224, 224]` (NCHW)      |
| Output      | `logits`, float32, `[1, 18]`                     |
| Preprocess  | centre crop 87.5% of the short side, resize 224, ImageNet mean/std |
| Classes     | 18 (BPLD split)                                  |

`ModelSpec` in `lib/src/core/model_spec.dart` holds these constants. The
training pipeline (`train_leafnet_mac.py` in the LeafNet repository) uses
`Resize(256) + CenterCrop(224)`, which is why the centre crop is
`224/256 = 0.875`.

### Refreshing the model

After retraining or re-exporting in the LeafNet repository, point the script at
its artifacts directory:

```bash
tool/sync_artifacts.sh /path/to/LeafNet/LeafNet_artifacts
```

If the training repo is checked out next to this one
(`../LeafNet/LeafNet_artifacts`), no argument is needed:

```bash
tool/sync_artifacts.sh
# or: LEAFNET_ARTIFACTS=/path/to/LeafNet_artifacts tool/sync_artifacts.sh
```

Or copy the files manually:

```bash
cp /path/to/LeafNet/LeafNet_artifacts/LeafNet_fp32.onnx assets/models/LeafNet.onnx
cp /path/to/LeafNet/LeafNet_artifacts/LeafNet_labels.json assets/data/labels.json
```

## Run it

```bash
flutter pub get
flutter run -d <device>       # android / ios / chrome / macos / windows / linux
```

### Release builds

**Android**

```bash
flutter build apk --release          # universal APK
flutter build appbundle --release    # Play Store upload
```

The APK is written to `build/app/outputs/flutter-apk/app-release.apk`. Release
builds are signed with `android/app/leaflet-release.jks`, whose credentials live
in `android/key.properties` — both are git-ignored. **Back them up**: without
that keystore you cannot ship updates to a published app. If `key.properties` is
missing, the build falls back to debug signing so CI or a fresh clone still
compiles.

## Platform setup (already applied in this project)

- **Android**: `CAMERA` permission and camera features are declared; release
  builds use `android/app/proguard-rules.pro` to keep ONNX Runtime classes.
  Gradle downloads the ONNX Runtime AAR on first build, and AGP installs the
  SDK platform, NDK 28.2 and CMake automatically if they are missing, so it
  needs network and a few GB of free disk on a fresh machine.
- **iOS**: deployment target is 16.0 (ONNX Runtime requirement) and
  `NSCameraUsageDescription` / `NSPhotoLibraryUsageDescription` are set.
  Flutter 3.44+ uses Swift Package Manager by default, which this plugin
  expects.
- **macOS**: deployment target is 14.0 and the sandbox has
  `files.user-selected.read-only` so the photo picker works. There is no macOS
  camera implementation in the `camera` plugin, so macOS runs photo mode.
- **Web**: `web/index.html` loads `onnxruntime-web` from jsDelivr before the
  Flutter bootstrap; without it the model cannot be created. The app fetches
  the graph from `assets/assets/models/LeafNet.onnx`, which is how Flutter
  serves bundled assets. Web camera streaming requires HTTPS or `localhost`.

## How the live scan works

1. `camera` streams frames (`yuv420` on Android, `bgra8888` on iOS, `rgba8888`
   on the web).
2. `preprocess.dart` samples the centre crop straight into a `1x3x224x224`
   float tensor — one source pixel per output pixel, no full-frame copy.
   Android portrait buffers are rotated 90° first.
3. `LeafClassifier` runs the ONNX session (`flutter_onnxruntime`, CPU).
4. Softmax scores are smoothed (`60% new + 40% previous`). The top class must
   stay above the threshold for three frames to become a match; the match is
   dropped once confidence falls 12 points below the threshold.

## Tests

```bash
flutter analyze
flutter test
```

Tests cover softmax/top-k maths, the NCHW sampler (including crop and rotation
mapping), image decoding, species metadata and the result panel states. They do
not touch the camera or ONNX Runtime, so they run on any machine.

## Credits

The model identifies the 18 subclasses of the **BPLD: Bangladeshi Plant Leave
Dataset** and was trained by the companion LeafNet repository.

- Dataset: <https://zenodo.org/records/18772107>
- DOI: [10.5281/zenodo.18772107](https://doi.org/10.5281/zenodo.18772107)
- Created by Tinny Biswas (Port City International University)
- Licence: [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)

If you use this app or model, please cite the dataset:

> Biswas, T. (2026). *BPLD: Bangladeshi Plant Leave Dataset* (Version 1.0)
> \[Data set\]. Zenodo. <https://doi.org/10.5281/zenodo.18772107>

```bibtex
@dataset{biswas_2026_bpld,
  author    = {Biswas, Tinny},
  title     = {BPLD: Bangladeshi Plant Leave Dataset},
  month     = feb,
  year      = 2026,
  publisher = {Zenodo},
  version   = {1.0},
  doi       = {10.5281/zenodo.18772107},
  url       = {https://doi.org/10.5281/zenodo.18772107}
}
```

## Limitations

- The model knows **18 species** from the BPLD split; anything else should fall
  below the threshold and be reported as low confidence.
- Settings are kept in memory (no persistence) by design for this demo.
- Desktop has no live camera; use a photo.
- `flutter_onnxruntime` requires iOS 16 / macOS 14, and downloads native
  binaries at build time for Linux and Windows.
