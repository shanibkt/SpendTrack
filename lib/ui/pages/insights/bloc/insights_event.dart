part of 'insights_bloc.dart';

abstract class InsightsEvent extends Equatable {
  const InsightsEvent();

  @override
  List<Object?> get props => [];
}

class FetchInsights extends InsightsEvent {
  final InsightsPeriod period;

  const FetchInsights({this.period = InsightsPeriod.monthly});

  @override
  List<Object?> get props => [period];
}
