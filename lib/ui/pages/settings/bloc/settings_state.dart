part of 'settings_bloc.dart';

abstract class SettingsState extends Equatable {
  const SettingsState();

  @override
  List<Object?> get props => [];
}

class SettingsInitial extends SettingsState {}

class SettingsLoading extends SettingsState {}

class SettingsLoaded extends SettingsState {
  final SettingsDataModel data;

  const SettingsLoaded(this.data);

  @override
  List<Object?> get props => [data];
}

class SettingsThemeUpdated extends SettingsState {
  final String themeModeKey;
  final String message;

  const SettingsThemeUpdated({
    required this.themeModeKey,
    required this.message,
  });

  @override
  List<Object?> get props => [themeModeKey, message];
}

class SettingsActionSuccess extends SettingsState {
  final String message;

  const SettingsActionSuccess(this.message);

  @override
  List<Object?> get props => [message];
}

class SettingsError extends SettingsState {
  final String errorMessage;

  const SettingsError(this.errorMessage);

  @override
  List<Object?> get props => [errorMessage];
}
