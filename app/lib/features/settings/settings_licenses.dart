import 'package:flutter/foundation.dart';

/// Licenses of bundled third-party assets that are not Dart packages (shown by `showLicensePage`).
const List<LicenseEntry> oxwaldLicenseEntries = [
  LicenseEntryWithLineBreaks(
    ['Essentia', 'Essentia models'],
    'Essentia models © Music Technology Group, Universitat Pompeu Fabra. '
    'Original model catalog: https://essentia.upf.edu/models.html\n\n'
    'Models are licensed under Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International '
    '(CC BY-NC-SA 4.0): https://creativecommons.org/licenses/by-nc-sa/4.0/\n\n'
    'OxwaldPlayer converts the model weights to FP16 and casts them to FP32 for inference. '
    'These converted weights retain the same license.',
  ),
  LicenseEntryWithLineBreaks(
    ['Onest'],
    'Onest font © The Onest Project Authors.\n\n'
    'This Font Software is licensed under the SIL Open Font License, Version 1.1: https://openfontlicense.org',
  ),
  LicenseEntryWithLineBreaks(
    ['Unbounded'],
    'Unbounded font © The Unbounded Project Authors.\n\n'
    'This Font Software is licensed under the SIL Open Font License, Version 1.1: https://openfontlicense.org',
  ),
  LicenseEntryWithLineBreaks(
    ['JetBrains Mono'],
    'JetBrains Mono © JetBrains s.r.o.\n\n'
    'This Font Software is licensed under the SIL Open Font License, Version 1.1: https://openfontlicense.org',
  ),
  LicenseEntryWithLineBreaks(
    ['AndroidX Media3 FFmpeg audio renderer'],
    'AndroidX Media3 renderer and JNI © The Android Open Source Project, Apache License 2.0.\n\n'
    'The renderer uses FFmpeg shared libraries under the GNU Lesser General Public License v2.1 or later. '
    'Corresponding sources and build instructions: ffmpeg-media3-sources.tar.gz in the app release assets.',
  ),
  LicenseEntryWithLineBreaks(
    ['JAudiotagger'],
    'Version 3.0.1, GNU Lesser General Public License v2.1 or later: https://www.gnu.org/licenses/old-licenses/lgpl-2.1.html\n\n'
    'Source: https://bitbucket.org/ijabz/jaudiotagger',
  ),
  LicenseEntryWithLineBreaks(
    ['libmpv and FFmpeg'],
    'The Android audio build v1.1.8 uses LGPL libmpv 0.35.1 and FFmpeg 6.0 configured with LGPL v3.\n\n'
    'Build scripts and dependency versions: https://github.com/media-kit/libmpv-android-audio-build/tree/v1.1.8',
  ),
];

bool _registered = false;

/// Adds [oxwaldLicenseEntries] to the [LicenseRegistry] once.
void registerOxwaldLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() => Stream<LicenseEntry>.fromIterable(oxwaldLicenseEntries));
}
