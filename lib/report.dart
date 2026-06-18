import 'dart:async';
import 'dart:isolate';
import 'repository.dart';


// ──────────────────────────────────────────────
// Report Isolate — message types
// ──────────────────────────────────────────────

class ReportRequest {
  /// Serialized list of students as plain maps (no Student objects across
  /// isolate boundaries unless they're simple value objects — here we pass
  /// raw maps to avoid issues with non-sendable types).
  final List<Map<String, dynamic>> students;
  final SendPort replyTo;
  ReportRequest(this.students, this.replyTo);
}

// ──────────────────────────────────────────────
// Report Isolate entry (top-level, required)
// ──────────────────────────────────────────────

void reportIsolateEntry(ReportRequest request) {
  final students = request.students;

  if (students.isEmpty) {
    request.replyTo.send('⚠  Нет данных для отчёта.\n');
    return;
  }

  // Group by carStatus
  final Map<String, List<Map<String, dynamic>>> byCar = {};
  for (final s in students) {
    final key = s['carStatus'] as String;
    byCar.putIfAbsent(key, () => []).add(s);
  }

  // Group by instructorCategory
  final Map<String, List<Map<String, dynamic>>> byInstructor = {};
  for (final s in students) {
    final key = s['instructorCategory'] as String;
    byInstructor.putIfAbsent(key, () => []).add(s);
  }

  // Group by theoreticalGroup
  final Map<String, List<Map<String, dynamic>>> byGroup = {};
  for (final s in students) {
    final key = s['theoreticalGroup'] as String;
    byGroup.putIfAbsent(key, () => []).add(s);
  }

  final buf = StringBuffer();
  buf.writeln('═' * 60);
  buf.writeln('            📊  АНАЛИТИЧЕСКИЙ ОТЧЁТ АВТОШКОЛЫ');
  buf.writeln('═' * 60);

  // ── By car ───────────────────────────────
  buf.writeln('\n🚗  Группировка по типу автомобиля:');
  buf.writeln('─' * 60);
  for (final entry in byCar.entries) {
    final list = entry.value;
    final avgHours =
        list.fold<int>(0, (s, e) => s + (e['drivingHours'] as int)) /
            list.length;
    final passCount = list.where((e) => e['hasPassedExam'] as bool).length;
    final passRate = (passCount / list.length * 100).toStringAsFixed(1);

    buf.writeln('  ${entry.key.padRight(12)} │ '
        'Курсантов: ${list.length.toString().padLeft(3)} │ '
        'Ср. часов: ${avgHours.toStringAsFixed(1).padLeft(5)} │ '
        'Сдали: $passCount ($passRate%)');
  }

  // ── By instructor ─────────────────────────
  buf.writeln('\n👨‍🏫  Группировка по категории инструктора:');
  buf.writeln('─' * 60);
  for (final entry in byInstructor.entries) {
    final list = entry.value;
    final avgHours =
        list.fold<int>(0, (s, e) => s + (e['drivingHours'] as int)) /
            list.length;
    final passCount = list.where((e) => e['hasPassedExam'] as bool).length;
    final passRate = (passCount / list.length * 100).toStringAsFixed(1);

    buf.writeln('  ${entry.key.padRight(12)} │ '
        'Курсантов: ${list.length.toString().padLeft(3)} │ '
        'Ср. часов: ${avgHours.toStringAsFixed(1).padLeft(5)} │ '
        'Сдали: $passCount ($passRate%)');
  }

  // ── By theoretical group ──────────────────
  buf.writeln('\n📚  Группировка по теоретической группе:');
  buf.writeln('─' * 60);
  for (final entry in byGroup.entries) {
    final list = entry.value;
    final avgHours =
        list.fold<int>(0, (s, e) => s + (e['drivingHours'] as int)) /
            list.length;
    final passCount = list.where((e) => e['hasPassedExam'] as bool).length;
    buf.writeln('  ${entry.key.padRight(20)} │ '
        'Курсантов: ${list.length.toString().padLeft(3)} │ '
        'Ср. часов: ${avgHours.toStringAsFixed(1).padLeft(5)} │ '
        'Сдали: $passCount');
  }

  // ── Overall ───────────────────────────────
  final totalHours =
      students.fold<int>(0, (s, e) => s + (e['drivingHours'] as int));
  final totalPassed =
      students.where((e) => e['hasPassedExam'] as bool).length;
  final overallPassRate =
      (totalPassed / students.length * 100).toStringAsFixed(1);
  final avgHoursTotal = (totalHours / students.length).toStringAsFixed(1);

  buf.writeln('\n📈  Общая сводка:');
  buf.writeln('─' * 60);
  buf.writeln('  Всего курсантов : ${students.length}');
  buf.writeln('  Среднее ч. вожд.: $avgHoursTotal ч.');
  buf.writeln('  Сдали экзамен   : $totalPassed ($overallPassRate%)');
  buf.writeln('═' * 60);

  request.replyTo.send(buf.toString());
}

// ──────────────────────────────────────────────
// ReportService — launches the report isolate
// ──────────────────────────────────────────────

class ReportService {
  final StudentService studentService;

  ReportService(this.studentService);

  /// Launches a report isolate and returns a Future with the result.
  /// The caller can await or ignore — main menu is NOT blocked.
  Future<String> generateReport() async {
    final students = studentService.repository.getAll();

    // Convert to plain maps (safe to pass across isolate boundaries)
    final rawStudents = students
        .map((s) => {
              'id': s.id,
              'fullName': s.fullName,
              'theoreticalGroup': s.theoreticalGroup,
              'drivingHours': s.drivingHours,
              'hasPassedExam': s.hasPassedExam,
              'instructorCategory': s.instructorCategory.name,
              'carStatus': s.carStatus.name,
              'medicalCertificateNumber': s.medicalCertificateNumber,
            })
        .toList();

    final completer = Completer<String>();
    final receivePort = ReceivePort();

    receivePort.listen((msg) {
      if (!completer.isCompleted) {
        completer.complete(msg as String);
        receivePort.close();
      }
    });

    await Isolate.spawn(
      reportIsolateEntry,
      ReportRequest(rawStudents, receivePort.sendPort),
    );

    return completer.future;
  }
}
