import 'package:supabase_flutter/supabase_flutter.dart';

/// Direct Flutter ↔ Supabase client. No Node API or service-role key is used.
class UqiClient {
  UqiClient({required this.supabase});

  final SupabaseClient supabase;

  /// Use the same UQI Auth project for a short-lived anonymous player identity
  /// when the game does not sign the player into UQI directly.
  Future<void> ensurePlayerSession({bool allowAnonymous = true}) async {
    // The game apps use an independent persisted UQI client with automatic
    // background token refresh disabled. Refresh on demand before RPC requests
    // so no permanent timer is kept alive while the game is idle or in tests.
    if (supabase.auth.currentSession != null) {
      await supabase.auth.getSession();
      return;
    }
    if (!allowAnonymous) {
      throw const UqiException('authentication_required');
    }
    await supabase.auth.signInAnonymously();
    if (supabase.auth.currentUser == null) {
      throw const UqiException('anonymous_auth_not_enabled');
    }
  }

  Future<List<UqiWorldSummary>> getWorlds({
    required String gameCode,
  }) async {
    _validateGameCode(gameCode);
    await ensurePlayerSession();
    final response = await supabase.rpc(
      'uqi_get_game_worlds',
      params: {'p_game_code': gameCode},
    );
    return _list(response)
        .map(UqiWorldSummary.fromJson)
        .toList(growable: false);
  }

  Future<List<UqiStageSummary>> getWorldStages({
    required String gameCode,
    required int worldNumber,
  }) async {
    _validateGameCode(gameCode);
    if (worldNumber < 1 || worldNumber > 50) {
      throw RangeError.range(worldNumber, 1, 50, 'worldNumber');
    }
    await ensurePlayerSession();
    final response = await supabase.rpc(
      'uqi_get_world_stages',
      params: {
        'p_game_code': gameCode,
        'p_world_number': worldNumber,
      },
    );
    return _list(response)
        .map(UqiStageSummary.fromJson)
        .toList(growable: false);
  }

  Future<UqiStageBundle> getStage({
    required String gameCode,
    required int stageNumber,
    String language = 'ar',
  }) async {
    _validateGameCode(gameCode);
    if (stageNumber < 1 || stageNumber > 5000) {
      throw RangeError.range(stageNumber, 1, 5000, 'stageNumber');
    }
    _validateLanguage(language);
    await ensurePlayerSession();

    final response = await supabase.rpc(
      'uqi_get_stage_bundle',
      params: {
        'p_game_code': gameCode,
        'p_stage_number': stageNumber,
        'p_language': language,
      },
    );
    final payload = _map(response);
    final error = payload['error']?.toString();
    if (error != null && error.isNotEmpty) {
      throw UqiException(error);
    }
    return UqiStageBundle.fromJson(payload);
  }

  Future<UqiAnswerResult> submitAnswer({
    required String ticketId,
    String? answer,
    int? optionOrder,
    int? responseMs,
  }) async {
    if (ticketId.isEmpty) throw ArgumentError.value(ticketId, 'ticketId');
    if ((answer == null || answer.trim().isEmpty) && optionOrder == null) {
      throw ArgumentError('Supply either answer or optionOrder.');
    }
    if (optionOrder != null && (optionOrder < 1 || optionOrder > 4)) {
      throw RangeError.range(optionOrder, 1, 4, 'optionOrder');
    }
    if (responseMs != null && (responseMs < 0 || responseMs > 3600000)) {
      throw RangeError.range(responseMs, 0, 3600000, 'responseMs');
    }
    await ensurePlayerSession();

    final response = await supabase.rpc(
      'uqi_submit_stage_answer',
      params: {
        'p_ticket_id': ticketId,
        'p_answer': answer,
        'p_option_order': optionOrder,
        'p_response_ms': responseMs,
      },
    );
    return UqiAnswerResult.fromJson(_map(response));
  }

