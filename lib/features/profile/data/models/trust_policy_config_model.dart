import 'package:equatable/equatable.dart';

/// Cấu hình các ngưỡng & mức phạt điểm tín nhiệm hiện hành từ bảng `system_settings`.
class TrustPolicyConfigModel extends Equatable {
  final int minTrustScoreToRescue;
  final int cancelEnRouteThresholdMeters;
  final int cancelEnRoutePenaltyPoints;
  final int adoptionOverduePenaltyPoints;
  final int completeMissionMaxDistanceMeters;
  final bool demoModeEnabled;

  const TrustPolicyConfigModel({
    this.minTrustScoreToRescue = 30,
    this.cancelEnRouteThresholdMeters = 50,
    this.cancelEnRoutePenaltyPoints = -15,
    this.adoptionOverduePenaltyPoints = -10,
    this.completeMissionMaxDistanceMeters = 30,
    this.demoModeEnabled = true,
  });

  factory TrustPolicyConfigModel.fromSettingsRows(List<dynamic> rows) {
    final map = <String, String>{};
    for (final raw in rows) {
      if (raw is Map) {
        final key = raw['key']?.toString();
        final val = raw['value']?.toString();
        if (key != null && val != null) {
          map[key] = val.trim();
        }
      }
    }

    int parseInt(String key, int fallback) =>
        int.tryParse(map[key] ?? '') ?? fallback;

    final rawCancel = parseInt('cancel_en_route_penalty_points', -15);
    final rawOverdue = parseInt('adoption_overdue_penalty_points', -10);
    final rawArrivalDist = parseInt('complete_mission_max_distance_meters', 30);

    return TrustPolicyConfigModel(
      minTrustScoreToRescue: parseInt('min_trust_score_to_rescue', 30),
      cancelEnRouteThresholdMeters: parseInt('cancel_en_route_threshold_meters', 50),
      cancelEnRoutePenaltyPoints: rawCancel < 0 ? rawCancel : -rawCancel.abs(),
      adoptionOverduePenaltyPoints: rawOverdue < 0 ? rawOverdue : -rawOverdue.abs(),
      completeMissionMaxDistanceMeters: rawArrivalDist < 10 ? 10 : rawArrivalDist,
      demoModeEnabled: (map['demo_mode_enabled'] ?? 'true').toLowerCase() == 'true',
    );
  }

  @override
  List<Object?> get props => [
        minTrustScoreToRescue,
        cancelEnRouteThresholdMeters,
        cancelEnRoutePenaltyPoints,
        adoptionOverduePenaltyPoints,
        completeMissionMaxDistanceMeters,
        demoModeEnabled,
      ];
}
