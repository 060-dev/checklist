import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:morro_do_peo/services/private_audio_player.dart';

@immutable
class EvidenceCaptureMetadata {
  final DateTime? capturedAt;
  final DateTime? locationCapturedAt;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final bool annotated;
  final bool compressed;
  final String? preparationId;
  final String? originalSha256;
  final String? preparedSha256;

  const EvidenceCaptureMetadata({
    this.capturedAt,
    this.locationCapturedAt,
    this.latitude,
    this.longitude,
    this.accuracy,
    this.annotated = false,
    this.compressed = false,
    this.preparationId,
    this.originalSha256,
    this.preparedSha256,
  });

  factory EvidenceCaptureMetadata.fromJson(Map<String, dynamic> json) =>
      EvidenceCaptureMetadata(
        capturedAt: (json['captured_at'] is String)
            ? DateTime.tryParse(json['captured_at'] as String)
            : null,
        locationCapturedAt: (json['location_captured_at'] is String)
            ? DateTime.tryParse(json['location_captured_at'] as String)
            : null,
        latitude: (json['latitude'] as num?)?.toDouble(),
        longitude: (json['longitude'] as num?)?.toDouble(),
        accuracy: (json['accuracy'] as num?)?.toDouble(),
        annotated: json['annotated'] == true,
        compressed: json['compressed'] == true,
        preparationId: json['preparation_id'] as String?,
        originalSha256: json['original_sha256'] as String?,
        preparedSha256: json['prepared_sha256'] as String?,
      );

  Map<String, dynamic> toJson() => {
    if (capturedAt != null) 'captured_at': capturedAt!.toUtc().toIso8601String(),
    if (locationCapturedAt != null)
      'location_captured_at': locationCapturedAt!.toUtc().toIso8601String(),
    if (latitude != null) 'latitude': latitude,
    if (longitude != null) 'longitude': longitude,
    if (accuracy != null) 'accuracy': accuracy,
    'annotated': annotated,
    'compressed': compressed,
    if (preparationId != null) 'preparation_id': preparationId,
    if (originalSha256 != null) 'original_sha256': originalSha256,
    if (preparedSha256 != null) 'prepared_sha256': preparedSha256,
  };
}

@immutable
class ChecklistCondition {
  final String questionId;
  final String operator;
  final Object? answer;
  final num? answerTo;
  final String? attribute;

  const ChecklistCondition({
    required this.questionId,
    this.operator = 'eq',
    this.answer,
    this.answerTo,
    this.attribute,
  });

  factory ChecklistCondition.fromJson(Map<String, dynamic> json) =>
      ChecklistCondition(
        questionId:
            (json['questionId'] as String?) ??
            (json['question_id'] as String?) ??
            '',
        operator: (json['operator'] as String?) ?? 'eq',
        answer: json['answer'],
        answerTo: json['answerTo'] as num?,
        attribute: json['attribute'] as String?,
      );
}

@immutable
class ChecklistCatalogOption {
  final String value;
  final String label;
  final Map<String, dynamic> attributes;

  const ChecklistCatalogOption({
    required this.value,
    required this.label,
    this.attributes = const {},
  });

  factory ChecklistCatalogOption.fromJson(Map<String, dynamic> json) =>
      ChecklistCatalogOption(
        value: json['value']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        attributes: (json['attributes'] is Map)
            ? (json['attributes'] as Map).cast<String, dynamic>()
            : const {},
      );
}

@immutable
class ChecklistCatalogSource {
  final String kind;
  final int? farmId;

  const ChecklistCatalogSource({required this.kind, this.farmId});

  factory ChecklistCatalogSource.fromJson(Map<String, dynamic> json) =>
      ChecklistCatalogSource(
        kind: (json['kind'] as String?) ?? '',
        farmId: (json['farmId'] as num?)?.toInt(),
      );
}

@immutable
class ChecklistInterstitial {
  final String? id;
  final String whenAnswer;
  final String message;
  final String buttonLabel;

  const ChecklistInterstitial({
    this.id,
    required this.whenAnswer,
    required this.message,
    this.buttonLabel = 'Continuar',
  });

  factory ChecklistInterstitial.fromJson(Map<String, dynamic> json) =>
      ChecklistInterstitial(
        id: json['id'] as String?,
        whenAnswer: (json['whenAnswer'] as String?) ?? '',
        message: (json['message'] as String?) ?? '',
        buttonLabel: (json['buttonLabel'] as String?) ?? 'Continuar',
      );
}

@immutable
class ChecklistGridRow {
  final String id;
  final String label;

  const ChecklistGridRow({required this.id, required this.label});

