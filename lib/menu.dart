import 'dart:io';
import 'models.dart';
import 'repository.dart';
import 'storage.dart';
import 'logger.dart';
import 'report.dart';

// ──────────────────────────────────────────────
// ANSI colour helpers
// ──────────────────────────────────────────────

const _reset = '\x1B[0m';
const _bold = '\x1B[1m';
const _cyan = '\x1B[36m';
const _green = '\x1B[32m';
const _yellow = '\x1B[33m';
const _red = '\x1B[31m';
const _magenta = '\x1B[35m';
const _dim = '\x1B[2m';

String _c(String text, String code) => '$code$text$_reset';

// ──────────────────────────────────────────────
// Menu
// ──────────────────────────────────────────────

class Menu {
  final StudentService service;
  final StudentBinaryStorage storage;
  final LoggerService logger;
  final ReportService reportService;

  Menu({
    required this.service,
    required this.storage,
    required this.logger,
    required this.reportService,
  });

  // ── Entry point ───────────────────────────
  Future<void> run() async {
    while (true) {
      _printHeader();
      _printStatusBar();
      _printMenuOptions();

      final choice = _prompt(_c('Ваш выбор', _bold));

      switch (choice.trim()) {
        case '1':
          await _addStudent();
        case '2':
          await _deleteStudent();
        case '3':
          await _editStudent();
        case '4':
          await _searchStudents();
        case '5':
          await _listStudents();
        case '6':
          _showStats();
        case '7':
          await _showLogs();
        case '8':
          await _generateReport();
        case '0':
          await _exit();
          return;
        default:
          _printError('Неверный выбор. Попробуйте снова.');
      }

      stdout.write('\n${_c("Нажмите Enter для продолжения...", _dim)}');
      stdin.readLineSync();
    }
  }

  // ─────────────────────────────────────────
  // 1. Add student
  // ─────────────────────────────────────────
  Future<void> _addStudent() async {
    _printSection('➕  Добавление курсанта');
    try {
      final nextId = service.repository.peekNextId();

      final fullName = _promptRequired('ФИО курсанта');
      final group = _promptRequired('Теоретическая группа');
      final hours = _promptInt('Часы вождения', min: 0);
      final passed = _promptBool('Сдал внутренний экзамен? (y/n)');
      final instrCat = _promptEnum(
        'Категория инструктора',
        InstructorCategory.values,
        (e) => '${e.index}: ${e.label}',
      );
      final carSt = _promptEnum(
        'Тип автомобиля',
        CarStatus.values,
        (e) => '${e.index}: ${e.label}',
      );
      final medNum = _promptNullable('Номер мед. справки (Enter = нет)');

      final student = Student(
        id: nextId,
        fullName: fullName,
        theoreticalGroup: group,
        drivingHours: hours,
        hasPassedExam: passed,
        instructorCategory: instrCat,
        carStatus: carSt,
        medicalCertificateNumber: medNum,
      );

      service.addStudent(student);
      await storage.save(service.repository.getAll());
      logger.log(LogAction.ADD, 'Добавлен курсант: "$fullName" (ID=$nextId)');

      _printSuccess('Курсант добавлен с ID=$nextId');
    } on ValidationException catch (e) {
      logger.log(LogAction.ERROR, e.message);
      _printError(e.message);
    }
  }

  // ─────────────────────────────────────────
  // 2. Delete student
  // ─────────────────────────────────────────
  Future<void> _deleteStudent() async {
    _printSection('🗑  Удаление курсанта');
    try {
      final id = _promptInt('Введите ID курсанта для удаления');
      // Preview
      final s = service.getById(id);
      stdout.writeln(_c('  Будет удалён: ${_studentOneLine(s)}', _yellow));
      final confirm = _promptBool('Подтвердить удаление? (y/n)');
      if (!confirm) {
        stdout.writeln(_c('  Отменено.', _dim));
        return;
      }

      service.removeStudent(id);
      await storage.save(service.repository.getAll());
      logger.log(LogAction.DELETE,
          'Удалён курсант: "${s.fullName}" (ID=$id)');

      _printSuccess('Курсант ID=$id удалён.');
    } on NotFoundException catch (e) {
      logger.log(LogAction.ERROR, e.message);
      _printError(e.message);
    }
  }