  /// Hints are progressive: request 1, then 2, then 3.
  /// Current database defaults are free. If a game's policy is later changed
  /// to coins or ads, the game must debit/verify that in its own Supabase
  /// transaction before showing the hint.
  Future<UqiHintResult> getHint({
    required String ticketId,
    required int hintOrder,
  }) async {
    if (ticketId.isEmpty) throw ArgumentError.value(ticketId, 'ticketId');
    if (hintOrder < 1 || hintOrder > 3) {
      throw RangeError.range(hintOrder, 1, 3, 'hintOrder');
    }
    await ensurePlayerSession();
    final response = await supabase.rpc(
      'uqi_get_question_hint',
      params: {
        'p_ticket_id': ticketId,
        'p_hint_order': hintOrder,
      },
    );
    return UqiHintResult.fromJson(_map(response));
  }

  static void _validateGameCode(String value) {
    const allowed = {'world_alabqari', 'little_genius'};
    if (!allowed.contains(value)) {
      throw ArgumentError.value(value, 'gameCode', 'Unsupported UQI game');
    }
  }

  static void _validateLanguage(String value) {
    if (value != 'ar' && value != 'en') {
      throw ArgumentError.value(value, 'language', 'Only ar/en are supported');
    }
  }

  static List<Map<String, dynamic>> _list(Object? value) {
    if (value is! List) {
      throw const UqiException('invalid_server_response');
    }
    return value
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList(growable: false);
  }

  static Map<String, dynamic> _map(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const UqiException('invalid_server_response');
  }
}

class UqiWorldSummary {
  const UqiWorldSummary({
    required this.worldNumber,
    required this.titleAr,
    required this.titleEn,
    required this.themeCode,
    required this.difficultyTier,
    required this.totalStages,
    required this.publishedStages,
  });

  final int worldNumber;
  final String titleAr;
  final String titleEn;
  final String themeCode;
  final int difficultyTier;
  final int totalStages;
  final int publishedStages;

  factory UqiWorldSummary.fromJson(Map<String, dynamic> json) =>
      UqiWorldSummary(
        worldNumber: (json['worldNumber'] as num?)?.toInt() ?? 0,
        titleAr: json['titleAr'] as String? ?? '',
        titleEn: json['titleEn'] as String? ?? '',
        themeCode: json['themeCode'] as String? ?? '',
        difficultyTier: (json['difficultyTier'] as num?)?.toInt() ?? 1,
        totalStages: (json['totalStages'] as num?)?.toInt() ?? 0,
        publishedStages: (json['publishedStages'] as num?)?.toInt() ?? 0,
      );
}

class UqiStageSummary {
  const UqiStageSummary({
    required this.stageNumber,
    required this.stageInWorld,
    required this.status,
    required this.difficultyTier,
    required this.engine,
    required this.engineMode,
    required this.language,
    required this.requiredQuestions,
    this.difficulty,
  });

  final int stageNumber;
  final int stageInWorld;
  final String status;
  final int? difficulty;
  final int difficultyTier;
  final String? engine;
  final String? engineMode;
  final String language;
  final int requiredQuestions;

  bool get isPlayable => status == 'published';

  factory UqiStageSummary.fromJson(Map<String, dynamic> json) =>
      UqiStageSummary(
        stageNumber: (json['stageNumber'] as num?)?.toInt() ?? 0,
        stageInWorld: (json['stageInWorld'] as num?)?.toInt() ?? 0,
        status: json['status'] as String? ?? 'planned',
        difficulty: (json['difficulty'] as num?)?.toInt(),
        difficultyTier: (json['difficultyTier'] as num?)?.toInt() ?? 1,
        engine: json['engine'] as String?,
        engineMode: json['engineMode'] as String?,
        language: json['language'] as String? ?? 'ar',
        requiredQuestions:
            (json['requiredQuestions'] as num?)?.toInt() ?? 1,
      );
}

class UqiStageBundle {
  const UqiStageBundle({
    required this.gameCode,
    required this.stageNumber,
    required this.worldNumber,
    required this.status,
    required this.questions,
    this.targetDifficulty,
    this.engine,
    this.engineMode,
  });

  final String gameCode;
  final int stageNumber;
  final int worldNumber;
  final int? targetDifficulty;
  final String? engine;
  final String? engineMode;
  final String status;
  final List<UqiQuestion> questions;

