import 'package:eye_manager/design/design.dart';
import 'package:eye_manager/features/auth/domain/api_error.dart';
import 'package:eye_manager/features/history/data/session_repository.dart';
import 'package:eye_manager/features/history/presentation/history_screen.dart';
import 'package:eye_manager/features/sync/data/sync_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../history/history_screen_test.dart' show FakeExporter, at;
import 'sync_test.dart' show FakeUploader;

class Harness {
  final repo = MemorySessionRepository();
  final server = FakeUploader();
  late final sync = SyncService(
    repository: repo,
    uploader: server,
    userId: () async => 'u1',
  );
}

Future<Harness> _pump(
  WidgetTester tester, {
  bool withSync = true,
  Size size = const Size(384, 853),
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1.875;
  tester.view.physicalSize = size * 1.875;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final h = Harness();
  await h.repo.save(at('EM-A', 1), userId: 'u1');
  await h.repo.save(at('EM-B', 2), userId: 'u1');
  await h.repo.markSynced('EM-A');
  await h.repo.save(at('EM-C', 3));
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppTheme(),
      home: HistoryScreen(
        repository: h.repo,
        exporter: FakeExporter(),
        sync: withSync ? h.sync : null,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return h;
}

void main() {
  testWidgets('estado con icono y texto; reintentar envía', (tester) async {
    final h = await _pump(tester);
    expect(find.text('Enviado'), findsOneWidget);
    expect(find.byIcon(Icons.cloud_done_rounded), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsWidgets);
    expect(find.text('Solo en el teléfono'), findsOneWidget);
    expect(find.textContaining('Hay 1 sin enviar'), findsOneWidget);

    // Sin red: sigue pendiente y avisa.
    h.server.failWith = const ApiException(ApiErrorCode.network);
    await tester.tap(find.text('Reintentar envío'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No hay conexión'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);

    h.server.failWith = null;
    // Espera a que el aviso deje libre el pie.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reintentar envío'));
    await tester.pumpAndSettle();
    expect(find.text('Se envió 1 evaluación.'), findsOneWidget);
    expect(find.text('Enviado'), findsNWidgets(2));
    expect(find.text('Pendiente'), findsNothing);
    expect(find.text('Reintentar envío'), findsNothing);
    expect(h.server.received.keys, {'EM-B'});
  });

  testWidgets('sin cuenta: aviso y sin estado de envío', (tester) async {
    await _pump(tester, withSync: false);
    expect(find.textContaining('Sin cuenta'), findsOneWidget);
    expect(find.text('Pendiente'), findsNothing);
    expect(find.text('Enviado'), findsNothing);
    expect(find.text('Reintentar envío'), findsNothing);
  });

  for (final size in const [Size(320, 568), Size(384, 853)]) {
    for (final scale in const [1.0, 1.5]) {
      testWidgets('sin desbordes $size x$scale', (tester) async {
        await _pump(tester, size: size, scale: scale);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
