import 'vehicle_catalog_model.dart';

enum VehicleIdentificationStatus {
  matched('MATCHED'),
  unsupportedVehicle('UNSUPPORTED_VEHICLE'),
  lowConfidence('LOW_CONFIDENCE'),
  noVehicleDetected('NO_VEHICLE_DETECTED');

  const VehicleIdentificationStatus(this.wireValue);

  final String wireValue;

  static VehicleIdentificationStatus fromWireValue(String? raw) {
    final normalized = raw?.trim().toUpperCase() ?? '';
    for (final status in VehicleIdentificationStatus.values) {
      if (status.wireValue == normalized) {
        return status;
      }
    }
    return VehicleIdentificationStatus.noVehicleDetected;
  }
}

class VehicleDetectionBox {
  const VehicleDetectionBox({
    required this.confidence,
    required this.bbox,
  });

  final double confidence;
  final List<int> bbox;

  factory VehicleDetectionBox.fromJson(Map<String, dynamic> json) {
    final rawBox = json['bbox'];
    final parsedBox = rawBox is List
        ? rawBox.map((e) => (e as num?)?.round() ?? 0).toList(growable: false)
        : const <int>[];
    return VehicleDetectionBox(
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      bbox: parsedBox,
    );
  }
}

class VehiclePredictionCandidate {
  const VehiclePredictionCandidate({
    required this.label,
    required this.brand,
    required this.model,
    this.suggestedEngineCapacityCc,
    required this.confidence,
  });

  final String label;
  final String brand;
  final String model;
  final int? suggestedEngineCapacityCc;
  final double confidence;

  int get confidencePercent => (confidence * 100).round().clamp(0, 100);

  factory VehiclePredictionCandidate.fromJson(Map<String, dynamic> json) {
    return VehiclePredictionCandidate(
      label: json['label']?.toString() ?? '',
      brand: json['brand']?.toString() ?? '',
      model: json['model']?.toString() ?? '',
      suggestedEngineCapacityCc:
          (json['suggestedEngineCapacityCc'] as num?)?.toInt(),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class VehicleIdentificationResult {
  const VehicleIdentificationResult({
    required this.recognized,
    required this.status,
    this.reason,
    required this.modelVersion,
    required this.inferenceMs,
    this.detection,
    this.prediction,
    this.topCandidates = const [],
    this.matchedCatalogs = const [],
    this.unsupportedConfidence,
  });

  static const String otherClassLabel = 'Other - Non Target';

  final bool recognized;
  final VehicleIdentificationStatus status;
  final String? reason;
  final String modelVersion;
  final double inferenceMs;
  final VehicleDetectionBox? detection;
  final VehiclePredictionCandidate? prediction;
  final List<VehiclePredictionCandidate> topCandidates;
  final List<VehicleCatalogItem> matchedCatalogs;
  final double? unsupportedConfidence;

  bool get isMatched =>
      status == VehicleIdentificationStatus.matched &&
      recognized &&
      prediction != null;

  bool get isUnsupportedVehicle =>
      status == VehicleIdentificationStatus.unsupportedVehicle;

  bool get isLowConfidence =>
      status == VehicleIdentificationStatus.lowConfidence;

  bool get isNoVehicleDetected =>
      status == VehicleIdentificationStatus.noVehicleDetected;

  factory VehicleIdentificationResult.fromJson(Map<String, dynamic> json) {
    final status =
        VehicleIdentificationStatus.fromWireValue(json['status']?.toString());

    final rawDetection = json['detection'];
    final detection = rawDetection is Map<String, dynamic>
        ? VehicleDetectionBox.fromJson(rawDetection)
        : null;

    final rawPrediction = json['prediction'];
    VehiclePredictionCandidate? prediction;
    if (status == VehicleIdentificationStatus.matched &&
        rawPrediction is Map<String, dynamic>) {
      final candidate = VehiclePredictionCandidate.fromJson(rawPrediction);
      if (candidate.label != otherClassLabel &&
          candidate.brand.isNotEmpty &&
          candidate.model.isNotEmpty) {
        prediction = candidate;
      }
    }

    final rawCandidates = json['topCandidates'];
    final parsedCandidates =
        (status == VehicleIdentificationStatus.unsupportedVehicle ||
                status == VehicleIdentificationStatus.noVehicleDetected ||
                rawCandidates is! List)
            ? const <VehiclePredictionCandidate>[]
            : rawCandidates
                .whereType<Map<String, dynamic>>()
                .map(VehiclePredictionCandidate.fromJson)
                .where(
                  (c) =>
                      c.label != otherClassLabel &&
                      c.brand.isNotEmpty &&
                      c.model.isNotEmpty,
                )
                .take(3)
                .toList(growable: false);

    final rawMatchedCatalogs = json['matchedCatalogs'];
    final parsedMatchedCatalogs =
        (status == VehicleIdentificationStatus.unsupportedVehicle ||
                status == VehicleIdentificationStatus.noVehicleDetected ||
                rawMatchedCatalogs is! List)
            ? const <VehicleCatalogItem>[]
            : rawMatchedCatalogs
                .whereType<Map<String, dynamic>>()
                .map(VehicleCatalogItem.fromJson)
                .where((c) => c.id.isNotEmpty && c.isActive)
                .toList(growable: false);

    return VehicleIdentificationResult(
      recognized: status == VehicleIdentificationStatus.matched &&
          json['recognized'] == true &&
          prediction != null,
      status: status,
      reason: json['reason']?.toString(),
      modelVersion: json['modelVersion']?.toString() ?? '',
      inferenceMs: (json['inferenceMs'] as num?)?.toDouble() ?? 0.0,
      detection: detection,
      prediction: prediction,
      topCandidates: parsedCandidates,
      matchedCatalogs: parsedMatchedCatalogs,
      unsupportedConfidence:
          (json['unsupportedConfidence'] as num?)?.toDouble(),
    );
  }
}
