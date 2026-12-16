part of '../../app/app.dart';

class NavigationViewModel extends Cubit<int> {
  NavigationViewModel() : super(0);
  void select(int tab) {
    if (tab >= 0 && tab < 4) emit(tab);
  }
}

typedef NavigationCubit = NavigationViewModel;
