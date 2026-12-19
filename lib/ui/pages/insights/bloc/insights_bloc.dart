import 'package:bloc_concurrency/bloc_concurrency.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/insights/insights_summary_model.dart';
import '../../../../service/local_service/insights/insights_local_service.dart';
import '../../../../service/local_service/local_exception.dart';

part 'insights_event.dart';
part 'insights_state.dart';

class InsightsBloc extends Bloc<InsightsEvent, InsightsState> {
  final InsightsLocalService _service;
  InsightsPeriod activePeriod = InsightsPeriod.monthly;

  InsightsBloc({InsightsLocalService? service})
    : _service = service ?? InsightsLocalService(),
      super(InsightsInitial()) {
    on<FetchInsights>((event, emit) async {
      activePeriod = event.period;
      emit(InsightsLoading());
      try {
        final summary = await _service.fetchInsights(period: event.period);
        emit(InsightsLoaded(summary));
      } on LocalException catch (e) {
        emit(InsightsError(e.message));
      } catch (_) {
        emit(const InsightsError('Unable to load insights'));
      }
    }, transformer: restartable());
  }
}
