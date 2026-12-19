import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../data/models/category/category_model.dart';
import '../../../../service/local_service/category/category_local_service.dart';
import '../../../../service/local_service/local_exception.dart';

part 'categories_event.dart';
part 'categories_state.dart';

class CategoriesBloc extends Bloc<CategoriesEvent, CategoriesState> {
  final CategoryLocalService _service;

  CategoriesBloc({CategoryLocalService? service})
    : _service = service ?? CategoryLocalService(),
      super(CategoriesInitial()) {
    on<FetchCategories>((event, emit) async {
      emit(CategoriesLoading());
      try {
        final items = await _service.fetchCategorySummaries(
          monthKey: event.monthKey,
        );
        emit(CategoriesLoaded(items));
      } on LocalException catch (e) {
        emit(CategoriesError(e.message));
      } catch (_) {
        emit(const CategoriesError('Unable to load categories'));
      }
    });

    on<CreateCategory>((event, emit) async {
      if (event.category.name.trim().isEmpty) {
        emit(const CategoriesError('Category name is required'));
        return;
      }
      try {
        await _service.createCategory(event.category);
        emit(const CategoriesActionSuccess('Category created'));
      } on LocalException catch (e) {
        emit(CategoriesError(e.message));
      } catch (_) {
        emit(const CategoriesError('Unable to create category'));
      }
    });

    on<UpdateCategoryItem>((event, emit) async {
      if (event.updated.name.trim().isEmpty) {
        emit(const CategoriesError('Category name cannot be empty'));
        return;
      }
      try {
        await _service.updateCategory(
          updated: event.updated,
          previousName: event.previousName,
        );
        emit(const CategoriesActionSuccess('Category updated'));
      } on LocalException catch (e) {
        emit(CategoriesError(e.message));
      } catch (_) {
        emit(const CategoriesError('Unable to update category'));
      }
    });

    on<DeleteCategoryItem>((event, emit) async {
      try {
        await _service.deleteCategory(event.category);
        emit(const CategoriesActionSuccess('Category deleted'));
      } on LocalException catch (e) {
        emit(CategoriesError(e.message));
      } catch (_) {
        emit(const CategoriesError('Unable to delete category'));
      }
    });
  }
}
