import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import '../repositories/rescue_repository.dart';

class GetRadarReportsUseCase {
  final RescueRepository repository;

  GetRadarReportsUseCase(this.repository);

  Future<List<AnimalReportModel>> call() async {
    return await repository.getRadarReports();
  }
}