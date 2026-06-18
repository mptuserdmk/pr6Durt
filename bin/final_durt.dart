import 'dart:io';
import 'package:final_durt/models.dart';
import 'package:final_durt/repository.dart';
import 'package:final_durt/storage.dart';
import 'package:final_durt/logger.dart';
import 'package:final_durt/report.dart';
import 'package:final_durt/menu.dart';

// ──────────────────────────────────────────────
// Default data file paths (next to the executable)
// ──────────────────────────────────────────────

const _dataFile = 'data.bin';
const _logFile = 'logs.txt';

// ──────────────────────────────────────────────
// Seed data (5 test students for first-run)
// ──────────────────────────────────────────────

List<Student> _buildSeedStudents(int startId) => [
      Student(
        id: startId,
        fullName: 'Иванов Иван Иванович',
        theoreticalGroup: 'А-101',
        drivingHours: 18,
        hasPassedExam: true,
        instructorCategory: InstructorCategory.MANUAL,
        carStatus: CarStatus.SEDAN,
        medicalCertificateNumber: 'МС-2024-001',
      ),
      Student(
        id: startId + 1,
        fullName: 'Петрова Мария Сергеевна',
        theoreticalGroup: 'Б-202',
        drivingHours: 12,
        hasPassedExam: false,
        instructorCategory: InstructorCategory.AUTOMATIC,
        carStatus: CarStatus.HATCHBACK,
        medicalCertificateNumber: null,
      ),
      Student(
        id: startId + 2,
        fullName: 'Сидоров Алексей Петрович',
        theoreticalGroup: 'А-101',
        drivingHours: 24,
        hasPassedExam: true,
        instructorCategory: InstructorCategory.MANUAL,
        carStatus: CarStatus.SUV,
        medicalCertificateNumber: 'МС-2024-007',
      ),
      Student(
        id: startId + 3,
        fullName: 'Козлова Елена Дмитриевна',
        theoreticalGroup: 'В-303',
        drivingHours: 8,
        hasPassedExam: false,
        instructorCategory: InstructorCategory.MOTO,
        carStatus: CarStatus.SEDAN,
        medicalCertificateNumber: 'МС-2024-015',
      ),
      Student(
        id: startId + 4,
        fullName: 'Новиков Дмитрий Андреевич',
        theoreticalGroup: 'Б-202',
        drivingHours: 20,
        hasPassedExam: true,
        instructorCategory: InstructorCategory.AUTOMATIC,
        carStatus: CarStatus.HATCHBACK,
        medicalCertificateNumber: null,
      ),
    ];

// ──────────────────────────────────────────────
// main
// ──────────────────────────────────────────────

Future<void> main() async {
  // ── Logger setup ──────────────────────────
  final logger = LoggerService(_logFile);
  await logger.init();

  // ── Storage & Repository setup ─────────────
  final storageService = StudentBinaryStorage(_dataFile);
  final repo = Repository<Student>();
  bool isNewFile = false;

  try {
    final students = await storageService.load();
    for (final s in students) {
      repo.addWithId(s);
    }
    logger.log(LogAction.START,
        'Приложение запущено. Загружено ${students.length} курсантов из "$_dataFile".');
  } on StorageException {
    // File not found — create it fresh
    isNewFile = true;
    try {
      await storageService.save([]);
      logger.log(LogAction.START,
          'Файл data.bin не найден, создан новый.');
      stdout.writeln(
          '\x1B[33m[!] Файл data.bin не найден — создан новый.\x1B[0m');
    } catch (saveErr) {
      stderr.writeln('[FATAL] Не удалось создать data.bin: $saveErr');
      exit(1);
    }
    // Ignore the original storage exception — we recovered
  }

  // ── Service ────────────────────────────────
  final service = StudentService(repo);

  // ── First-run seed ─────────────────────────
  if (isNewFile && repo.count == 0) {
    final seedStudents = _buildSeedStudents(repo.peekNextId());
    for (final s in seedStudents) {
      repo.addWithId(s);
    }
    await storageService.save(repo.getAll());
    logger.log(LogAction.ADD,
        'Добавлены 5 тестовых курсантов при первом запуске.');
    stdout.writeln(
        '\x1B[32m[i] Добавлены 5 тестовых курсантов.\x1B[0m');
  }

  // ── Report service ─────────────────────────
  final reportService = ReportService(service);

  // ── Menu ───────────────────────────────────
  final menu = Menu(
    service: service,
    storage: storageService,
    logger: logger,
    reportService: reportService,
  );

  await menu.run();
}
