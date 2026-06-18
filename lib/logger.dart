// ignore_for_file: constant_identifier_names
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'models.dart';

// ──────────────────────────────────────────────
// Log Action constants
// ──────────────────────────────────────────────

enum LogAction {
  START,
  ADD,
  DELETE,
  EDIT,
  SEARCH,
  LIST,
  STATS,
  VIEW_LOGS,
  REPORT,
  EXIT,
  ERROR,
}

// ──────────────────────────────────────────────
// Internal message types for the logger Isolate
// ──────────────────────────────────────────────

class _LogMessage {
  final String line;
  _LogMessage(this.line);
}

class _StopMessage {
  const _StopMessage();
}

// ──────────────────────────────────────────────
// Logger Isolate entry point (top-level function required)
// ──────────────────────────────────────────────

void _loggerIsolateEntry(SendPort sendPort) {
  final receivePort = ReceivePort();
  sendPort.send(receivePort.sendPort);

  // filePath will be sent as first message
  String? filePath;

  receivePort.listen((message) async {
    if (message is String && filePath == null) {
      // First message: the log file path
      filePath = message;
      return;
    }

    if (message is _StopMessage) {
      receivePort.close();
      return;
    }

    if (message is _LogMessage && filePath != null) {
      try {
        final file = File(filePath!);
        final sink = file.openWrite(mode: FileMode.append);
        sink.writeln(message.line);
        await sink.flush();
        await sink.close();
      } catch (_) {
        // Silently ignore errors in the logger isolate
      }
    }
  });
}

// ──────────────────────────────────────────────
// LoggerService
// ──────────────────────────────────────────────

class LoggerService {
  final String filePath;

  SendPort? _isolateSendPort;
  Isolate? _isolate;
  bool _ready = false;

  LoggerService(this.filePath);

  /// Starts the background logger isolate.
  Future<void> init() async {
    final completer = Completer<SendPort>();
    final receivePort = ReceivePort();

    _isolate = await Isolate.spawn(_loggerIsolateEntry, receivePort.sendPort);

    receivePort.listen((msg) {
      if (!completer.isCompleted && msg is SendPort) {
        completer.complete(msg);
      }
    });

    _isolateSendPort = await completer.future;
    // Send the file path as initial config
    _isolateSendPort!.send(filePath);
    _ready = true;
  }

  /// Formats and sends a log line to the isolate (non-blocking).
  void log(LogAction action, String message) {
    if (!_ready) return;
    final now = DateTime.now();
    final ts = _formatTimestamp(now);
    final line = '[$ts] [${action.name}] $message';
    _isolateSendPort!.send(_LogMessage(line));
  }

  /// Reads the last [n] lines from the log file using RandomAccessFile.
  Future<List<String>> getLastLines(int n) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return [];

      final raf = await file.open(mode: FileMode.read);
      final length = await raf.length();
      if (length == 0) {
        await raf.close();
        return [];
      }

      const chunkSize = 4096;
      int remaining = length;
      final lineEnds = <int>[];
      final buffer = <int>[];

      // Read backwards in chunks until we've found n+1 newlines
      while (remaining > 0 && lineEnds.length < n + 1) {
        final readSize = remaining < chunkSize ? remaining : chunkSize;
        remaining -= readSize;
        await raf.setPosition(remaining);
        final chunk = await raf.read(readSize);
        // Prepend chunk to buffer
        buffer.insertAll(0, chunk);
        // Track newline positions in the full buffer so far
        lineEnds.clear();
        for (int i = buffer.length - 1; i >= 0; i--) {
          if (buffer[i] == 0x0A) {
            // '\n'
            lineEnds.add(i);
            if (lineEnds.length == n + 1) break;
          }
        }
      }

      await raf.close();

      // Convert buffer to string and split lines
      final content = String.fromCharCodes(buffer);
      final allLines = content
          .split('\n')
          .where((l) => l.trim().isNotEmpty)
          .toList();

      if (allLines.length <= n) return allLines;
      return allLines.sublist(allLines.length - n);
    } on FileSystemException catch (e) {
      throw LogFileException('Ошибка чтения лог-файла: $e');
    }
  }

  /// Streams the log file using openRead (demonstrates Stream usage).
  Stream<String> streamLog() {
    final file = File(filePath);
    if (!file.existsSync()) return const Stream.empty();
    return file
        .openRead()
        .transform(const SystemEncoding().decoder)
        .transform(const LineSplitter());
  }

  /// Gracefully shuts down the logger isolate.
  void dispose() {
    if (_ready) {
      _isolateSendPort!.send(const _StopMessage());
    }
    _isolate?.kill(priority: Isolate.beforeNextEvent);
  }

  String _formatTimestamp(DateTime dt) {
    String pad(int v, [int width = 2]) => v.toString().padLeft(width, '0');
    return '${dt.year}-${pad(dt.month)}-${pad(dt.day)} '
        '${pad(dt.hour)}:${pad(dt.minute)}:${pad(dt.second)}';
  }
}
