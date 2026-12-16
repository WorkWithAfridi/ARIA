part of '../main.dart';

class NavigationCubit extends Cubit<int> {
  NavigationCubit() : super(0);
  void select(int tab) {
    if (tab >= 0 && tab < 4) emit(tab);
  }
}