  factory UqiStageBundle.fromJson(Map<String, dynamic> json) {
    final rawQuestions = json['questions'];
    final rows = rawQuestions is List ? rawQuestions : const [];
    return UqiStageBundle(
      gameCode: json['gameCode'] as String? ?? '',
      stageNumber: (json['stageNumber'] as num?)?.toInt() ?? 0,
      worldNumber: (json['worldNumber'] as num?)?.toInt() ?? 0,
      targetDifficulty: (json['targetDifficulty'] as num?)?.toInt(),
      engine: json['engine'] as String?,
      engineMode: json['engineMode'] as String?,
      status: json['status'] as String? ?? '',
      questions: rows
          .whereType<Map>()
          .map((row) => UqiQuestion.fromJson(Map<String, dynamic>.from(row)))
          .toList(growable: false),
    );
  }
}

class UqiQuestion {
  const UqiQuestion({
    required this.questionId,
    required this.ticketId,
    required this.question,
    required this.type,
    required this.interactionMode,
    required this.difficulty,
    required this.language,
    required this.options,
    required this.hintCount,
    required this.maxAttempts,
    this.payload = const {},
  });

  final String questionId;
  final String ticketId;
  final String question;
  final String type;
  final String? interactionMode;
  final int difficulty;
  final String language;
  final List<UqiOption> options;
  final int hintCount;
  final int maxAttempts;
  final Map<String, dynamic> payload;

  factory UqiQuestion.fromJson(Map<String, dynamic> json) {
    final rawOptions = json['options'];
    final rawPayload = json['payload'];
    return UqiQuestion(
      questionId: json['questionId'] as String? ?? '',
      ticketId: json['ticketId'] as String? ?? '',
      question: json['question'] as String? ?? '',
      type: json['type'] as String? ?? '',
      interactionMode: json['interactionMode'] as String?,
      difficulty: (json['difficulty'] as num?)?.toInt() ?? 1,
      language: json['language'] as String? ?? 'ar',
      options: (rawOptions is List ? rawOptions : const [])
          .whereType<Map>()
          .map((row) => UqiOption.fromJson(Map<String, dynamic>.from(row)))
          .toList(growable: false),
      hintCount: (json['hintCount'] as num?)?.toInt() ?? 0,
      maxAttempts: (json['maxAttempts'] as num?)?.toInt() ?? 3,
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : const {},
    );
  }
}

class UqiOption {
  const UqiOption({required this.order, required this.text});

  final int order;
  final String text;

  factory UqiOption.fromJson(Map<String, dynamic> json) => UqiOption(
        order: (json['order'] as num?)?.toInt() ?? 0,
        text: json['text'] as String? ?? '',
      );
}

class UqiAnswerResult {
  const UqiAnswerResult({
    required this.correct,
    required this.attemptsUsed,
    required this.attemptsRemaining,
    required this.completed,
    this.explanation,
  });

  final bool correct;
  final int attemptsUsed;
  final int attemptsRemaining;
  final bool completed;
  final String? explanation;

  factory UqiAnswerResult.fromJson(Map<String, dynamic> json) =>
      UqiAnswerResult(
        correct: json['correct'] == true,
        attemptsUsed: (json['attemptsUsed'] as num?)?.toInt() ?? 0,
        attemptsRemaining:
            (json['attemptsRemaining'] as num?)?.toInt() ?? 0,
        completed: json['completed'] == true,
        explanation: json['explanation'] as String?,
      );
}

class UqiHintResult {
  const UqiHintResult({
    required this.hintOrder,
    required this.hintText,
    required this.billingMode,
    required this.coinCost,
    this.payload = const {},
  });

  final int hintOrder;
  final String hintText;
  final String billingMode;
  final int coinCost;
  final Map<String, dynamic> payload;

  factory UqiHintResult.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['hintPayload'];
    return UqiHintResult(
      hintOrder: (json['hintOrder'] as num?)?.toInt() ?? 0,
      hintText: json['hintText'] as String? ?? '',
      billingMode: json['billingMode'] as String? ?? 'free',
      coinCost: (json['coinCost'] as num?)?.toInt() ?? 0,
      payload: rawPayload is Map
          ? Map<String, dynamic>.from(rawPayload)
          : const {},
    );
  }
}

class UqiException implements Exception {
  const UqiException(this.code);
  final String code;

  @override
  String toString() => 'UqiException($code)';
}