  factory ChecklistGridRow.fromJson(Map<String, dynamic> json) =>
      ChecklistGridRow(
        id: (json['id'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
      );
}

@immutable
class ChecklistGridColumn {
  final String id;
  final String label;
  final String type; // text | number | integer | singleChoice
  final List<String> options;
  final bool required;
  final num? minValue;
  final num? maxValue;

  const ChecklistGridColumn({
    required this.id,
    required this.label,
    this.type = 'text',
    this.options = const [],
    this.required = true,
    this.minValue,
    this.maxValue,
  });

  factory ChecklistGridColumn.fromJson(Map<String, dynamic> json) =>
      ChecklistGridColumn(
        id: (json['id'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        type: (json['type'] as String?) ?? 'text',
        options: (json['options'] is List)
            ? (json['options'] as List).map((e) => e.toString()).toList()
            : const [],
        required: (json['required'] as bool?) ?? true,
        minValue: json['minValue'] as num?,
        maxValue: json['maxValue'] as num?,
      );
}

@immutable
class ChecklistGridConfig {
  final List<ChecklistGridRow> rows;
  final List<ChecklistGridColumn> columns;

  const ChecklistGridConfig({required this.rows, required this.columns});

  factory ChecklistGridConfig.fromJson(Map<String, dynamic> json) {
    final rowsRaw = json['rows'];
    final colsRaw = json['columns'];
    return ChecklistGridConfig(
      rows: (rowsRaw is List)
          ? rowsRaw
                .whereType<Map>()
                .map((e) => ChecklistGridRow.fromJson(e.cast<String, dynamic>()))
                .toList()
          : const [],
      columns: (colsRaw is List)
          ? colsRaw
                .whereType<Map>()
                .map(
                  (e) => ChecklistGridColumn.fromJson(e.cast<String, dynamic>()),
                )
                .toList()
          : const [],
    );
  }
}

@immutable
class ChecklistRepeatConfig {
  final String mode; // number | selection | manual
  final String? sourceQuestionId;
  final int minItems;
  final int maxItems;
  final String itemLabel;
  final List<ChecklistQuestion> questions;

  const ChecklistRepeatConfig({
    required this.mode,
    this.sourceQuestionId,
    this.minItems = 0,
    this.maxItems = 20,
    this.itemLabel = 'Item',
    this.questions = const [],
  });

  factory ChecklistRepeatConfig.fromJson(Map<String, dynamic> json) {
    final qRaw = json['questions'];
    return ChecklistRepeatConfig(
      mode: (json['mode'] as String?) ?? 'manual',
      sourceQuestionId: json['sourceQuestionId'] as String?,
      minItems: (json['minItems'] as num?)?.toInt() ?? 0,
      maxItems: (json['maxItems'] as num?)?.toInt() ?? 20,
      itemLabel: (json['itemLabel'] as String?) ?? 'Item',
      questions: (qRaw is List)
          ? qRaw
                .whereType<Map>()
                .map((e) => ChecklistQuestion.fromJson(e.cast<String, dynamic>()))
                .toList()
          : const [],
    );
  }
}

@immutable
class ChecklistEvidenceRequest {
  final String kind; // photo | audio | video | file
  final bool required;
  final List<String> whenAnswers;
  final String? label;
  final String? instruction;
  final int? minCount;
  final int maxCount;
  final int? maxDurationSeconds;

  const ChecklistEvidenceRequest({
    required this.kind,
    required this.required,
    required this.whenAnswers,
    this.label,
    this.instruction,
    this.minCount,
    this.maxCount = 5,
    this.maxDurationSeconds,
  });

  factory ChecklistEvidenceRequest.fromJson(Map<String, dynamic> json) {
    final wa = <String>[];
    final raw = json['whenAnswers'];
    if (raw is List) {
      for (final e in raw) {
        if (e != null) wa.add(e.toString());
      }
    }
    return ChecklistEvidenceRequest(
      kind: (json['kind'] as String?)?.trim().toLowerCase() ?? '',
      required: json['required'] == true,
      whenAnswers: wa,
      label: json['label'] as String?,
      instruction: json['instruction'] as String?,
      minCount: (json['minCount'] as num?)?.toInt(),
      maxCount: (json['maxCount'] as num?)?.toInt() ?? 5,
      maxDurationSeconds: (json['maxDurationSeconds'] as num?)?.toInt(),
    );
  }
}

@immutable
class ChecklistAdditionalField {
  final String id;
  final String label;
  final String inputType;
  final String requiredWhenAnswer;
  final String? placeholder;

  const ChecklistAdditionalField({
    required this.id,
    required this.label,
    required this.inputType,
    required this.requiredWhenAnswer,
    this.placeholder,
  });

  factory ChecklistAdditionalField.fromJson(Map<String, dynamic> json) =>
      ChecklistAdditionalField(
        id: (json['id'] as String?) ?? '',
        label: (json['label'] as String?) ?? '',
        inputType: (json['inputType'] as String?) ?? 'text',
        requiredWhenAnswer: (json['requiredWhenAnswer'] as String?) ?? '',
        placeholder: json['placeholder'] as String?,
      );
}

@immutable
class ChecklistLevelOption {
  final String label;
  final Object value;

  const ChecklistLevelOption({required this.label, required this.value});

  factory ChecklistLevelOption.fromJson(Map<String, dynamic> json) =>
      ChecklistLevelOption(
        label: (json['label'] as String?) ?? '',
        value: _parseLevelValue(json['value']),
      );

  static Object _parseLevelValue(Object? v) {
    if (v is num) return v;
    if (v is String) return v;
    if (v == null) return '';
    return v.toString();
  }
}

@immutable
class ChecklistLevel {
  final String label;
  final bool required;
  final String requiredWhenAnswer;
  final List<ChecklistLevelOption> options;

  const ChecklistLevel({
    required this.label,
    required this.required,
    required this.requiredWhenAnswer,
    required this.options,
  });

  factory ChecklistLevel.fromJson(Map<String, dynamic> json) {
    final rawOpts = json['options'];
    final opts = <ChecklistLevelOption>[];
    final seen = <Object>{};
    if (rawOpts is List) {
      for (final it in rawOpts) {
        if (it is Map) {
          final parsed = ChecklistLevelOption.fromJson(
            it.cast<String, dynamic>(),
          );
          if (seen.add(parsed.value)) {
            opts.add(parsed);
          }
        }
      }
    }
    return ChecklistLevel(
      label: (json['label'] as String?) ?? 'Nível',
      required: json['required'] == true,
      requiredWhenAnswer: (json['requiredWhenAnswer'] as String?) ?? '',
      options: opts,
    );
  }
}

@immutable
class ChecklistQuestionTranslation {
  final String? text;
  final String? audioText;
  final String? helpText;
  final Map<String, String> optionLabels;

  const ChecklistQuestionTranslation({
    this.text,
    this.audioText,
    this.helpText,
    this.optionLabels = const {},
  });

  factory ChecklistQuestionTranslation.fromJson(Map<String, dynamic> json) {
    final labels = <String, String>{};
    if (json['optionLabels'] is Map) {
      (json['optionLabels'] as Map).forEach((k, v) {
        if (v != null) labels[k.toString()] = v.toString();
      });
    }
    return ChecklistQuestionTranslation(
      text: json['text'] as String?,
      audioText: json['audioText'] as String?,
      helpText: json['helpText'] as String?,
      optionLabels: labels,
    );
  }
}

@immutable
class ChecklistOptionItem {
  final String value;
  final String label;
  final String? colorHex;

  const ChecklistOptionItem({
    required this.value,
    required this.label,
    this.colorHex,
  });
}

@immutable
class ChecklistQuestion {
  final String id;
  final String text;
  final String audioText;
  final String answerType;
  final List<String> options;
  final bool required;
  final String? alertWhenAnswer;
  final String? alertMessage;
  final ChecklistAdditionalField? additionalField;
  final String? photoLabel;
  final String? photoRequiredWhenAnswer;
  final List<ChecklistEvidenceRequest> evidenceRequests;
  final String? stage;
  final String? block;
  final ChecklistLevel? level;
  final ChecklistInterstitial? interstitial;
  final ChecklistCondition? displayWhen;
  final List<ChecklistCondition> displayWhenAny;
  final List<ChecklistCondition> displayWhenAll;
  final List<ChecklistCondition> requiredWhenAny;
  final List<ChecklistCondition> requiredWhenAll;
  final String? helpText;
  final Object? defaultValue;
  final num? minValue;
  final num? maxValue;
  final int? decimalPlaces;
  final String? unit;
  final int? minLength;
  final int? maxLength;
  final int? minSelections;
  final int? maxSelections;
  final num? acceptableMin;
  final num? acceptableMax;
  final List<String> commentRequiredWhenAnswers;
  final Map<String, num> optionScores;
  final Map<String, String> optionColors;
  final num weight;
  final List<String> criticalWhenAnswers;
  final List<String> notApplicableAnswers;
  final List<String> endWhenAnswers;
  final Map<String, String> jumpWhenAnswers;
  final Map<String, ChecklistQuestionTranslation> translations;
  final String optionOrder; // fixed | random
  final String textFormat; // none | email | phone | url
  final ChecklistCatalogSource? optionsSource;
  final List<ChecklistCatalogOption> catalogOptions;
  final String? formula;
  final ChecklistRepeatConfig? repeat;
  final ChecklistGridConfig? grid;
  final int minFiles;
  final int maxFiles;
  final int? maxDurationSeconds;
  final String? referenceAssetId;
  final PrivateAudioRef? narrationAudio;

  const ChecklistQuestion({
    required this.id,
    required this.text,
    this.audioText = '',
    required this.answerType,
    this.options = const [],
    this.required = false,
    this.alertWhenAnswer,
    this.alertMessage,
    this.additionalField,
    this.photoLabel,
    this.photoRequiredWhenAnswer,
    this.evidenceRequests = const [],
    this.stage,
    this.block,
    this.level,
    this.interstitial,
    this.displayWhen,
    this.displayWhenAny = const [],
    this.displayWhenAll = const [],
    this.requiredWhenAny = const [],
    this.requiredWhenAll = const [],
    this.helpText,
    this.defaultValue,
    this.minValue,
    this.maxValue,
    this.decimalPlaces,
    this.unit,
    this.minLength,
    this.maxLength,
    this.minSelections,
    this.maxSelections,
    this.acceptableMin,
    this.acceptableMax,
    this.commentRequiredWhenAnswers = const [],
    this.optionScores = const {},
    this.optionColors = const {},
    this.weight = 1,
    this.criticalWhenAnswers = const [],
    this.notApplicableAnswers = const [],
    this.endWhenAnswers = const [],
    this.jumpWhenAnswers = const {},
    this.translations = const {},
    this.optionOrder = 'fixed',
    this.textFormat = 'none',
    this.optionsSource,
    this.catalogOptions = const [],
    this.formula,
    this.repeat,
    this.grid,
    this.minFiles = 1,
    this.maxFiles = 1,
    this.maxDurationSeconds,
    this.referenceAssetId,
    this.narrationAudio,
  });

  static PrivateAudioRef? _parseAudioRef(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<String, dynamic>();
    final sha = (map['sha256'] as String?) ?? '';
    final url = (map['url'] as String?) ?? '';
    if (sha.trim().isEmpty || url.trim().isEmpty) return null;
    return PrivateAudioRef(sha256: sha.trim(), url: url.trim());
  }

  static List<ChecklistCondition> _parseConditionList(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((e) => ChecklistCondition.fromJson(e.cast<String, dynamic>()))
        .toList();
  }

  static List<String> _parseStringList(Object? raw) {
    if (raw is! List) return const [];
    return raw.where((e) => e != null).map((e) => e.toString()).toList();
  }

  factory ChecklistQuestion.fromJson(Map<String, dynamic> json) {
    final photo = (json['photoRequest'] is Map)
        ? (json['photoRequest'] as Map).cast<String, dynamic>()
        : const <String, dynamic>{};

    final optionScores = <String, num>{};
    if (json['optionScores'] is Map) {
      (json['optionScores'] as Map).forEach((k, v) {
        if (v is num) optionScores[k.toString()] = v;
      });
    }

    final optionColors = <String, String>{};
    if (json['optionColors'] is Map) {
      (json['optionColors'] as Map).forEach((k, v) {
        if (v != null) optionColors[k.toString()] = v.toString();
      });
    }

    final jumpWhenAnswers = <String, String>{};
    if (json['jumpWhenAnswers'] is Map) {
      (json['jumpWhenAnswers'] as Map).forEach((k, v) {
        if (v != null) jumpWhenAnswers[k.toString()] = v.toString();
      });
    }

    final translations = <String, ChecklistQuestionTranslation>{};
    if (json['translations'] is Map) {
      (json['translations'] as Map).forEach((k, v) {
        if (v is Map) {
          translations[k.toString()] = ChecklistQuestionTranslation.fromJson(
            v.cast<String, dynamic>(),
          );
        }
      });
    }

    final catalogOptions = <ChecklistCatalogOption>[];
    if (json['catalogOptions'] is List) {
      for (final it in json['catalogOptions'] as List) {
        if (it is Map) {
          catalogOptions.add(
            ChecklistCatalogOption.fromJson(it.cast<String, dynamic>()),
          );
        }
      }
    }

    return ChecklistQuestion(
      id: (json['id'] as String?) ?? '',
      text: (json['text'] as String?) ?? '',
      audioText: (json['audioText'] as String?) ?? '',
      answerType: (json['answerType'] as String?) ?? 'singleChoice',
      options: _parseStringList(json['options']),
      required: json['required'] == true,
      alertWhenAnswer: json['alertWhenAnswer'] as String?,
      alertMessage: json['alertMessage'] as String?,
      additionalField: (json['additionalField'] is Map)
          ? ChecklistAdditionalField.fromJson(
              (json['additionalField'] as Map).cast<String, dynamic>(),
            )
          : null,
      photoLabel: photo['label'] as String?,
      photoRequiredWhenAnswer: photo['requiredWhenAnswer'] as String?,
      evidenceRequests: (json['evidenceRequests'] is List)
          ? (json['evidenceRequests'] as List)
                .whereType<Map>()
                .map(
                  (e) => ChecklistEvidenceRequest.fromJson(
                    e.cast<String, dynamic>(),
                  ),
                )
                .toList()
          : const [],
      stage: json['stage'] as String?,
      block: json['block'] as String?,
      level: (json['level'] is Map)
          ? ChecklistLevel.fromJson(
              (json['level'] as Map).cast<String, dynamic>(),
            )
          : null,
      interstitial: (json['interstitial'] is Map)
          ? ChecklistInterstitial.fromJson(
              (json['interstitial'] as Map).cast<String, dynamic>(),
            )
          : null,
      displayWhen: (json['displayWhen'] is Map)
          ? ChecklistCondition.fromJson(
              (json['displayWhen'] as Map).cast<String, dynamic>(),
            )
          : null,
      displayWhenAny: _parseConditionList(json['displayWhenAny']),
      displayWhenAll: _parseConditionList(json['displayWhenAll']),
      requiredWhenAny: _parseConditionList(json['requiredWhenAny']),
      requiredWhenAll: _parseConditionList(json['requiredWhenAll']),
      helpText: json['helpText'] as String?,
      defaultValue: json['defaultValue'],
      minValue: json['minValue'] as num?,
      maxValue: json['maxValue'] as num?,
      decimalPlaces: (json['decimalPlaces'] as num?)?.toInt(),
      unit: json['unit'] as String?,
      minLength: (json['minLength'] as num?)?.toInt(),
      maxLength: (json['maxLength'] as num?)?.toInt(),
      minSelections: (json['minSelections'] as num?)?.toInt(),
      maxSelections: (json['maxSelections'] as num?)?.toInt(),
      acceptableMin: json['acceptableMin'] as num?,
      acceptableMax: json['acceptableMax'] as num?,
      commentRequiredWhenAnswers: _parseStringList(
        json['commentRequiredWhenAnswers'],
      ),
      optionScores: optionScores,
      optionColors: optionColors,
      weight: (json['weight'] as num?) ?? 1,
      criticalWhenAnswers: _parseStringList(json['criticalWhenAnswers']),
      notApplicableAnswers: _parseStringList(json['notApplicableAnswers']),
      endWhenAnswers: _parseStringList(json['endWhenAnswers']),
      jumpWhenAnswers: jumpWhenAnswers,
      translations: translations,
      optionOrder: (json['optionOrder'] as String?) ?? 'fixed',
      textFormat: (json['textFormat'] as String?) ?? 'none',
      optionsSource: (json['optionsSource'] is Map)
          ? ChecklistCatalogSource.fromJson(
              (json['optionsSource'] as Map).cast<String, dynamic>(),
            )
          : null,
      catalogOptions: catalogOptions,
      formula: json['formula'] as String?,
      repeat: (json['repeat'] is Map)
          ? ChecklistRepeatConfig.fromJson(
              (json['repeat'] as Map).cast<String, dynamic>(),
            )
          : null,
      grid: (json['grid'] is Map)
          ? ChecklistGridConfig.fromJson(
              (json['grid'] as Map).cast<String, dynamic>(),
            )
          : null,
      minFiles: (json['minFiles'] as num?)?.toInt() ?? 1,
      maxFiles: (json['maxFiles'] as num?)?.toInt() ?? 1,
      maxDurationSeconds: (json['maxDurationSeconds'] as num?)?.toInt(),
      referenceAssetId: json['referenceAssetId'] as String?,
      narrationAudio:
          _parseAudioRef(json['narration_audio']) ??
          _parseAudioRef(json['narrationAudio']) ??
          _parseAudioRef(json['audio']),
    );
  }

  String localizedText([String locale = 'pt-BR']) {
    final tr = translations[locale] ?? translations[locale.split('-').first];
    final t = tr?.text;
    return (t != null && t.trim().isNotEmpty) ? t : text;
  }

  String? localizedHelpText([String locale = 'pt-BR']) {
    final tr = translations[locale] ?? translations[locale.split('-').first];
    final h = tr?.helpText;
    if (h != null && h.trim().isNotEmpty) return h;
    return helpText;
  }

  String localizedOptionLabel(String value, [String locale = 'pt-BR']) {
    final tr = translations[locale] ?? translations[locale.split('-').first];
    final lbl = tr?.optionLabels[value];
    if (lbl != null && lbl.trim().isNotEmpty) return lbl;
    for (final c in catalogOptions) {
      if (c.value == value) return c.label;
    }
    return value;
  }

  List<ChecklistOptionItem> effectiveOptions({
    String locale = 'pt-BR',
    int? shuffleSeed,
  }) {
    final items = <ChecklistOptionItem>[];
    if (catalogOptions.isNotEmpty) {
      for (final c in catalogOptions) {
        items.add(
          ChecklistOptionItem(
            value: c.value,
            label: localizedOptionLabel(c.value, locale),
            colorHex: optionColors[c.value],
          ),
        );
      }
    } else if (options.isNotEmpty) {
      for (final o in options) {
        items.add(
          ChecklistOptionItem(
            value: o,
            label: localizedOptionLabel(o, locale),
            colorHex: optionColors[o],
          ),
        );
      }
    } else if (answerType == 'simNao' || answerType == 'simNaoComNivel') {
      for (final o in const ['Sim', 'Não']) {
        items.add(
          ChecklistOptionItem(
            value: o,
            label: o,
            colorHex: optionColors[o],
          ),
        );
      }
    } else if (answerType == 'simNaoOk') {
      for (final o in const ['Sim', 'Não', 'OK']) {
        items.add(
          ChecklistOptionItem(
            value: o,
            label: o,
            colorHex: optionColors[o],
          ),
        );
      }
    }

    if (optionOrder == 'random' && shuffleSeed != null && items.length > 1) {
      items.shuffle(math.Random(shuffleSeed));
    }
    return items;
  }

  bool get isNumericType => const {
    'number',
    'integer',
    'decimal',
    'currency',
    'percentage',
    'rating',
    'slider',
    'counter',
  }.contains(answerType);

  bool get isTextType =>
      const {'text', 'shortText', 'longText', 'barcode'}.contains(answerType);

  bool get isMediaAnswerType =>
      const {'photo', 'audio', 'video', 'file', 'signature'}.contains(answerType);

  bool evidenceRequired(String kind, Object? answer) {
    final answerList = _answerStrings(answer);
    for (final r in evidenceRequests) {
      if (r.kind != kind || !r.required) continue;
      if (r.whenAnswers.isEmpty) return true;
      if (answerList.any(r.whenAnswers.contains)) return true;
    }
    return false;
  }

  bool evidenceOffered(String kind, Object? answer) {
    final answerList = _answerStrings(answer);
    for (final r in evidenceRequests) {
      if (r.kind != kind) continue;
      if (r.whenAnswers.isEmpty) return true;
      if (answerList.any(r.whenAnswers.contains)) return true;
    }
    return false;
  }

  ChecklistEvidenceRequest? evidenceRequestFor(String kind) {
    for (final r in evidenceRequests) {
      if (r.kind == kind) return r;
    }
    return null;
  }

  bool wantsAdditionalField(Object? answer) {
    final add = additionalField;
    if (add == null) return false;
    final reqWhen = add.requiredWhenAnswer.trim();
    if (reqWhen.isEmpty) return true;
    return _answerStrings(answer).contains(reqWhen);
  }

  bool wantsComment(Object? answer) {
    if (commentRequiredWhenAnswers.isEmpty) return false;
    return _answerStrings(answer).any(commentRequiredWhenAnswers.contains);
  }

  bool wantsLevel(Object? answer) {
    final lvl = level;
    if (lvl == null || lvl.options.isEmpty) return false;
    if (lvl.required) return true;
    final reqWhen = lvl.requiredWhenAnswer.trim();
    if (reqWhen.isEmpty) return false;
    return _answerStrings(answer).contains(reqWhen);
  }

  static List<String> _answerStrings(Object? answer) {
    if (answer == null) return const [];
    if (answer is List) return answer.map((e) => e.toString()).toList();
    return [answer.toString()];
  }
}

@immutable
class ChecklistAnswerState {
  final String questionId;
  final Object? answer;
  final String? additionalText;
  final Object? levelValue;
  final List<XFile> photos;
  final List<XFile> audios;
  final List<XFile> videos;
  final List<XFile> files;
  final Map<String, EvidenceCaptureMetadata> captureMetadataByPath;

  const ChecklistAnswerState({
    required this.questionId,
    this.answer,
    this.additionalText,
    this.levelValue,
    this.photos = const [],
    this.audios = const [],
    this.videos = const [],
    this.files = const [],
    this.captureMetadataByPath = const {},
  });

  static const Object _absent = Object();

  ChecklistAnswerState copyWith({
    Object? answer = _absent,
    Object? additionalText = _absent,
    Object? levelValue = _absent,
    List<XFile>? photos,
    List<XFile>? audios,
    List<XFile>? videos,
    List<XFile>? files,
    Map<String, EvidenceCaptureMetadata>? captureMetadataByPath,
  }) => ChecklistAnswerState(
    questionId: questionId,
    answer: identical(answer, _absent) ? this.answer : answer,
    additionalText: identical(additionalText, _absent)
        ? this.additionalText
        : additionalText as String?,
    levelValue: identical(levelValue, _absent) ? this.levelValue : levelValue,
    photos: photos ?? this.photos,
    audios: audios ?? this.audios,
    videos: videos ?? this.videos,
    files: files ?? this.files,
    captureMetadataByPath:
        captureMetadataByPath ?? this.captureMetadataByPath,
  );
}

class ChecklistEngine {
  static bool isValueEmpty(Object? val) {
    if (val == null) return true;
    if (val is String) return val.trim().isEmpty;
    if (val is List) return val.isEmpty;
    if (val is Map) return val.isEmpty;
    return false;
  }

  static num? _asNum(Object? val) {
    if (val is num) return val.isFinite ? val : null;
    if (val is String) {
      final parsed = num.tryParse(val.trim().replaceAll(',', '.'));
      return (parsed != null && parsed.isFinite) ? parsed : null;
    }
    return null;
  }

  static Object? _resolveTargetValue(
    ChecklistCondition c,
    Map<String, Object?> answersById,
    Map<String, ChecklistQuestion> questionsById,
  ) {
    final raw = answersById[c.questionId];
    final attr = c.attribute;
    if (attr == null || attr.trim().isEmpty || raw == null) {
      return raw;
    }
    final q = questionsById[c.questionId];
    if (q == null) return null;
    if (raw is List) {
      final resolved = <Object?>[];
      for (final v in raw) {
        final match = q.catalogOptions
            .where((o) => o.value == v.toString())
            .firstOrNull;
        if (match != null && match.attributes.containsKey(attr)) {
          resolved.add(match.attributes[attr]);
        }
      }
      return resolved;
    }
    final match = q.catalogOptions
        .where((o) => o.value == raw.toString())
        .firstOrNull;
    return match?.attributes[attr];
  }

  static bool evaluateCondition(
    ChecklistCondition c,
    Map<String, Object?> answersById, {
    Map<String, ChecklistQuestion> questionsById = const {},
  }) {
    final actual = _resolveTargetValue(c, answersById, questionsById);
    final expected = c.answer;

    switch (c.operator) {
      case 'empty':
        return isValueEmpty(actual);
      case 'notEmpty':
        return !isValueEmpty(actual);
      case 'eq':
        if (actual is List) {
          return actual.any((e) => e.toString() == expected?.toString());
        }
        if (actual is num && expected is num) return actual == expected;
        return (actual?.toString() ?? '') == (expected?.toString() ?? '');
      case 'ne':
        if (actual is List) {
          return !actual.any((e) => e.toString() == expected?.toString());
        }
        if (actual is num && expected is num) return actual != expected;
        return (actual?.toString() ?? '') != (expected?.toString() ?? '');
      case 'gt':
      case 'gte':
      case 'lt':
      case 'lte':
        final aNum = _asNum(actual);
        final eNum = _asNum(expected);
        if (aNum == null || eNum == null) return false;
        return switch (c.operator) {
          'gt' => aNum > eNum,
          'gte' => aNum >= eNum,
          'lt' => aNum < eNum,
          'lte' => aNum <= eNum,
          _ => false,
        };
      case 'between':
        final aNum = _asNum(actual);
        final lo = _asNum(expected);
        final hi = c.answerTo;
        if (aNum == null || lo == null || hi == null) return false;
        return aNum >= lo && aNum <= hi;
      case 'contains':
        if (actual == null || expected == null) return false;
        if (actual is List) {
          return actual.any((e) => e.toString() == expected.toString());
        }
        return actual
            .toString()
            .toLowerCase()
            .contains(expected.toString().toLowerCase());
      default:
        return (actual?.toString() ?? '') == (expected?.toString() ?? '');
    }
  }

  static bool isVisible(
    ChecklistQuestion q,
    Map<String, Object?> answersById, {
    Map<String, ChecklistQuestion> questionsById = const {},
  }) {
    if (q.displayWhen != null &&
        !evaluateCondition(
          q.displayWhen!,
          answersById,
          questionsById: questionsById,
        )) {
      return false;
    }
    if (q.displayWhenAll.isNotEmpty &&
        !q.displayWhenAll.every(
          (c) => evaluateCondition(c, answersById, questionsById: questionsById),
        )) {
      return false;
    }
    if (q.displayWhenAny.isNotEmpty &&
        !q.displayWhenAny.any(
          (c) => evaluateCondition(c, answersById, questionsById: questionsById),
        )) {
      return false;
    }
    return true;
  }

  static bool isRequired(
    ChecklistQuestion q,
    Map<String, Object?> answersById, {
    Map<String, ChecklistQuestion> questionsById = const {},
  }) {
    if (q.required) return true;
    if (q.requiredWhenAll.isNotEmpty &&
        q.requiredWhenAll.every(
          (c) => evaluateCondition(c, answersById, questionsById: questionsById),
        )) {
      return true;
    }
    if (q.requiredWhenAny.isNotEmpty &&
        q.requiredWhenAny.any(
          (c) => evaluateCondition(c, answersById, questionsById: questionsById),
        )) {
      return true;
    }
    return false;
  }

  static List<ChecklistQuestion> computeVisibleQuestions(
    List<ChecklistQuestion> all,
    Map<String, Object?> answersById,
  ) {
    final byId = {for (final q in all) q.id: q};
    final visible = <ChecklistQuestion>[];
    var i = 0;
    while (i < all.length) {
      final q = all[i];
      if (!isVisible(q, answersById, questionsById: byId)) {
        i++;
        continue;
      }
      visible.add(q);
      final ans = answersById[q.id];
      final ansStr = ans is String ? ans : ans?.toString();
      if (ansStr != null && q.endWhenAnswers.contains(ansStr)) {
        break;
      }
      if (ansStr != null && q.jumpWhenAnswers.containsKey(ansStr)) {
        final targetId = q.jumpWhenAnswers[ansStr]!;
        final targetIndex = all.indexWhere((x) => x.id == targetId);
        if (targetIndex > i) {
          i = targetIndex;
          continue;
        }
      }
      i++;
    }
    return visible;
  }

  static double? evaluateFormula(
    String formula,
    Map<String, Object?> answersById,
  ) {
    final trimmed = formula.trim();
    if (trimmed.isEmpty) return null;
    try {
      final parser = _FormulaParser(trimmed, answersById);
      final value = parser.parseExpression();
      parser.skipWs();
      if (!parser.isAtEnd || !value.isFinite) return null;
      return value;
    } catch (_) {
      return null;
    }
  }

  static String? validateAnswer(
    ChecklistQuestion q,
    ChecklistAnswerState st,
    Map<String, Object?> answersById, {
    Map<String, ChecklistQuestion> questionsById = const {},
  }) {
    if (q.answerType == 'info' || q.answerType == 'calculated') {
      return null;
    }

    final req = isRequired(q, answersById, questionsById: questionsById);

    // Media answer types validate file counts directly.
    if (q.isMediaAnswerType) {
      final count = switch (q.answerType) {
        'photo' || 'signature' => st.photos.length,
        'audio' => st.audios.length,
        'video' => st.videos.length,
        'file' => st.files.length,
        _ => 0,
      };
      if (req && count < q.minFiles) {
        return 'Envie ao menos ${q.minFiles} arquivo(s): ${q.localizedText()}';
      }
      if (count > q.maxFiles) {
        return 'Máximo de ${q.maxFiles} arquivo(s) permitido(s): ${q.localizedText()}';
      }
      return null;
    }

    if (q.answerType == 'grid' && q.grid != null) {
      final gridVal = (st.answer is Map)
          ? (st.answer as Map).cast<String, dynamic>()
          : const <String, dynamic>{};
      for (final row in q.grid!.rows) {
        final rowMap = (gridVal[row.id] is Map)
            ? (gridVal[row.id] as Map).cast<String, dynamic>()
            : const <String, dynamic>{};
        for (final col in q.grid!.columns) {
          final cell = rowMap[col.id];
          if ((req || col.required) && isValueEmpty(cell)) {
            return 'Preencha "${row.label} · ${col.label}" em ${q.localizedText()}';
          }
          if (!isValueEmpty(cell) &&
              (col.type == 'number' || col.type == 'integer')) {
            final n = _asNum(cell);
            if (n == null) {
              return 'Valor numérico inválido em "${row.label} · ${col.label}"';
            }
            if (col.type == 'integer' && n != n.roundToDouble()) {
              return 'Informe um inteiro em "${row.label} · ${col.label}"';
            }
            if (col.minValue != null && n < col.minValue!) {
              return 'Valor mínimo ${col.minValue} em "${row.label} · ${col.label}"';
            }
            if (col.maxValue != null && n > col.maxValue!) {
              return 'Valor máximo ${col.maxValue} em "${row.label} · ${col.label}"';
            }
          }
        }
      }
      return null;
    }

    if (q.answerType == 'repeat' && q.repeat != null) {
      final list = (st.answer is List)
          ? (st.answer as List).whereType<Map>().toList()
          : const <Map>[];
      if (req && list.isEmpty && q.repeat!.minItems == 0) {
        return 'Adicione ao menos 1 item: ${q.localizedText()}';
      }
      if (list.length < q.repeat!.minItems) {
        return 'Adicione ao menos ${q.repeat!.minItems} item(ns): ${q.localizedText()}';
      }
      if (list.length > q.repeat!.maxItems) {
        return 'Máximo de ${q.repeat!.maxItems} item(ns): ${q.localizedText()}';
      }
      for (var i = 0; i < list.length; i++) {
        final itemMap = list[i].cast<String, dynamic>();
        for (final subQ in q.repeat!.questions) {
          final subAns = itemMap[subQ.id];
          if (subQ.required && isValueEmpty(subAns)) {
            return 'Responda "${subQ.localizedText()}" em ${q.repeat!.itemLabel} ${i + 1}';
          }
        }
      }
      return null;
    }

    if (q.answerType == 'multipleChoice') {
      final selections = (st.answer is List)
          ? (st.answer as List).map((e) => e.toString()).toList()
          : const <String>[];
      if (req && selections.isEmpty) {
        return 'Selecione ao menos uma opção: ${q.localizedText()}';
      }
      if (selections.isNotEmpty) {
        if (q.minSelections != null && selections.length < q.minSelections!) {
          return 'Selecione ao menos ${q.minSelections} opções: ${q.localizedText()}';
        }
        if (q.maxSelections != null && selections.length > q.maxSelections!) {
          return 'Selecione no máximo ${q.maxSelections} opções: ${q.localizedText()}';
        }
      }
    } else if (req && isValueEmpty(st.answer)) {
      return 'Responda: ${q.localizedText()}';
    }

    if (!isValueEmpty(st.answer) && q.isNumericType) {
      final n = _asNum(st.answer);
      if (n == null) {
        return 'Informe um número válido: ${q.localizedText()}';
      }
      if ((q.answerType == 'integer' || q.answerType == 'counter') &&
          n != n.roundToDouble()) {
        return 'Informe um número inteiro: ${q.localizedText()}';
      }
      if (q.minValue != null && n < q.minValue!) {
        return 'Valor mínimo ${q.minValue}: ${q.localizedText()}';
      }
      if (q.maxValue != null && n > q.maxValue!) {
        return 'Valor máximo ${q.maxValue}: ${q.localizedText()}';
      }
    }

    if (!isValueEmpty(st.answer) && q.isTextType) {
      final s = st.answer.toString().trim();
      if (q.minLength != null && s.length < q.minLength!) {
        return 'Mínimo de ${q.minLength} caracteres: ${q.localizedText()}';
      }
      if (q.maxLength != null && s.length > q.maxLength!) {
        return 'Máximo de ${q.maxLength} caracteres: ${q.localizedText()}';
      }
      if (q.textFormat == 'email' &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) {
        return 'Informe um e-mail válido: ${q.localizedText()}';
      }
      if (q.textFormat == 'url' &&
          !(Uri.tryParse(s)?.hasAbsolutePath ?? false)) {
        return 'Informe uma URL válida: ${q.localizedText()}';
      }
      if (q.textFormat == 'phone' && s.replaceAll(RegExp(r'\D'), '').length < 8) {
        return 'Informe um telefone válido: ${q.localizedText()}';
      }
    }

    // Additional field / comment required
    final wantsAdd = q.wantsAdditionalField(st.answer);
    final wantsComment = q.wantsComment(st.answer);
    if ((wantsAdd &&
            q.additionalField!.requiredWhenAnswer.isNotEmpty &&
            st.answer?.toString() == q.additionalField!.requiredWhenAnswer) ||
        wantsComment) {
      final hasText = (st.additionalText ?? '').trim().isNotEmpty;
      final hasAudio = st.audios.isNotEmpty;
      if (!hasText && !hasAudio) {
        return 'Preencha o campo adicional: ${q.additionalField?.label ?? 'Observação'}';
      }
    }

    // Legacy photoRequest
    if (q.photoRequiredWhenAnswer != null &&
        st.answer?.toString() == q.photoRequiredWhenAnswer &&
        st.photos.isEmpty) {
      return 'Envie a foto solicitada: ${q.photoLabel ?? q.localizedText()}';
    }

    // Modern evidenceRequests
    for (final kind in const ['photo', 'audio', 'video', 'file']) {
      if (!q.evidenceRequired(kind, st.answer)) continue;
      final reqObj = q.evidenceRequestFor(kind);
      final minCount = reqObj?.minCount ?? 1;
      final actualCount = switch (kind) {
        'photo' => st.photos.length,
        'audio' => st.audios.length,
        'video' => st.videos.length,
        'file' => st.files.length,
        _ => 0,
      };
      if (actualCount < minCount) {
        final label = reqObj?.label ?? q.localizedText();
        return 'Envie a evidência ($kind): $label';
      }
    }

    // Level required
    if (q.wantsLevel(st.answer) && st.levelValue == null) {
      return 'Selecione o nível: ${q.level?.label ?? q.localizedText()}';
    }

    return null;
  }

  static String formatAnswerForDisplay(
    dynamic value, {
    ChecklistQuestion? question,
  }) {
    if (value == null) return '';
    if (value is bool) return value ? 'Sim' : 'Não';
    if (value is num) {
      final unit = (question?.unit ?? '').trim();
      final str = value == value.roundToDouble()
          ? value.toInt().toString()
          : value.toString();
      return unit.isEmpty ? str : '$str $unit';
    }
    if (value is List) {
      if (value.isEmpty) return '';
      if (value.first is Map) {
        return value
            .asMap()
            .entries
            .map((e) {
              final m = (e.value as Map);
              final summary = m.entries
                  .map((kv) => '${kv.key}: ${formatAnswerForDisplay(kv.value)}')
                  .join(', ');
              return '#${e.key + 1}: $summary';
            })
            .join(' | ');
      }
      return value
          .map((e) => question?.localizedOptionLabel(e.toString()) ?? e.toString())
          .join(', ');
    }
    if (value is Map) {
      if (value.isEmpty) return '';
      return value.entries
          .map((e) {
            final v = e.value;
            if (v is Map) {
              final inner = v.entries
                  .map((c) => '${c.key}: ${formatAnswerForDisplay(c.value)}')
                  .join(', ');
              return '${e.key} [$inner]';
            }
            return '${e.key}: ${formatAnswerForDisplay(v)}';
          })
          .join('; ');
    }
    final s = value.toString();
    return question != null ? question.localizedOptionLabel(s) : s;
  }
}

class _FormulaParser {
  final String _src;
  final Map<String, Object?> _vars;
  int _pos = 0;

  _FormulaParser(this._src, this._vars);

  bool get isAtEnd => _pos >= _src.length;

  void skipWs() {
    while (_pos < _src.length && _src[_pos].trim().isEmpty) {
      _pos++;
    }
  }

  double parseExpression() {
    var left = parseTerm();
    while (true) {
      skipWs();
      if (isAtEnd) break;
      final ch = _src[_pos];
      if (ch == '+') {
        _pos++;
        left += parseTerm();
      } else if (ch == '-') {
        _pos++;
        left -= parseTerm();
      } else {
        break;
      }
    }
    return left;
  }

  double parseTerm() {
    var left = parseFactor();
    while (true) {
      skipWs();
      if (isAtEnd) break;
      final ch = _src[_pos];
      if (ch == '*') {
        _pos++;
        left *= parseFactor();
      } else if (ch == '/') {
        _pos++;
        final rhs = parseFactor();
        if (rhs == 0) throw StateError('Division by zero');
        left /= rhs;
      } else {
        break;
      }
    }
    return left;
  }

  double parseFactor() {
    skipWs();
    if (isAtEnd) throw StateError('Unexpected end of formula');
    final ch = _src[_pos];
    if (ch == '+') {
      _pos++;
      return parseFactor();
    }
    if (ch == '-') {
      _pos++;
      return -parseFactor();
    }
    if (ch == '(') {
      _pos++;
      final val = parseExpression();
      skipWs();
      if (isAtEnd || _src[_pos] != ')') {
        throw StateError('Missing closing parenthesis');
      }
      _pos++;
      return val;
    }
    if (_isDigit(ch) || ch == '.') {
      final start = _pos;
      while (_pos < _src.length && (_isDigit(_src[_pos]) || _src[_pos] == '.')) {
        _pos++;
      }
      return double.parse(_src.substring(start, _pos));
    }
    if (_isIdentStart(ch)) {
      final start = _pos;
      while (_pos < _src.length && _isIdentPart(_src[_pos])) {
        _pos++;
      }
      final name = _src.substring(start, _pos);
      final raw = _vars[name];
      if (raw is num) return raw.toDouble();
      if (raw is String) {
        final parsed = double.tryParse(raw.trim().replaceAll(',', '.'));
        if (parsed != null) return parsed;
      }
      return 0.0;
    }
    throw StateError('Unexpected token "$ch"');
  }

  bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
  bool _isIdentStart(String c) {
    final code = c.codeUnitAt(0);
    return (code >= 65 && code <= 90) ||
        (code >= 97 && code <= 122) ||
        code == 95;
  }

  bool _isIdentPart(String c) => _isIdentStart(c) || _isDigit(c);
}
