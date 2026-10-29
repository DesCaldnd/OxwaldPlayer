import 'package:flutter/foundation.dart';

/// Licenses of bundled third-party assets that are not Dart packages (shown by `showLicensePage`).
const List<LicenseEntry> oxwaldLicenseEntries = [
  LicenseEntryWithLineBreaks(
    ['Essentia', 'Essentia TensorFlow models'],
    'Essentia audio analysis library and pre-trained models © Music Technology Group, Universitat Pompeu Fabra.\n\n'
    'Models are licensed under Creative Commons Attribution-NonCommercial-ShareAlike 4.0 International '
    '(CC BY-NC-SA 4.0): https://creativecommons.org/licenses/by-nc-sa/4.0/\n\n'
    'You may share and adapt them for non-commercial purposes, giving appropriate credit and distributing '
    'derivatives under the same license.',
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
];

bool _registered = false;

/// Adds [oxwaldLicenseEntries] to the [LicenseRegistry] once.
void registerOxwaldLicenses() {
  if (_registered) return;
  _registered = true;
  LicenseRegistry.addLicense(() => Stream<LicenseEntry>.fromIterable(oxwaldLicenseEntries));
}
