import 'package:equatable/equatable.dart';
import 'package:paw_sos/features/report/data/models/animal_report_model.dart';

abstract class ReportState extends Equatable {
  @override
  List<Object?> get props => [];
}
class ReportInitial extends ReportState {}
class ReportLoading extends ReportState {}
class ReportSuccess extends ReportState {}
class ReportFailure extends ReportState {
  final String message;
  ReportFailure(this.message);
}
class MyReportInitial extends ReportState {}
class MyReportLoading extends ReportState {}
class MyReportLoaded extends ReportState {
  final List<AnimalReportModel> reports;
  final String? feedbackError;
  final int feedbackNonce;

  MyReportLoaded(
    this.reports, {
    this.feedbackError,
    this.feedbackNonce = 0,
  });

  @override
  List<Object?> get props => [reports, feedbackError, feedbackNonce];
}
class MyReportError extends ReportState {
  final String message;
  MyReportError(this.message);
  @override
  List<Object?> get props => [message];
}