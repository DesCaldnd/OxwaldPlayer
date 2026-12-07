import 'package:flutter/material.dart';

import 'bootstrap/app_bootstrap.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AppBootstrap(requireAccount: true));
}
