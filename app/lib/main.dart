import 'package:flutter/material.dart';

import 'app/kaiwe_app.dart';
import 'app/kaiwe_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final services = await KaiweServices.load();
  runApp(KaiweApp(services: services));
}
