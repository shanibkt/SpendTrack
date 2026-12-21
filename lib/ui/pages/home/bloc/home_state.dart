part of 'home_bloc.dart';

abstract class HomeState extends Equatable {
  const HomeState();

  @override
  List<Object?> get props => [];
}

class HomeInitial extends HomeState {}

class HomeLoading extends HomeState {}

class HomeLoaded extends HomeState {
  final DashboardSummaryModel summary;
  final List<CategoryModel> categories;
  final bool isLoading;

  const HomeLoaded({
    required this.summary,
    required this.categories,
    this.isLoading = false,
  });

  @override
  List<Object?> get props => [summary, categories, isLoading];
}

class HomeError extends HomeState {
  final String errorMessage;

  const HomeError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
