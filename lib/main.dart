import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_services.dart';
import 'screens/scan_screen.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const DecorLensApp());
}

class DecorLensApp extends StatefulWidget {
  const DecorLensApp({super.key});

  @override
  State<DecorLensApp> createState() => _DecorLensAppState();
}

class _DecorLensAppState extends State<DecorLensApp> {
  late Future<AppServices> _services = AppServices.start();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Decor Lens',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      home: FutureBuilder<AppServices>(
        future: _services,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        "The app couldn't start.",
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('${snapshot.error}', textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () =>
                            setState(() => _services = AppServices.start()),
                        child: const Text('Try again'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Scaffold(
              backgroundColor: kPineDeep,
              body: Center(child: CircularProgressIndicator(color: kCream)),
            );
          }
          return ScanScreen(services: snapshot.data!);
        },
      ),
    );
  }
}
