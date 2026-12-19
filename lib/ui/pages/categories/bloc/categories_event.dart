part of 'categories_bloc.dart';

abstract class CategoriesEvent extends Equatable {
  const CategoriesEvent();

  @override
  List<Object?> get props => [];
}

class FetchCategories extends CategoriesEvent {
  final String? monthKey;

  const FetchCategories({this.monthKey});

  @override
  List<Object?> get props => [monthKey];
}

class CreateCategory extends CategoriesEvent {
  final CategoryModel category;

  const CreateCategory(this.category);

  @override
  List<Object?> get props => [category];
}

class UpdateCategoryItem extends CategoriesEvent {
  final CategoryModel updated;
  final String previousName;

  const UpdateCategoryItem({required this.updated, required this.previousName});

  @override
  List<Object?> get props => [updated, previousName];
}

class DeleteCategoryItem extends CategoriesEvent {
  final CategoryModel category;

  const DeleteCategoryItem(this.category);

  @override
  List<Object?> get props => [category];
}
