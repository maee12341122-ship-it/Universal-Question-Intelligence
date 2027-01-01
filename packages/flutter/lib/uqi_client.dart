import 'dart:convert';
import 'package:http/http.dart' as http;

/// Thin client for UQI. The game key is an app identifier, not a secret:
/// any value shipped in an APK/IPA can be extracted.
class UqiClient {
  UqiClient({
    required String apiBaseUrl,
    required this.gameApiKey,
    http.Client? client,
  })  : _base = Uri.parse(apiBaseUrl.endsWith('/') ? apiBaseUrl : '$apiBaseUrl/'),
        _client = client ?? http.Client(),
        _ownsClient = client == null;

  final Uri _base;
  final String gameApiKey;
  final http.Client _client;
  final bool _ownsClient;

  Map<String, String> get _headers => {
        'accept': 'application/json',
        'content-type': 'application/json',
        'x-uqi-game-key': gameApiKey,
      };

  Future<UqiQuestionPage> fetchQuestions({
    String? category,
    int? difficulty,
    String language = 'ar',
    int limit = 10,
    int offset = 0,
  }) async {
    if (difficulty != null && (difficulty < 1 || difficulty > 5)) {
      throw ArgumentError.value(difficulty, 'difficulty', 'Must be 1..5');
    }
    if (limit < 1 || limit > 50 || offset < 0) {
      throw ArgumentError('Invalid pagination values.');
    }
    final query = <String, String>{
      'language': language,
      'limit': '$limit',
      'offset': '$offset',
      if (category != null) 'category': category,
      if (difficulty != null) 'difficulty': '$difficulty',
    };
    final uri = _base.resolve('api/v1/questions').replace(queryParameters: query);
    final response = await _client
        .get(uri, headers: _headers)
        .timeout(const Duration(seconds: 15));
    final data = _decode(response);
    final rows = (data['data'] as List<dynamic>? ?? const []);
    return UqiQuestionPage(
      questions: rows
          .map((row) => UqiQuestion.fromJson(row as Map<String, dynamic>))
          .toList(growable: false),
      nextOffset: (data['page'] as Map<String, dynamic>?)?['nextOffset'] as int?,
    );
  }

  /// The ticket returned with the question can be used once and expires after
  /// ten minutes. Never replace it with a client-supplied question ID.
  Future<UqiAnswerResult> checkAnswer({
    required String ticket,
    String? answer,
    int? optionOrder,
    int hintUsed = 0,
    int? responseMs,
  }) async {
    if (ticket.isEmpty) throw ArgumentError.value(ticket, 'ticket');
    if (answer == null && optionOrder == null) {
      throw ArgumentError('Supply answer or optionOrder.');
    }
    final response = await _client
        .post(
          _base.resolve('api/v1/answers/check'),
          headers: _headers,
          body: jsonEncode({
            'ticket': ticket,
            if (answer != null) 'answer': answer,
            if (optionOrder != null) 'optionOrder': optionOrder,
            'hintUsed': hintUsed,
            if (responseMs != null) 'responseMs': responseMs,
          }),
        )
        .timeout(const Duration(seconds: 15));
    final data = _decode(response);
    return UqiAnswerResult.fromJson(data);
  }

  Map<String, dynamic> _decode(http.Response response) {
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw UqiApiException(response.statusCode, 'invalid_server_response');
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final code = decoded is Map ? decoded['error']?.toString() : null;
      throw UqiApiException(response.statusCode, code ?? 'request_failed');
    }
    if (decoded is! Map<String, dynamic>) {
      throw UqiApiException(response.statusCode, 'unexpected_response_shape');
    }
    return decoded;
  }

  void close() {
    if (_ownsClient) _client.close();
  }
}

class UqiQuestionPage {
  const UqiQuestionPage({required this.questions, this.nextOffset});
  final List<UqiQuestion> questions;
  final int? nextOffset;
}

class UqiQuestion {
  const UqiQuestion({
    required this.id,
    required this.category,
    required this.type,
    required this.difficulty,
    required this.language,
    required this.question,
    required this.ticket,
    required this.ticketExpiresAt,
    required this.options,
    required this.hints,
    this.asOf,
  });

  final String id;
  final String category;
  final String type;
  final int difficulty;
  final String language;
  final String question;
  final String ticket;
  final String ticketExpiresAt;
  final String? asOf;
  final List<UqiQuestionOption> options;
  final List<UqiQuestionHint> hints;

  factory UqiQuestion.fromJson(Map<String, dynamic> json) => UqiQuestion(
        id: json['id'] as String,
        category: json['category'] as String? ?? '',
        type: json['type'] as String? ?? '',
        difficulty: (json['difficulty'] as num).toInt(),
        language: json['language'] as String? ?? 'ar',
        question: json['question'] as String? ?? '',
        ticket: json['ticket'] as String,
        ticketExpiresAt: json['ticketExpiresAt'] as String,
        asOf: json['asOf'] as String?,
        options: (json['options'] as List<dynamic>? ?? const [])
            .map((item) => UqiQuestionOption.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
        hints: (json['hints'] as List<dynamic>? ?? const [])
            .map((item) => UqiQuestionHint.fromJson(item as Map<String, dynamic>))
            .toList(growable: false),
      );
}

class UqiQuestionOption {
  const UqiQuestionOption({required this.order, required this.text});
  final int order;
  final String text;

  factory UqiQuestionOption.fromJson(Map<String, dynamic> json) =>
      UqiQuestionOption(
        order: (json['order'] as num).toInt(),
        text: json['text'] as String? ?? '',
      );
}

class UqiQuestionHint {
  const UqiQuestionHint({required this.order, required this.text});
  final int order;
  final String text;

  factory UqiQuestionHint.fromJson(Map<String, dynamic> json) =>
      UqiQuestionHint(
        order: (json['order'] as num).toInt(),
        text: json['text'] as String? ?? '',
      );
}

class UqiAnswerResult {
  const UqiAnswerResult({
    required this.questionId,
    required this.isCorrect,
    this.explanation,
  });
  final String questionId;
  final bool isCorrect;
  final String? explanation;

  factory UqiAnswerResult.fromJson(Map<String, dynamic> json) =>
      UqiAnswerResult(
        questionId: json['questionId'] as String,
        isCorrect: json['isCorrect'] as bool,
        explanation: json['explanation'] as String?,
      );
}

class UqiApiException implements Exception {
  const UqiApiException(this.statusCode, this.code);
  final int statusCode;
  final String code;

  @override
  String toString() => 'UqiApiException($statusCode, $code)';
}
