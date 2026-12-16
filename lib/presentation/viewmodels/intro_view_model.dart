part of '../../app/app.dart';

@immutable
class IntroState {
  final bool loading;
  final bool complete;
  final int page;
  IntroState({bool? loading, bool? complete, int? page})
      : loading = loading ?? true,
        complete = complete ?? false,
        page = page ?? 0;
  IntroState copyWith({bool? loading, bool? complete, int? page}) => IntroState(
      loading: loading ?? this.loading,
      complete: complete ?? this.complete,
      page: page ?? this.page);
}

class IntroViewModel extends Cubit<IntroState> {
  IntroViewModel() : super(IntroState());
  static const version = 2;
  Future<void> initialize(Future<void> ready) async {
    await Future.wait(
        [ready, Future<void>.delayed(const Duration(milliseconds: 450))]);
    final prefs = await SharedPreferences.getInstance();
    if (!isClosed)
      emit(IntroState(
          loading: false, complete: prefs.getInt('intro_version') == version));
  }

  void selectPage(int page) => emit(state.copyWith(page: page.clamp(0, 2)));
  Future<void> finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('intro_version', version);
    await prefs.setBool('welcomed', true);
    if (!isClosed) emit(state.copyWith(complete: true));
  }

  void replay() => emit(IntroState(loading: false));
}

typedef IntroCubit = IntroViewModel;
