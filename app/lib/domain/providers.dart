import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'books.dart';
import 'library_repository.dart';
import 'playback.dart';

export 'books.dart';
export 'library_repository.dart';
export 'playback.dart';

/// Overridden in main() with the real implementation and in tests with fakes.
final libraryRepositoryProvider = Provider<LibraryRepository>((ref) => throw UnimplementedError('override'));

final playbackProvider = Provider<PlaybackFacade>((ref) => throw UnimplementedError('override'));

final booksRepositoryProvider = Provider<BooksRepository>((ref) => throw UnimplementedError('override'));

final bookPlaybackProvider = Provider<BookPlayback>((ref) => throw UnimplementedError('override'));
