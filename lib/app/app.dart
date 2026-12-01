import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../features/home/home_screen.dart';
import 'session_flow.dart';

class EyeManagerApp extends StatelessWidget {
  const EyeManagerApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Eye Manager',
    debugShowCheckedModeBanner: false,
    theme: buildAppTheme(),
    home: Builder(
      builder: (context) => HomeScreen(
        onStart: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => const SessionFlow())),
      ),
    ),
  );
}
