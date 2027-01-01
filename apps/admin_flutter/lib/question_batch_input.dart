import 'dart:convert';

/// Parses one draft object or a batch of up to 50 question objects.
Object parseQuestionDraftInput(String source) {
  final decoded = jsonDecode(source);
  if (decoded is Map) return Map<String, dynamic>.from(decoded);
  if (decoded is List) {
    if (decoded.isEmpty || decoded.length > 50) {
      throw const FormatException('حجم الدفعة يجب أن يكون من 1 إلى 50 سؤالاً.');
    }
    if (decoded.any((item) => item is! Map)) {
      throw const FormatException('كل عنصر في الدفعة يجب أن يكون كائن سؤال.');
    }
    return decoded
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList(growable: false);
  }
  throw const FormatException('يجب إدخال كائن سؤال أو مصفوفة أسئلة.');
}
