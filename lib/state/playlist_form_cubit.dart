part of '../main.dart';

class PlaylistFormCubit extends Cubit<String?> {
  PlaylistFormCubit() : super(null);
  void validate(String? message) => emit(message);
}
