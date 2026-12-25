
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';
import '../repositories/report_repository.dart';

class StreamMyReportsUseCase {
  final ReportRepository repository;
  StreamMyReportsUseCase(this.repository);

  Stream<List<AnimalReportModel>> call() {
    return repository.streamMyReports();
  }
}