  // ─────────────────────────────────────────
  // 3. Edit student
  // ─────────────────────────────────────────
  Future<void> _editStudent() async {
    _printSection('✏️  Редактирование курсанта');
    try {
      final id = _promptInt('Введите ID курсанта для редактирования');
      final existing = service.getById(id);
      _printStudentCard(existing);
      stdout.writeln(
          _c('  (Enter = оставить текущее значение)', _dim));

      final fullName = _promptWithDefault('ФИО', existing.fullName);
      final group = _promptWithDefault('Группа', existing.theoreticalGroup);
      final hours = _promptIntWithDefault(
          'Часы вождения', existing.drivingHours);
      final passed =
          _promptBoolWithDefault('Сдал экзамен? (y/n)', existing.hasPassedExam);
      final instrCat = _promptEnumWithDefault(
        'Категория инструктора',
        InstructorCategory.values,
        existing.instructorCategory,
        (e) => '${e.index}: ${e.label}',
      );
      final carSt = _promptEnumWithDefault(
        'Тип автомобиля',
        CarStatus.values,
        existing.carStatus,
        (e) => '${e.index}: ${e.label}',
      );
      final medNum = _promptNullableWithDefault(
          'Номер мед. справки (Enter = без изменений, "-" = очистить)',
          existing.medicalCertificateNumber);

      final updated = existing.copyWith(
        fullName: fullName,
        theoreticalGroup: group,
        drivingHours: hours,
        hasPassedExam: passed,
        instructorCategory: instrCat,
        carStatus: carSt,
        medicalCertificateNumber: medNum,
      );

      service.updateStudent(id, updated);
      await storage.save(service.repository.getAll());
      logger.log(LogAction.EDIT, 'Обновлён курсант: ID=$id');

      _printSuccess('Курсант ID=$id обновлён.');
    } on ValidationException catch (e) {
      logger.log(LogAction.ERROR, e.message);
      _printError(e.message);
    } on NotFoundException catch (e) {
      logger.log(LogAction.ERROR, e.message);
      _printError(e.message);
    }
  }

  // ─────────────────────────────────────────
  // 4. Search
  // ─────────────────────────────────────────
  Future<void> _searchStudents() async {
    _printSection('🔍  Поиск курсантов');
    final query = _promptRequired('Введите ФИО или название группы');
    final results = service.search(query);
    logger.log(LogAction.SEARCH,
        'Поиск по "$query": найдено ${results.length} записей.');

    if (results.isEmpty) {
      stdout.writeln(_c('  Ничего не найдено.', _yellow));
    } else {
      _printTable(results);
    }
  }

  // ─────────────────────────────────────────
  // 5. List all
  // ─────────────────────────────────────────
  Future<void> _listStudents() async {
    _printSection('📋  Список курсантов');
    stdout.writeln('  Сортировка: ${_c("1", _cyan)} — по ID  '
        '${_c("2", _cyan)} — по ФИО');
    final sortInput = _prompt('Выбор сортировки [1]');
    final sortBy = sortInput.trim() == '2' ? 'name' : 'id';
    final all = service.getAllSorted(sortBy);
    logger.log(LogAction.LIST,
        'Вывод всех курсантов (${all.length} шт.), сортировка: $sortBy');

    if (all.isEmpty) {
      stdout.writeln(_c('  Список пуст.', _yellow));
    } else {
      _printTable(all);
    }
  }

