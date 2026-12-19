part of 'home_bloc.dart';

abstract class HomeEvent extends Equatable {
  const HomeEvent();

  @override
  List<Object?> get props => [];
}

class FetchHomeDashboard extends HomeEvent {
  final String monthKey;

  const FetchHomeDashboard({required this.monthKey});

  @override
  List<Object?> get props => [monthKey];
}
