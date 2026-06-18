import 'models.dart';

// ──────────────────────────────────────────────
// Generic Repository
// ──────────────────────────────────────────────

class Repository<T extends Identifiable> {
  final Map<int, T> _memoryCache = {};

  // ID counter — set externally after loading from storage
  int _nextId = 1;
  int? _lastAddedId;

  int get nextId => _nextId;
  int? get lastAddedId => _lastAddedId;

  /// Resets the cache and rebuilds from [items].
  void loadAll(List<T> items) {
    _memoryCache.clear();
    for (final item in items) {
      _memoryCache[item.getId()] = item;
    }
    if (items.isNotEmpty) {
      _nextId = items.map((e) => e.getId()).reduce((a, b) => a > b ? a : b) + 1;
    }
  }

  /// Adds [item] using its own ID (used during restore from storage).
  void addWithId(T item) {
    _memoryCache[item.getId()] = item;
    if (item.getId() >= _nextId) _nextId = item.getId() + 1;
  }

  /// Adds [item], overriding its ID with the next auto-increment ID.
  /// Returns the new ID that was assigned.
  int add(T item) {
    final id = _nextId++;
    // We need the item's getId to return `id`, but T is generic.
    // Caller is responsible for supplying item with correct id.
    _memoryCache[id] = item;
    _lastAddedId = id;
    return id;
  }

  bool remove(int id) {
    return _memoryCache.remove(id) != null;
  }

  bool update(int id, T item) {
    if (!_memoryCache.containsKey(id)) return false;
    _memoryCache[id] = item;
    return true;
  }

  T? getById(int id) => _memoryCache[id];

  List<T> getAll() => List.unmodifiable(_memoryCache.values.toList());

  int get count => _memoryCache.length;

  /// Returns next ID without incrementing.
  int peekNextId() => _nextId;
}

// ──────────────────────────────────────────────
// Student Service (business logic)
// ──────────────────────────────────────────────

class StudentService {
  final Repository<Student> repository;

  StudentService(this.repository);

  /// Validates and adds a student. Returns the assigned ID.
  int addStudent(Student student) {
    _validate(student);
    // Student comes in with id = repository.peekNextId() from the menu
    return repository.add(student);
  }

  /// Removes by ID; throws [NotFoundException] if missing.
  void removeStudent(int id) {
    if (!repository.remove(id)) {
      throw NotFoundException('Курсант с ID $id не найден.');
    }
  }

  /// Updates student; throws [NotFoundException] if missing.
  void updateStudent(int id, Student updated) {
    _validate(updated);
    if (!repository.update(id, updated)) {
      throw NotFoundException('Курсант с ID $id не найден.');
    }
  }

  /// Returns student by ID; throws [NotFoundException] if missing.
  Student getById(int id) {
    final s = repository.getById(id);
    if (s == null) throw NotFoundException('Курсант с ID $id не найден.');
    return s;
  }

  /// Returns all students sorted by [sortBy] ('id' or 'name').
  List<Student> getAllSorted(String sortBy) {
    final all = List<Student>.from(repository.getAll());
    if (sortBy == 'name') {
      all.sort((a, b) => a.fullName.compareTo(b.fullName));
    } else {
      all.sort((a, b) => a.id.compareTo(b.id));
    }
    return all;
  }

  /// Searches by fullName or theoreticalGroup (case-insensitive substring).
  List<Student> search(String query) {
    final q = query.toLowerCase();
    return repository
        .getAll()
        .where((s) =>
            s.fullName.toLowerCase().contains(q) ||
            s.theoreticalGroup.toLowerCase().contains(q))
        .toList();
  }

  /// Groups students by [InstructorCategory].
  Map<InstructorCategory, List<Student>> groupByInstructor() {
    final result = <InstructorCategory, List<Student>>{};
    for (final s in repository.getAll()) {
      result.putIfAbsent(s.instructorCategory, () => []).add(s);
    }
    return result;
  }

  /// Groups students by [CarStatus].
  Map<CarStatus, List<Student>> groupByCar() {
    final result = <CarStatus, List<Student>>{};
    for (final s in repository.getAll()) {
      result.putIfAbsent(s.carStatus, () => []).add(s);
    }
    return result;
  }

  /// Basic statistics: count, avg hours, pass rate.
  Map<String, dynamic> getStats() {
    final all = repository.getAll();
    if (all.isEmpty) {
      return {
        'count': 0,
        'avgDrivingHours': 0.0,
        'passRate': 0.0,
        'withMedCert': 0,
      };
    }
    final total = all.length;
    final totalHours = all.fold<int>(0, (sum, s) => sum + s.drivingHours);
    final passed = all.where((s) => s.hasPassedExam).length;
    final withMed =
        all.where((s) => s.medicalCertificateNumber != null).length;

    return {
      'count': total,
      'avgDrivingHours': totalHours / total,
      'passRate': (passed / total) * 100,
      'withMedCert': withMed,
    };
  }

  void _validate(Student s) {
    if (s.fullName.trim().isEmpty) {
      throw ValidationException('ФИО не может быть пустым.');
    }
    if (s.theoreticalGroup.trim().isEmpty) {
      throw ValidationException('Группа не может быть пустой.');
    }
    if (s.drivingHours < 0) {
      throw ValidationException(
          'Количество часов вождения не может быть отрицательным.');
    }
  }
}
