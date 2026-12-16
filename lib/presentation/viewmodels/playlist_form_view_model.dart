part of '../../app/app.dart';

class PlaylistFormViewModel extends Cubit<String?> {
  PlaylistFormViewModel() : super(null);
  void validate(String? message) => emit(message);
}

typedef PlaylistFormCubit = PlaylistFormViewModel;
