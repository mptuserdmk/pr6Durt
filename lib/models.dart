// ignore_for_file: constant_identifier_names
import 'dart:convert';
import 'dart:typed_data';

// ──────────────────────────────────────────────
// Enums
// ──────────────────────────────────────────────

enum InstructorCategory {
  MANUAL,
  AUTOMATIC,
  MOTO;

  static InstructorCategory fromIndex(int i) =>
      InstructorCategory.values[i % InstructorCategory.values.length];

  String get label => switch (this) {
        MANUAL => 'Механика (MANUAL)',
        AUTOMATIC => 'Автомат (AUTOMATIC)',
        MOTO => 'Мотоцикл (MOTO)',
      };
}

enum CarStatus {
  SEDAN,
  SUV,
  HATCHBACK;

  static CarStatus fromIndex(int i) =>
      CarStatus.values[i % CarStatus.values.length];

  String get label => switch (this) {
        SEDAN => 'Седан (SEDAN)',
        SUV => 'Внедорожник (SUV)',
        HATCHBACK => 'Хэтчбек (HATCHBACK)',
      };
}

// ──────────────────────────────────────────────
// Abstract base
// ──────────────────────────────────────────────

abstract class Identifiable {
  int getId();
}

// ──────────────────────────────────────────────
// Student entity
// ──────────────────────────────────────────────

class Student extends Identifiable {
  final int id;
  final String fullName;
  final String theoreticalGroup;
  final int drivingHours;
  final bool hasPassedExam;
  final InstructorCategory instructorCategory;
  final CarStatus carStatus;
  final String? medicalCertificateNumber;

  Student({
    required this.id,
    required this.fullName,
    required this.theoreticalGroup,
    required this.drivingHours,
    required this.hasPassedExam,
    required this.instructorCategory,
    required this.carStatus,
    this.medicalCertificateNumber,
  });

  @override
  int getId() => id;

  // ── Copy with ──────────────────────────────
  Student copyWith({
    int? id,
    String? fullName,
    String? theoreticalGroup,
    int? drivingHours,
    bool? hasPassedExam,
    InstructorCategory? instructorCategory,
    CarStatus? carStatus,
    Object? medicalCertificateNumber = _sentinel,
  }) {
    return Student(
      id: id ?? this.id,
      fullName: fullName ?? this.fullName,
      theoreticalGroup: theoreticalGroup ?? this.theoreticalGroup,
      drivingHours: drivingHours ?? this.drivingHours,
      hasPassedExam: hasPassedExam ?? this.hasPassedExam,
      instructorCategory: instructorCategory ?? this.instructorCategory,
      carStatus: carStatus ?? this.carStatus,
      medicalCertificateNumber: medicalCertificateNumber == _sentinel
          ? this.medicalCertificateNumber
          : medicalCertificateNumber as String?,
    );
  }

  static const _sentinel = Object();