  // ─────────────────────────────────────────
  // 6. Stats
  // ─────────────────────────────────────────
  void _showStats() {
    _printSection('📊  Статистика автошколы');
    final stats = service.getStats();
    logger.log(LogAction.STATS, 'Запрос статистики.');

    final count = stats['count'] as int;
    final avg = (stats['avgDrivingHours'] as double).toStringAsFixed(1);
    final rate = (stats['passRate'] as double).toStringAsFixed(1);
    final med = stats['withMedCert'] as int;

    stdout.writeln('  ${_col("Всего курсантов", 30)} : ${_c(count.toString(), _cyan)}');
    stdout.writeln('  ${_col("Средних ч. вождения", 30)} : ${_c(avg, _cyan)} ч.');
    stdout.writeln('  ${_col("Процент сдавших экзамен", 30)} : ${_c("$rate%", _green)}');
    stdout.writeln('  ${_col("Имеют мед. справку", 30)} : ${_c(med.toString(), _cyan)}');

    stdout.writeln('\n  ${_c("По инструкторам:", _bold)}');
    for (final entry in service.groupByInstructor().entries) {
      stdout.writeln('    ${_col(entry.key.label, 28)} : ${entry.value.length} чел.');
    }

    stdout.writeln('\n  ${_c("По типу автомобиля:", _bold)}');
    for (final entry in service.groupByCar().entries) {
      stdout.writeln('    ${_col(entry.key.label, 28)} : ${entry.value.length} чел.');
    }
  }

  // ─────────────────────────────────────────
  // 7. View logs
  // ─────────────────────────────────────────
  Future<void> _showLogs() async {
    _printSection('📜  Последние строки лога');
    final n = _promptInt('Сколько строк показать', min: 1, defaultVal: 20);
    logger.log(LogAction.VIEW_LOGS, 'Просмотр последних $n строк лога.');

    try {
      // Small delay to let the logger isolate flush the VIEW_LOGS entry
      await Future.delayed(const Duration(milliseconds: 100));
      final lines = await logger.getLastLines(n);
      if (lines.isEmpty) {
        stdout.writeln(_c('  Лог пуст.', _yellow));
      } else {
        for (final line in lines) {
          stdout.writeln('  ${_c(line, _dim)}');
        }
      }
    } on LogFileException catch (e) {
      _printError(e.message);
    }
  }

  // ─────────────────────────────────────────
  // 8. Async report
  // ─────────────────────────────────────────
  Future<void> _generateReport() async {
    _printSection('🧮  Асинхронный аналитический отчёт');
    logger.log(LogAction.REPORT, 'Запущен асинхронный отчёт (Isolate).');
    stdout.writeln(
        _c('  Isolate запущен, ожидание результата...', _yellow));

    // Launch but don't block the event loop longer than necessary.
    // We await here to display results; the isolate itself runs independently.
    final result = await reportService.generateReport();

    stdout.writeln();
    stdout.writeln(result);
    logger.log(LogAction.REPORT, 'Отчёт успешно сформирован.');
  }

  // ─────────────────────────────────────────
  // 0. Exit
  // ─────────────────────────────────────────
  Future<void> _exit() async {
    logger.log(LogAction.EXIT, 'Завершение работы приложения.');
    // Give the logger isolate a moment to flush
    await Future.delayed(const Duration(milliseconds: 300));
    logger.dispose();
    stdout.writeln(_c('\n  До свидания! 👋\n', _green));
  }

  // ──────────────────────────────────────────
  // UI helpers
  // ──────────────────────────────────────────

  void _printHeader() {
    stdout.writeln('\n${'═' * 62}');
    stdout.writeln(
        _c('${'  ' * 9}🚗  АВТОШКОЛА — УПРАВЛЕНИЕ 🚗', _cyan + _bold));
    stdout.writeln('═' * 62);
  }

