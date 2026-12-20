import 'package:paw_sos/features/vet_clinic/data/models/vet_clinic_model.dart';

abstract class VetClinicRepository {
  Future<List<VetClinicModel>> searchNearbyVets({
    required double lat,
    required double lng,
    double radiusMeters = 8000,
  });

  Future<List<VetClinicModel>> getSavedClinics();
  Future<void> saveClinic(VetClinicModel clinic);
  Future<void> removeSavedClinic(String clinicId);
}
