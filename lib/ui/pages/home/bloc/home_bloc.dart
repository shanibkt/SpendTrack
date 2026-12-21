import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/category/category_model.dart';
import '../../../../data/models/dashboard/dashboard_summary_model.dart';
import '../../../../service/local_service/category/category_local_service.dart';
import '../../../../service/local_service/dashboard/dashboard_local_service.dart';
import '../../../../service/local_service/local_exception.dart';
import '../../../../util/common_methods.dart';

part 'home_event.dart';
part 'home_state.dart';

class HomeBloc extends Bloc<HomeEvent, HomeState> {
  final DashboardLocalService _dashboardService;
  final CategoryLocalService _categoryService;
  String activeMonthKey = CommonMethods.currentMonthKey();

  HomeBloc({
    DashboardLocalService? dashboardService,
    CategoryLocalService? categoryService,
  }) : _dashboardService = dashboardService ?? DashboardLocalService(),
       _categoryService = categoryService ?? CategoryLocalService(),
       super(HomeInitial()) {
    on<FetchHomeDashboard>((event, emit) async {
      activeMonthKey = event.monthKey;
      if (state is HomeLoaded) {
        final current = state as HomeLoaded;
        emit(
          HomeLoaded(
            summary: current.summary,
            categories: current.categories,
            isLoading: true,
          ),
        );
      } else {
        emit(HomeLoading());
      }
      try {
        final summary = await _dashboardService.fetchDashboardSummary(
          monthKey: event.monthKey,
        );
        final categories = await _categoryService.fetchCategories();
        emit(
          HomeLoaded(
            summary: summary,
            categories: categories,
            isLoading: false,
          ),
        );
      } on LocalException catch (e) {
        emit(HomeError(e.message));
      } catch (_) {
        emit(const HomeError('Something went wrong loading dashboard'));
      }
    }, transformer: restartable());
  }
}
