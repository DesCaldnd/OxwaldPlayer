import 'enums.dart';

/// Audiobook (§4, §12 `book`).
class Book {
  const Book({
    required this.id,
    required this.title,
    this.author = '',
    this.folderId,
    this.cover,
    required this.totalMs,
    this.speed = 1.0,
    this.status = BookStatus.notStarted,
    this.positionMs = 0,
    this.chapterIdx = 0,
    required this.updatedAt,
  });

  final int id;
  final String title;
  final String author;
  final int? folderId;
  final String? cover;
  final int totalMs;
  final double speed;
  final BookStatus status;

  /// Absolute position from the start of the book.
  final int positionMs;
  final int chapterIdx;
  final int updatedAt;

  double get progress => totalMs <= 0 ? 0 : (positionMs / totalMs).clamp(0.0, 1.0);

  /// Remaining real time at the book speed (§4.2).
  int remainingMsAt(double speed) =>
      speed <= 0 ? 0 : ((totalMs - positionMs).clamp(0, totalMs) / speed).round();

  Book copyWith({
    String? title,
    String? author,
    String? cover,
    int? totalMs,
    double? speed,
    BookStatus? status,
    int? positionMs,
    int? chapterIdx,
    int? updatedAt,
  }) =>
      Book(
        id: id,
        title: title ?? this.title,
        author: author ?? this.author,
        folderId: folderId,
        cover: cover ?? this.cover,
        totalMs: totalMs ?? this.totalMs,
        speed: speed ?? this.speed,
        status: status ?? this.status,
        positionMs: positionMs ?? this.positionMs,
        chapterIdx: chapterIdx ?? this.chapterIdx,
        updatedAt: updatedAt ?? this.updatedAt,
      );
}

/// Chapter: either a whole file or a span inside one file (M4B chapters).
class BookChapter {
  const BookChapter({
    required this.bookId,
    required this.idx,
    required this.title,
    this.trackId,
    required this.startMs,
    required this.endMs,
  });

  final int bookId;
  final int idx;
  final String title;
  final int? trackId;

  /// Offset inside the file.
  final int startMs;
  final int endMs;

  int get durationMs => endMs - startMs;
}

class Bookmark {
  const Bookmark({
    required this.id,
    required this.bookId,
    required this.positionMs,
    this.note = '',
    required this.createdAt,
  });

  final int id;
  final int bookId;
  final int positionMs;
  final String note;
  final int createdAt;
}
