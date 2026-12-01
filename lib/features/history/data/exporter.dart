import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/models.dart';
import 'report_pdf.dart';
import 'session_csv.dart';

/// Escribe el archivo en la carpeta temporal y abre la hoja de compartir.
class ReportExporter {
  const ReportExporter();

  Future<void> sharePdf(SessionResult s) async {
    final bytes = await buildReportPdf(s);
    await _share('eye_manager_${s.code}.pdf', bytes, 'application/pdf');
  }

  Future<void> shareCsv(List<SessionResult> sessions) async {
    final d = DateTime.now();
    final stamp =
        '${d.year}${'${d.month}'.padLeft(2, '0')}${'${d.day}'.padLeft(2, '0')}';
    await _share(
      'eye_manager_sesiones_$stamp.csv',
      utf8.encode(sessionsToCsv(sessions)),
      'text/csv',
    );
  }

  Future<void> _share(String name, List<int> bytes, String mime) async {
    final dir = await getTemporaryDirectory();
    final file = File(p.join(dir.path, name));
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: mime)],
        subject: name,
      ),
    );
  }
}
