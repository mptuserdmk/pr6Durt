import 'dart:io';
import 'dart:typed_data';
import 'models.dart';

// ──────────────────────────────────────────────
// BinaryStorage<T>
// ──────────────────────────────────────────────

/// Generic binary storage that knows how to serialize/deserialize [T].
///
/// File layout:
///   [4 bytes big-endian int32 : count]
///   [record_1][record_2]...
abstract class BinaryStorage<T> {
  final String filePath;

  BinaryStorage(this.filePath);

  /// Serializes a single item to bytes.
  Uint8List itemToBytes(T item);

  /// Deserializes a single item from [data] starting at [offset].
  /// Returns (item, nextOffset).
  (T, int) itemFromBytes(ByteData data, int offset);

  /// Saves all [items] to [filePath].
  Future<void> save(List<T> items) async {
    try {
      final file = File(filePath);

      // Encode all records
      final chunks = items.map(itemToBytes).toList();
      final totalPayload = chunks.fold<int>(0, (s, c) => s + c.length);

      // 4-byte header (count) + all records
      final output = ByteData(4 + totalPayload);
      output.setInt32(0, items.length, Endian.big);

      int offset = 4;
      for (final chunk in chunks) {
        for (int i = 0; i < chunk.length; i++) {
          output.setUint8(offset + i, chunk[i]);
        }
        offset += chunk.length;
      }

      await file.writeAsBytes(output.buffer.asUint8List(), flush: true);
    } on FileSystemException catch (e) {
      throw StorageException('Ошибка записи файла "$filePath".', e);
    }
  }

  /// Loads all items from [filePath].
  Future<List<T>> load() async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        throw StorageException(
            'Файл "$filePath" не существует. Файл будет создан.');
      }

      final bytes = await file.readAsBytes();
      if (bytes.length < 4) {
        // Empty or corrupt file — return empty list
        return [];
      }

      final buf = ByteData.sublistView(bytes);
      final count = buf.getInt32(0, Endian.big);

      if (count == 0) return [];

      final items = <T>[];
      int offset = 4;
      for (int i = 0; i < count; i++) {
        final (item, nextOffset) = itemFromBytes(buf, offset);
        items.add(item);
        offset = nextOffset;
      }
      return items;
    } on StorageException {
      rethrow;
    } on FileSystemException catch (e) {
      throw StorageException('Ошибка чтения файла "$filePath".', e);
    }
  }
}

// ──────────────────────────────────────────────
// Concrete StudentBinaryStorage
// ──────────────────────────────────────────────

class StudentBinaryStorage extends BinaryStorage<Student> {
  StudentBinaryStorage(super.filePath);

  @override
  Uint8List itemToBytes(Student item) => item.toBytes();

  @override
  (Student, int) itemFromBytes(ByteData data, int offset) =>
      Student.fromBytes(data, offset);
}
