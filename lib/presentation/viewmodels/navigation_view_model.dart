part of '../../app/app.dart';

/// The selected top-level tab. Settings is no longer a tab (it opens from the
/// header gear) and the player opens its own route.
class NavigationViewModel extends Cubit<int> {
  NavigationViewModel() : super(home);

  static const home = 0;
  static const search = 1;
  static const library = 2;
  static const explore = 3;
  static const count = 4;

  void select(int tab) {
    if (tab >= 0 && tab < count) emit(tab);
  }
}

typedef NavigationCubit = NavigationViewModel;