  void _printMenuOptions() {
    final items = [
      ('1', 'Добавить курсанта'),
      ('2', 'Удалить курсанта'),
      ('3', 'Редактировать курсанта'),
      ('4', 'Поиск курсантов'),
      ('5', 'Показать всех курсантов'),
      ('6', 'Статистика автошколы'),
      ('7', 'Показать последние N строк логов'),
      ('8', 'Сгенерировать асинхронный отчёт'),
      ('0', 'Выход'),
    ];
    for (final (key, label) in items) {
      final k = key == '0' ? _c(' [$key] ', _red + _bold) : _c(' [$key] ', _cyan + _bold);
      stdout.writeln('  $k $label');
    }
    stdout.writeln('─' * 62);
  }

  void _printStatusBar() {
    final count = service.repository.count;
    final lastId = service.repository.lastAddedId;
    final lastStr = lastId != null ? '#$lastId' : '—';
    stdout.writeln(_c(
        '  📌 Курсантов: $count  |  Последний добавленный ID: $lastStr',
        _dim));
    stdout.writeln('─' * 62);
  }

  void _printSection(String title) {
    stdout.writeln('\n${'─' * 62}');
    stdout.writeln(_c('  $title', _bold + _magenta));
    stdout.writeln('─' * 62);
  }

  void _printSuccess(String msg) =>
      stdout.writeln(_c('\n  ✅  $msg', _green));

  void _printError(String msg) =>
      stdout.writeln(_c('\n  ❌  $msg', _red));

  void _printTable(List<Student> students) {
    const w = [5, 26, 14, 7, 7, 11, 12, 14];
    final headers = [
      'ID', 'ФИО', 'Группа', 'Часы', 'Сдал',
      'Инструктор', 'Авто', 'Мед. справка'
    ];

    stdout.writeln('  ${_c('─' * 98, _dim)}');
    // Header row
    final hRow = List.generate(
        headers.length, (i) => headers[i].padRight(w[i])).join(' │ ');
    stdout.writeln('  ${_c(hRow, _bold + _cyan)}');
    stdout.writeln('  ${_c('─' * 98, _dim)}');

    for (final s in students) {
      final cells = [
        s.id.toString().padRight(w[0]),
        _truncate(s.fullName, w[1] - 1).padRight(w[1]),
        _truncate(s.theoreticalGroup, w[2] - 1).padRight(w[2]),
        s.drivingHours.toString().padRight(w[3]),
        (s.hasPassedExam ? 'Да' : 'Нет').padRight(w[4]),
        s.instructorCategory.name.padRight(w[5]),
        s.carStatus.name.padRight(w[6]),
        _truncate(s.medicalCertificateNumber ?? '—', w[7] - 1).padRight(w[7]),
      ];
      final passColor = s.hasPassedExam ? _green : _red;
      final row = cells.join(' │ ');
      stdout.writeln('  $passColor$row$_reset');
    }
    stdout.writeln('  ${_c('─' * 98, _dim)}');
    stdout.writeln('  ${_c("Итого: ${students.length} запис(ей)", _dim)}');
  }

  void _printStudentCard(Student s) {
    stdout.writeln('\n  ${_c("── Текущие данные ──", _dim)}');
    stdout.writeln('  ФИО             : ${_c(s.fullName, _cyan)}');
    stdout.writeln('  Группа          : ${s.theoreticalGroup}');
    stdout.writeln('  Часы вождения   : ${s.drivingHours}');
    stdout.writeln('  Сдал экзамен    : ${s.hasPassedExam ? _c("Да", _green) : _c("Нет", _red)}');
    stdout.writeln('  Инструктор      : ${s.instructorCategory.label}');
    stdout.writeln('  Автомобиль      : ${s.carStatus.label}');
    stdout.writeln('  Мед. справка    : ${s.medicalCertificateNumber ?? _c("нет", _dim)}');
    stdout.writeln('  ${_c("─────────────────────", _dim)}');
  }

  String _studentOneLine(Student s) =>
      '[ID=${s.id}] ${s.fullName} (${s.theoreticalGroup})';

  String _truncate(String s, int max) =>
      s.length > max ? '${s.substring(0, max - 1)}…' : s;

  String _col(String s, int width) => s.padRight(width);

  // ──────────────────────────────────────────
  // Input helpers
  // ──────────────────────────────────────────

