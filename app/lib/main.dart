import 'package:flutter/material.dart';

import 'src/app.dart';

void main() {
  // Required before the bundled dictionary asset can be read during boot.
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PalabraApp());
}
