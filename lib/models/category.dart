class Category {
  const Category({required this.id, required this.name});

  final String id;

  final String name;

  Category copyWith({String? id, String? name}) {
    return Category(id: id ?? this.id, name: name ?? this.name);
  }
}