  // ── Binary serialization ───────────────────
  /// Serializes to big-endian binary representation.
  /// Layout:
  ///   [4] id (int32 BE)
  ///   [4+N] fullName
  ///   [4+N] theoreticalGroup
  ///   [4] drivingHours (int32 BE)
  ///   [1] hasPassedExam (0x00/0x01)
  ///   [1] instructorCategory index
  ///   [1] carStatus index
  ///   [1] medicalCertificateNumber flag + optional [4+N] string
  Uint8List toBytes() {
    final fullNameBytes = utf8.encode(fullName);
    final groupBytes = utf8.encode(theoreticalGroup);
    final medBytes = medicalCertificateNumber != null
        ? utf8.encode(medicalCertificateNumber!)
        : null;

    // Calculate size
    int size = 4 + // id
        4 + fullNameBytes.length + // fullName
        4 + groupBytes.length + // theoreticalGroup
        4 + // drivingHours
        1 + // hasPassedExam
        1 + // instructorCategory
        1 + // carStatus
        1 + // medicalCertificateNumber flag
        (medBytes != null ? 4 + medBytes.length : 0);

    final buf = ByteData(size);
    int offset = 0;

    // id
    buf.setInt32(offset, id, Endian.big);
    offset += 4;

    // fullName
    buf.setInt32(offset, fullNameBytes.length, Endian.big);
    offset += 4;
    for (final b in fullNameBytes) {
      buf.setUint8(offset++, b);
    }

    // theoreticalGroup
    buf.setInt32(offset, groupBytes.length, Endian.big);
    offset += 4;
    for (final b in groupBytes) {
      buf.setUint8(offset++, b);
    }

    // drivingHours
    buf.setInt32(offset, drivingHours, Endian.big);
    offset += 4;

    // hasPassedExam
    buf.setUint8(offset++, hasPassedExam ? 0x01 : 0x00);

    // instructorCategory
    buf.setUint8(offset++, instructorCategory.index);

    // carStatus
    buf.setUint8(offset++, carStatus.index);

    // medicalCertificateNumber
    if (medBytes == null) {
      buf.setUint8(offset++, 0x00);
    } else {
      buf.setUint8(offset++, 0x01);
      buf.setInt32(offset, medBytes.length, Endian.big);
      offset += 4;
      for (final b in medBytes) {
        buf.setUint8(offset++, b);
      }
    }

    return buf.buffer.asUint8List();
  }

  /// Deserializes from big-endian binary at [offset], returns (Student, nextOffset).
  static (Student, int) fromBytes(ByteData buf, int offset) {
    // id
    final id = buf.getInt32(offset, Endian.big);
    offset += 4;

    // fullName
    final fnLen = buf.getInt32(offset, Endian.big);
    offset += 4;
    final fullName = utf8.decode(buf.buffer.asUint8List(offset, fnLen));
    offset += fnLen;

    // theoreticalGroup
    final grpLen = buf.getInt32(offset, Endian.big);
    offset += 4;
    final group = utf8.decode(buf.buffer.asUint8List(offset, grpLen));
    offset += grpLen;

    // drivingHours
    final hours = buf.getInt32(offset, Endian.big);
    offset += 4;

    // hasPassedExam
    final passed = buf.getUint8(offset++) == 0x01;

    // instructorCategory
    final catIdx = buf.getUint8(offset++);
    final category = InstructorCategory.fromIndex(catIdx);

    // carStatus
    final csIdx = buf.getUint8(offset++);
    final car = CarStatus.fromIndex(csIdx);

    // medicalCertificateNumber
    String? medNum;
    final flag = buf.getUint8(offset++);
    if (flag == 0x01) {
      final medLen = buf.getInt32(offset, Endian.big);
      offset += 4;
      medNum = utf8.decode(buf.buffer.asUint8List(offset, medLen));
      offset += medLen;
    }

    return (
      Student(
        id: id,
        fullName: fullName,
        theoreticalGroup: group,
        drivingHours: hours,
        hasPassedExam: passed,
        instructorCategory: category,
        carStatus: car,
        medicalCertificateNumber: medNum,
      ),
      offset,
    );
  }

  @override
  String toString() {
    return 'Student(id=$id, fullName="$fullName", group="$theoreticalGroup", '
        'hours=$drivingHours, passed=$hasPassedExam, '
        'instructor=${instructorCategory.name}, car=${carStatus.name}, '
        'med=${medicalCertificateNumber ?? "—"})';
  }
}

// ──────────────────────────────────────────────
// Custom exceptions
// ──────────────────────────────────────────────

class ValidationException implements Exception {
  final String message;
  ValidationException(this.message);
  @override
  String toString() => 'ValidationException: $message';
}

class NotFoundException implements Exception {
  final String message;
  NotFoundException(this.message);
  @override
  String toString() => 'NotFoundException: $message';
}

class StorageException implements Exception {
  final String message;
  final Object? cause;
  StorageException(this.message, [this.cause]);
  @override
  String toString() =>
      'StorageException: $message${cause != null ? " (cause: $cause)" : ""}';
}

class LogFileException implements Exception {
  final String message;
  LogFileException(this.message);
  @override
  String toString() => 'LogFileException: $message';
}