  String _prompt(String label) {
    stdout.write('  $label: ');
    return stdin.readLineSync() ?? '';
  }

  String _promptRequired(String label) {
    while (true) {
      final v = _prompt(label).trim();
      if (v.isNotEmpty) return v;
      stdout.writeln(_c('  Поле не может быть пустым.', _red));
    }
  }

  String _promptWithDefault(String label, String defaultVal) {
    final v = _prompt('$label [${_c(defaultVal, _dim)}]').trim();
    return v.isEmpty ? defaultVal : v;
  }

  int _promptInt(String label, {int? min, int? defaultVal}) {
    while (true) {
      final raw =
          _prompt('$label${defaultVal != null ? " [$defaultVal]" : ""}')
              .trim();
      if (raw.isEmpty && defaultVal != null) return defaultVal;
      final v = int.tryParse(raw);
      if (v == null) {
        stdout.writeln(_c('  Введите целое число.', _red));
        continue;
      }
      if (min != null && v < min) {
        stdout.writeln(_c('  Значение не может быть меньше $min.', _red));
        continue;
      }
      return v;
    }
  }

  int _promptIntWithDefault(String label, int defaultVal) {
    while (true) {
      final raw =
          _prompt('$label [${_c(defaultVal.toString(), _dim)}]').trim();
      if (raw.isEmpty) return defaultVal;
      final v = int.tryParse(raw);
      if (v == null || v < 0) {
        stdout.writeln(_c('  Введите целое неотрицательное число.', _red));
        continue;
      }
      return v;
    }
  }

  bool _promptBool(String label) {
    while (true) {
      final v = _prompt(label).trim().toLowerCase();
      if (v == 'y' || v == 'д') return true;
      if (v == 'n' || v == 'н') return false;
      stdout.writeln(_c('  Введите y или n.', _red));
    }
  }

  bool _promptBoolWithDefault(String label, bool defaultVal) {
    final defStr = defaultVal ? 'y' : 'n';
    while (true) {
      final v = _prompt('$label [${_c(defStr, _dim)}]').trim().toLowerCase();
      if (v.isEmpty) return defaultVal;
      if (v == 'y' || v == 'д') return true;
      if (v == 'n' || v == 'н') return false;
      stdout.writeln(_c('  Введите y или n.', _red));
    }
  }

  T _promptEnum<T extends Enum>(
      String label, List<T> values, String Function(T) display) {
    stdout.writeln('  ${_c(label, _bold)}:');
    for (final v in values) {
      stdout.writeln('    ${display(v)}');
    }
    while (true) {
      final raw = _prompt('Введите номер').trim();
      final idx = int.tryParse(raw);
      if (idx == null || idx < 0 || idx >= values.length) {
        stdout.writeln(_c('  Неверный номер. Введите от 0 до ${values.length - 1}.', _red));
        continue;
      }
      return values[idx];
    }
  }

  T _promptEnumWithDefault<T extends Enum>(
      String label,
      List<T> values,
      T defaultVal,
      String Function(T) display) {
    stdout.writeln('  ${_c(label, _bold)} [текущее: ${display(defaultVal)}]:');
    for (final v in values) {
      stdout.writeln('    ${display(v)}');
    }
    while (true) {
      final raw = _prompt('Введите номер (Enter = оставить)').trim();
      if (raw.isEmpty) return defaultVal;
      final idx = int.tryParse(raw);
      if (idx == null || idx < 0 || idx >= values.length) {
        stdout.writeln(_c('  Неверный номер.', _red));
        continue;
      }
      return values[idx];
    }
  }

  String? _promptNullable(String label) {
    final v = _prompt(label).trim();
    return v.isEmpty ? null : v;
  }

  String? _promptNullableWithDefault(String label, String? defaultVal) {
    final v = _prompt(label).trim();
    if (v.isEmpty) return defaultVal;
    if (v == '-') return null;
    return v;
  }
}
