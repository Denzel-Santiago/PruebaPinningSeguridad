import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/entities/counter_entity.dart';

class CounterNotifier extends Notifier<CounterEntity> {
  @override
  CounterEntity build() {
    return CounterEntity(value: 0);
  }

  void increment() {
    state = state.copyWith(value: state.value + 1);
  }
}

final counterProvider = NotifierProvider<CounterNotifier, CounterEntity>(() {
  return CounterNotifier();
});
