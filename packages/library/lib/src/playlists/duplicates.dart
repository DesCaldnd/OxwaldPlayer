/// Duplicate check when adding tracks to a playlist (§10.1).
library;

/// Result of checking N tracks against a playlist: drives the warning
/// «Уже есть 3 из 12, добавить остальные?».
class DuplicateCheck {
  const DuplicateCheck({required this.alreadyIn, required this.toAdd});

  /// Splits [candidates] (repeats within the input collapse to the first
  /// occurrence) into ids already in the playlist ([existing]) and new ones.
  /// Both lists keep the input order.
  factory DuplicateCheck.of(Iterable<int> existing, Iterable<int> candidates) {
    final have = existing is Set<int> ? existing : existing.toSet();
    final seen = <int>{};
    final alreadyIn = <int>[], toAdd = <int>[];
    for (final id in candidates) {
      if (!seen.add(id)) continue;
      (have.contains(id) ? alreadyIn : toAdd).add(id);
    }
    return DuplicateCheck(alreadyIn: alreadyIn, toAdd: toAdd);
  }

  /// Requested ids that are already in the playlist («3»).
  final List<int> alreadyIn;

  /// Requested ids that are not («остальные»).
  final List<int> toAdd;

  /// Distinct requested ids («12»).
  int get total => alreadyIn.length + toAdd.length;

  /// Some requested tracks are already there: ask before adding.
  bool get hasDuplicates => alreadyIn.isNotEmpty;

  /// Nothing new to add.
  bool get allPresent => toAdd.isEmpty;

  /// Every distinct requested id, in input order.
  List<int> get all => [...alreadyIn, ...toAdd];

  @override
  String toString() => 'DuplicateCheck(${alreadyIn.length} of $total already in)';
}
