class CounterEntity {
  final int value;

  CounterEntity({required this.value});

  CounterEntity copyWith({int? value}) {
    return CounterEntity(
      value: value ?? this.value,
    );
  }
}
