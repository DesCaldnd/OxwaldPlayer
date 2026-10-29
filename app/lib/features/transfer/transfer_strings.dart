import 'package:oxwald_transfer/oxwald_transfer.dart' show formatBytesRu, groupThousands;

/// Russian one/few/many choice: 1 событие, 2 события, 5 событий.
String pluralRu(int n, String one, String few, String many) {
  final m100 = n.abs() % 100, m10 = n.abs() % 10;
  if (m100 >= 11 && m100 <= 14) return many;
  if (m10 == 1) return one;
  if (m10 >= 2 && m10 <= 4) return few;
  return many;
}

/// «18 420 событий».
String countEvents(int n) => '${groupThousands(n)} ${pluralRu(n, 'событие', 'события', 'событий')}';

/// «7 книг».
String countBooks(int n) => '${groupThousands(n)} ${pluralRu(n, 'книга', 'книги', 'книг')}';

/// «4 830 треков».
String countTracks(int n) => '${groupThousands(n)} ${pluralRu(n, 'трек', 'трека', 'треков')}';

/// 18420 → «18 420».
String countNumber(int n) => groupThousands(n);

/// «45%».
String percent(double f) => '${(f * 100).round()}%';

/// «1,2 ГБ из 38,2 ГБ».
String bytesOf(int done, int total) => '${formatBytesRu(done)} из ${formatBytesRu(total)}';

/// Last path segment of a folder.
String folderName(String path) {
  final parts = path.split('/').where((s) => s.isNotEmpty).toList();
  return parts.isEmpty ? path : parts.last;
}

/// Screen 20 strings that have no ARB entry yet.
abstract final class TransferStrings {
  static const folders = 'Папки с аудио';
  static const showQr = 'Показать QR-код';
  static const preparing = 'Готовим данные…';
  static const waiting = 'Ждём новый телефон…';
  static const cancel = 'Отмена';
  static const sending = 'Идёт передача';
  static const verifying = 'Проверяем данные…';
  static const importing = 'Переносим данные…';
  static const sentDone = 'Готово. Данные переданы на новый телефон.';
  static const saved = 'Файл сохранён';
  static const share = 'Поделиться';
  static const retry = 'Повторить';
  static const scanHint = 'Наведите камеру на QR-код на старом телефоне';
  static const pickFile = 'Выбрать файл (.oxbak)';
  static const receiveFootnote =
      'Откройте «Отправить» на старом телефоне и отсканируйте код. Или выберите готовый файл .oxbak.';
  static const notFound = 'Не найдены';
  static const done = 'Готово';
  static const cameraDenied = 'Нет доступа к камере. Разрешите её в настройках или выберите файл.';
}
