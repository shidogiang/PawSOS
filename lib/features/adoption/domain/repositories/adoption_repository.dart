import 'package:paw_sos/features/adoption/data/datasources/adoption_remote_datasource.dart';

abstract class AdoptionRepository {
  Future<AdoptionSyncResult> getMyTrackings();
  Future<AdoptionSubmitResult> submitWeeklyImage(String trackingId, int week, dynamic imageFile);
  Future<Map<String, int>> getActivityStats();
}
