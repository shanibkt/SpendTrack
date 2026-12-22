import 'package:equatable/equatable.dart';
import 'package:uuid/uuid.dart';

import '../../../util/app_db_constants.dart';

class CategoryModel extends Equatable {
  final String? id;
  final String name;
  final String iconKey;
  final String colorHex;
  final bool isDefault;
  final int sortOrder;
  final DateTime createdAt;

  const CategoryModel({
    this.id,
    required this.name,
    required this.iconKey,
    required this.colorHex,
    this.isDefault = false,
    this.sortOrder = 0,
    required this.createdAt,
  });

  factory CategoryModel.fromMap(Map<String, Object?> map) => CategoryModel(
    id: map[AppDbConstants.colId]?.toString(),
    name: (map[AppDbConstants.colName] as String?) ?? 'Other',
    iconKey: (map[AppDbConstants.colIconCode] as String?) ?? 'other',
    colorHex: (map[AppDbConstants.colColorHex] as String?) ?? '#8791A3',
    isDefault: ((map[AppDbConstants.colIsDefault] as num?)?.toInt() ?? 0) == 1,
    sortOrder: (map[AppDbConstants.colSortOrder] as num?)?.toInt() ?? 0,
    createdAt:
        DateTime.tryParse(map[AppDbConstants.colCreatedAt]?.toString() ?? '') ??
        DateTime.now(),
  );

  Map<String, Object?> toMap() => {
    AppDbConstants.colId: id ?? const Uuid().v4(),
    AppDbConstants.colName: name,
    AppDbConstants.colIconCode: iconKey,
    AppDbConstants.colColorHex: colorHex,
    AppDbConstants.colIsDefault: isDefault ? 1 : 0,
    AppDbConstants.colSortOrder: sortOrder,
    AppDbConstants.colCreatedAt: createdAt.toIso8601String(),
  };

  CategoryModel copyWith({
    String? id,
    String? name,
    String? iconKey,
    String? colorHex,
    bool? isDefault,
    int? sortOrder,
    DateTime? createdAt,
  }) {
    return CategoryModel(
      id: id ?? this.id,
      name: name ?? this.name,
      iconKey: iconKey ?? this.iconKey,
      colorHex: colorHex ?? this.colorHex,
      isDefault: isDefault ?? this.isDefault,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  @override
  List<Object?> get props => [
    id,
    name,
    iconKey,
    colorHex,
    isDefault,
    sortOrder,
    createdAt,
  ];
}

/// Aggregated category spending summary for charts, category manager & analytics.
class CategorySpendSummary extends Equatable {
  final CategoryModel category;
  final double spentAmount;
  final double percentage;
  final int transactionCount;

  const CategorySpendSummary({
    required this.category,
    required this.spentAmount,
    required this.percentage,
    required this.transactionCount,
  });

  @override
  List<Object?> get props => [
    category,
    spentAmount,
    percentage,
    transactionCount,
  ];
}
