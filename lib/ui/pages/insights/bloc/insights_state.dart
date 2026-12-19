part of 'insights_bloc.dart';

abstract class InsightsState extends Equatable {
  const InsightsState();

  @override
  List<Object?> get props => [];
}

class InsightsInitial extends InsightsState {}

class InsightsLoading extends InsightsState {}

class InsightsLoaded extends InsightsState {
  final InsightsSummaryModel summary;

  const InsightsLoaded(this.summary);

  @override
  List<Object?> get props => [summary];
}

class InsightsError extends InsightsState {
  final String errorMessage;

  const InsightsError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
